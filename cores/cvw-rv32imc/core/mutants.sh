#!/bin/bash
# Show that the core proof can fail.  Each mutant is one change to a scratch copy of the RTL.
# Usage: mutants.sh <workdir> [name...]      BMCTIME=<s> bounds each search for a failing program from reset
# Results, strongest first:
#   RESET      a program from reset breaks a theorem, so the change is certainly caught.  With a + after the guide, the
#              unchanged RTL then has to pass the same search
#   INDUCTION  only the induction fails.  That may start from a state that no program reaches; "helper" means that no theorem failed
#   JOINT      the changed block does not behave like the model that takes its place, in the proof of that block inside the core
#   MISSED     everything passes.  Exit code 1, except for the change that only ../units can see
#   ASSUMED    the change adds an assumption to the RTL, which no program can show.  ../../cvw-common/assumptions.py sees it
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../cvw-common" && pwd)
work=$(mkdir -p "$1" && cd "$1" && pwd); shift
only=" $* "
fail=0 reset=0 induction=0 joint=0 missed=0
build() { "$here/joints.sh" "$1" "$2/net_core" "${@:3}" > "$2/net_core.txt" 2>&1; }     # src directory, output directory, defines...
run() { # task of core.sby, output directory, limit in s
  (cd "$here" && OUT=$2 LIMIT=$3 sby -f -d "$2/sby_$1" core.sby "$1") > "$2/$1.txt" 2>&1
  [ -s "$2/sby_$1/model/design_prep.il" ]                          # otherwise the change does not build
}
broken() { grep -oE 'Assert failed in (rv32imc_refine|taken|phases): .*' "$1/logfile.txt" | sed 's/.*: //' | sort -u; }
while IFS='|' read -r name file guide expr; do
  [ "$only" != "  " ] && [[ "$only" != *" $name "* ]] && continue
  d=$work/$name
  rm -rf "$d"; mkdir -p "$d"; cp -R "$root/src/." "$d/src"; chmod -R u+w "$d/src"
  sed -i -E "$expr" "$d/src/$file"
  if cmp -s "$d/src/$file" "$root/src/$file"; then echo "ERROR $name: the change does not apply"; fail=1; continue; fi
  # the search from reset; a guide narrows it to programs of one kind, which are still real programs
  steps=11 number=
  if [[ "$guide" =~ ^[0-9]+\+?$ ]]; then steps=34 number=${guide%+}; fi
  [ "$guide" != ASSUME ] || steps=1
  mkdir -p "$d"/core/{search,full,control}
  if [ "$guide" = JOINT ]; then
    claims=
    if ! build "$d/src" "$d/core/full"; then echo "ERROR $name: does not build"; fail=1; continue; fi
    rm -rf "$d/src"
    for block in regfile mul div {ram,rom0,rom1}_bitwuzla; do
      if ! run "joint_core_$block" "$d/core/full" 1800; then claims="does not build"; break; fi
      now=$(broken "$d/core/full/sby_joint_core_$block" | sed 's/.*\.joint\.//' | tr '\n' ' ')
      [ -z "$now" ] || claims+="$now(${block%_*}) "
      if [ -z "$now" ] && ! grep -qs '^PASS 0 ' "$d/core/full/sby_joint_core_$block/status"; then claims="no answer for $block"; break; fi
    done
    case $claims in
      "") echo "MISSED $name"; missed=$((missed + 1)); fail=1 ;;
      "does not build" | "no answer"*) echo "ERROR $name: $claims"; fail=1 ;;
      *) echo "JOINT $name: $claims"; joint=$((joint + 1)) ;;
    esac
    continue
  fi
  search=$d/core/search/sby_core_theorem
  if ! build "$d/src" "$d/core/search" ${number:+"-DGUIDE=$number"} || ! DEPTH=$steps run core_theorem "$d/core/search" "${BMCTIME:-1200}"; then echo "ERROR $name: does not build"; fail=1; continue; fi
  if [ "$guide" = ASSUME ]; then
    rm -rf "$d/src"
    mkdir "$d/listed" && mv "$d/core/search" "$d/listed/core"          # assumptions.txt has this netlist as core/sby_core*
    if "$here/../../cvw-common/assumptions.py" "$here/../assumptions.txt" "$d/listed" "$d/listed/core/sby_core_theorem/model/design_prep.il" > "$d/assumptions.log"; then echo "MISSED $name"; missed=$((missed + 1)); fail=1
    elif planted=$(grep -m1 -o "assume at .*/$file:[0-9]*" "$d/assumptions.log"); then echo "ASSUMED $name: $(sed 's/at .*src/at src/' <<< "$planted")"
    else echo "ERROR $name: refused for another reason, see $d/assumptions.log"; fail=1; fi
    continue
  fi
  claim=$(broken "$search" | head -1)
  step=$(grep -o 'Checking assertions in step [0-9]*' "$search/logfile.txt" | tail -1 | grep -o '[0-9]*$')
  if [ -n "$claim" ]; then
    rm -rf "$d/src"
    echo "RESET $name: a program breaks $claim in step $step"; reset=$((reset + 1))
    if [[ "$guide" == *+ ]]; then
      control=$d/core/control/sby_core_theorem
      build "$root/src" "$d/core/control" "-DGUIDE=$number" && DEPTH=$((step + 1)) run core_theorem "$d/core/control" 7200
      if grep -qs '^PASS 0 ' "$control/status"; then echo "CONTROL $name: the unchanged RTL passes the same search up to step $step"
      else echo "ERROR $name: the unchanged RTL does not pass the same search, see $control/logfile.txt"; fail=1; fi
    fi
    continue
  fi
  full=$d/core/full/sby_core
  build "$d/src" "$d/core/full" && run core "$d/core/full" 1800
  rm -rf "$d/src"
  claims=$(broken "$full" | tr '\n' ' ')
  if [ -n "$claims" ]; then
    kind=helper; [[ "$claims" == *thm_* ]] && kind=theorem
    echo "INDUCTION $name: $kind, $claims; nothing found from reset up to step ${step:-0}"; induction=$((induction + 1))
  elif ! grep -qs '^PASS 0 ' "$full/status"; then echo "ERROR $name: the induction gave no answer"; fail=1
  elif [ "$guide" = UNITS ]; then echo "MISSED $name: as expected; ../units catches it"
  else echo "MISSED $name"; missed=$((missed + 1)); fail=1; fi
done <<'LIST'
fwd_w|ieu/controller.sv||s/ForwardAE = 2'b01/ForwardAE = 2'b00/
load_stall|ieu/controller.sv||s/assign LoadStallD = .*/assign LoadStallD = 1'b0;/
mdu_stall|ieu/controller.sv||s/assign MDUStallD = .*/assign MDUStallD = 1'b0;/
csr_stall|ieu/controller.sv||s/assign CSRRdStallD = .*/assign CSRRdStallD = 1'b0;/
store_stall|ieu/controller.sv||s/assign StoreStallD = .*/assign StoreStallD = 1'b0;/
irom_row|ifu/irom.sv||s/assign RowP1 = Row \+ 1'b1/assign RowP1 = Row/
jal_target|ifu/bpred/staticbp.sv||s/InstrD\[20\], InstrD\[30:21\]/InstrD[30], InstrD[20], InstrD[29:21]/
lb_sign|lsu/subwordread.sv||s/\{\(P.LLEN-8\)\{ByteM\[7\]/{(P.LLEN-8){ByteM[6]/
spill|ifu/spill.sv|5|s/SelIROMF \? &PCF/SelIROMF ? 1'b0 \& \&PCF/
mtval_illegal|ifu/ifu.sv||s/CompressedM, InstrOrigM\)/1'b1, InstrOrigM)/
mtval_ebreak|privileged/csr.sv||s/^( *3: *NextFaultXtvalM = )PCM/\1'0/
trap_effect|privileged/csr.sv||s/InstrValidM & ~StallW & ~FlushW/InstrValidM \& ~StallW/
mret_mpie|privileged/csrsr.sv||s/STATUS_MPIE( *)<= 1'b1/STATUS_MPIE\1<= 1'b0/
mret_user|privileged/privdec.sv|3|s/(assign mretM.*rs1zeroM) & \(PrivilegeModeW == P.M_MODE\)/\1/
priority|privileged/trap.sv||s/StoreAmoMisalignedFaultM & ~P.ZICCLSM_SUPPORTED/1'b0/
user_counter|privileged/csrc.sv|4|s/^( *)MCOUNTEREN_REGW\[CounterNumM\]/\11'b1/
uart_size|mmu/adrdecs.sv||s/(P.UART_BASE.*)SIZE_B,/\1SIZE_BHW,/
vector|privileged/csr.sv|6|s/TVecAlignedM\[P.XLEN-1:6\], CauseM\[3:0\]/TVecAlignedM[P.XLEN-1:6], 1'b0, CauseM[2:0]/
int_committed|privileged/trap.sv|7|s/\(Committed \| WaitedM\) \?/(WaitedM) ?/
int_waited|privileged/trap.sv|8|s/\(Committed \| WaitedM\) \?/(Committed) ?/
int_order|privileged/trap.sv|6|s/if \(ValidIntsM\[3\]\)  /if (ValidIntsM[3] \& ~ValidIntsM[7])/
wfi_timeout|privileged/privdec.sv||s/STATUS_TW & PrivilegeModeW != P.M_MODE/STATUS_TW/
mul_flush|mdu/mdu.sv||s/\.FlushM, \.ForwardedSrcAE/.FlushM(1'b1), .ForwardedSrcAE/
wfi_stuck|wally/wallypipelinedcore.sv|9|s/\.ExternalStall\(ExtStall\),/.ExternalStall(ExtStall | (InstrValidE \& ~InstrValidM \& ifu.InstrE == 32'h10500073 \& ~priv.priv.ppr.InstrAccessFaultE)),/
load_word|lsu/lsu.sv||s/assign LSUHSIZE = LSUSizeM;/assign LSUHSIZE = MemRWM[1] ? 3'b010 : LSUSizeM;/
load_byte|lsu/lsu.sv||s/assign LSUHSIZE = LSUSizeM;/assign LSUHSIZE = MemRWM[1] ? 3'b000 : LSUSizeM;/
assume_nostall|hazard/hazard.sv|ASSUME|s/^endmodule/  always_comb assume (!ExternalStall);\nendmodule/
htrans_seq|ebu/ebu.sv||s/LSUSelect \? LSUHTRANSOut/LSUSelect ? {2{LSUHTRANSOut[1]}}/
hburst|ebu/ebu.sv||s/LSUSelect \? LSUHBURSTOut/LSUSelect ? 3'b011/
hmastlock|ebu/ebu.sv||s/assign HMASTLOCK = 1'b0/assign HMASTLOCK = 1'b1/
minstreth_clears|privileged/csrc.sv||s/(assign NextHPMCOUNTERM\[i\].* \? CSRWriteValM : )/\1(i == 2 \& CSRMWriteM \& CSRAdrM == 12'hB82 \& ~MCOUNTINHIBIT_REGW[2]) ? '0 : /
minstret_inc|privileged/csrc.sv|12+|s/~\(WriteHPMCOUNTERM\[i\] \|/~(WriteHPMCOUNTERM[i] \& i != 2 |/
minstreth_inc|privileged/csrc.sv||s/(~\(WriteHPMCOUNTERM.*)\)\};/\1 \& i != 2)};/
mcycleh_inc|privileged/csrc.sv||s/(~\(WriteHPMCOUNTERM.*)\)\};/\1 \& i != 0)};/
stall_obeyed|wally/wallypipelinedcore.sv|10+|s/assign ExtStall = .*/assign ExtStall = ExternalStall;/
mip_read_all|privileged/csrm.sv||s/, MIP_REGW\};/, MIP_REGW | {12{MIP_REGW[11]}}};/
mip_seip|privileged/csri.sv||s/\(SExtInt \& P.S_SUPPORTED\)/SExtInt/
tw_never|privileged/privdec.sv||s/(assign TWTimeoutM = .*)WaitCount\[P.WFI_TIMEOUT_BIT\];/\11'b0;/
tw_soon|privileged/privdec.sv|11|s/(assign TWTimeoutM = .*)WaitCount\[P.WFI_TIMEOUT_BIT\];/\1WaitCount[0];/
hpm_write_addr|privileged/csrc.sv||s/CSRAdrM == MHPMCOUNTERBASE \+ i\)/CSRAdrM == MHPMCOUNTERBASE + (i == 4 ? 3 : i))/
regfile_rows|ieu/datapath.sv||s/regfile #\(P.XLEN, P.E_SUPPORTED/regfile #(P.XLEN, 1/
dtim_short|lsu/dtim.sv|JOINT|s/(localparam DEPTH .*LLENBYTES);/\1 - 1;/
irom_half|ifu/irom.sv|JOINT|s/ROW_WIDTH = ADDR_WIDTH - 1/ROW_WIDTH = ADDR_WIDTH - 2/
div_radix|mdu/mdu.sv||s/^\);/);\n  function automatic cvw_t radix(input cvw_t C); radix = C; radix.IDIV_BITSPERCYCLE = 4; endfunction/; s/div #\(P\) div/div #(radix(P)) div/
rf_port|ieu/regfile.sv|JOINT|s/rd2 = \(a2 != 0\) \? rf\[a2\]/rd2 = (a2 != 0) ? rf[a1]/
rf_phase|ieu/regfile.sv|JOINT|s/cg\(\.clk\(~clk\)/cg(.clk(clk)/
ram_byte|generic/mem/ram1p1rwbe.sv|JOINT|s/if \(bwe\[i\]\) RAM/if (bwe[i] | (i == 3 \& addr == 5)) RAM/
ram_enable|generic/mem/ram1p1rwbe.sv|JOINT|s/if \(ce & we\)$/if (we)/
rom_enable|generic/mem/rom1p1r.sv|JOINT|s/^( *)if \(ce\) dout/\1if (1'b1) dout/
mul_hold|mdu/mul.sv|JOINT|s/PP2Reg\(clk, reset, FlushM, ~StallM/PP2Reg(clk, reset, FlushM, 1'b1/
div_hold|mdu/div.sv|JOINT|s/wreg\(clk, DivBusyE/wreg(clk, 1'b1/
div_long|mdu/div.sv|JOINT|s/if \(step\[STEPBITS\] \|/if (step[STEPBITS] \& step[0] |/
div_flush|mdu/div.sv|JOINT|s/if \(reset \| FlushE & ~StallM\) begin/if (reset) begin/
decomp_shared|ifu/decompress.sv|UNITS|s/rs2p, rds1p, 3'b100, rds1p/rs2p, rds1p, 3'b110, rds1p/
LIST
echo "$reset caught from reset, $induction by the induction only, $joint in the proof of a block, $missed missed"
exit $fail
