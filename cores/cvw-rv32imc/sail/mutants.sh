# shellcheck shell=bash
# mutants.sh: sourced by check.sh.  Each mutant is one change to a scratch copy of the specification; the named proof must then
# fail on an assertion.  The Sail exports do not change.  A mutant counts only if the proof of the unchanged specification passed.
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
clean=$here/../core
# First the repair of the export, ../../cvw-common/sail_sv.py.  Without one of its steps, its own check has to refuse Sail's file.
while IFS='|' read -r name part leave message; do
  [ "$MUTANTS" = 1 ] || [[ " $MUTANTS " == *" $name "* ]] || continue
  [ -f "$out/$part/wallyspec.sv" ] || { echo "SKIP mutant $name: there is no export for $part"; continue; }
  log=$out/$part/$name.log
  if python3 -c 'import sys; sys.path.append(sys.argv[1]); import sail_sv; sail_sv.repair(open(sys.argv[2]).read(), leave=sys.argv[3])' \
    "$here/../../cvw-common" "$out/$part/wallyspec.sv" "$leave" > "$log" 2>&1; then
    echo "FAIL mutant $name is not caught: see $log"; failed=1
  elif grep -q "^sail_sv.py: .*$message" "$log"; then echo "CAUGHT mutant $name in $part: $(grep "^sail_sv.py: .*$message" "$log" | cut -c1-120)"
  else echo "FAIL mutant $name: stopped for another reason, see $log"; failed=1; fi
done << 'LIST'
export_exception|access|exception|loses a result: .*LOST
export_length|arith|length|a slice has the length 128
export_width|access|width|slice update has the wrong width
LIST
# Then sail_laws.py.  Without that repair, and with the check of the text off, the solver has to find a vector with a bit beyond its length
name=law_width part=access
if { [ "$MUTANTS" = 1 ] || [[ " $MUTANTS " == *" $name "* ]]; } && [ -f "$out/$part/wallyspec.sv" ]; then
  dir=$out/mutants/$name
  rm -rf "$dir" "$out/m_$name"; mkdir -p "$dir/$part"
  ln -s "$(sail --dir)/lib/sv" "$dir/lib"
  python3 -c 'import runpy, sys
sys.path.append(sys.argv[1])
import sail_sv
repair = sail_sv.repair
sail_sv.check = lambda text: None
sail_sv.repair = lambda text: repair(text, leave="width")
sys.argv = sys.argv[2:]
runpy.run_path(sys.argv[0], run_name="__main__")' "$here/../../cvw-common" "$here/wrap.py" "$out/$part/wallyspec.sv" "$dir/$part" "$dir/lib" > "$dir/log" 2>&1 &&
    printf '`include "%s"\n' "$dir/$part/spec.sv" "$here/${part}_equiv.sv" > "$dir/$part/unit.sv"
  (cd "$here" && OUT=$dir sby -f -d "$out/m_$name" sail.sby $part) > "$out/m_$name.txt" 2>&1 < /dev/null
  broken=$(grep -o 'Assert failed in .*' "$out/m_$name/logfile.txt" | grep -o 'law_[a-z]*_[0-9]*' | sort -u | tr '\n' ' ')
  if ! grep -qs '^PASS 0 ' "$out/sby_$part/status"; then echo "FAIL mutant $name: the unchanged proof of $part has not passed"; failed=1
  elif [ -n "$broken" ]; then echo "CAUGHT mutant $name in $part: $broken"
  else echo "FAIL mutant $name is not caught: see $out/m_$name/logfile.txt"; failed=1; fi
fi
# The check that the claims leave out no result of Sail: a claim or an exception is taken away, and complete.sh has to name the result
while IFS='|' read -r name part claim result; do
  [ "$MUTANTS" = 1 ] || [[ " $MUTANTS " == *" $name "* ]] || continue
  [ -f "$out/sby_$part/src/modules.il" ] || { echo "SKIP mutant $name: there is no netlist for $part"; continue; }
  dir=$out/mutants/$name list=$here/uncompared.txt
  rm -rf "$dir"; mkdir -p "$dir"
  if [ "$claim" = exceptions ]; then
    grep -v "^$part " "$here/uncompared.txt" > "$dir/uncompared.txt"; list=$dir/uncompared.txt
    cp "$out/sby_$part/src/modules.il" "$dir/claims.il"
  else
    yosys -q -p "read_rtlil $out/sby_$part/src/modules.il; cd ${part}_equiv; select -assert-count 1 c:$claim; delete c:$claim; cd; write_rtlil $dir/claims.il" > "$dir/build.log" 2>&1
  fi
  log=$dir/complete/complete.log                     # below, the whole name has to match: a longer one is another register
  if UNCOMPARED=$list "$here/complete.sh" "$name" "$dir/claims.il" "$dir/complete" ${part}_equiv $part > "$dir/result.txt"; then echo "FAIL mutant $name is not caught: see $log"; failed=1
  elif grep -qsE "Assert failed in [^ ]+ ([^ ]+[.])?determined_$result( |\$)" "$log"; then echo "CAUGHT mutant $name in $part: no claim about $result"
  else echo "FAIL mutant $name: stopped for another reason, see $log"; failed=1; fi
  rm -f "$dir/claims.il" "$dir"/complete/{modules,box,determined}.il "$dir"/complete/{box.json,determined.smt2}
done << 'LIST'
claim_access|access|rest|out_mstatus
claim_fetch|fetch|rest|out_cur_privilege
claim_linked|step|linked|out_w_linked
claim_supervisor|step|keep_sup|out_stvec
claim_exceptions|jump|exceptions|out_nextPC
LIST
while IFS='|' read -r name part file expr; do
  [ "$MUTANTS" = 1 ] || [[ " $MUTANTS " == *" $name "* ]] || continue
  [ -f "$out/$part/spec.sv" ] || { echo "SKIP mutant $name: there is no export for $part"; continue; }
  grep -qs '^PASS 0 ' "$out/sby_$part/status" || { echo "FAIL mutant $name: the unchanged proof of $part has not passed"; failed=1; continue; }
  spec=$out/mutants/$name sby=$out/m_$name
  rm -rf "$spec"; mkdir -p "$spec"
  cp "$clean/rv32imc_spec.sv" "$clean/rv32imc_priv.sv" "$spec"
  sed -i -E "$expr" "$spec/$file"
  if cmp -s "$spec/$file" "$clean/$file"; then echo "FAIL mutant $name: the change does not apply"; failed=1; continue; fi
  (cd "$here" && OUT=$out SPEC=$spec sby -f -d "$sby" sail.sby $part) > "$sby.txt" 2>&1 < /dev/null
  if [ ! -s "$sby/model/design_prep.il" ]; then echo "FAIL mutant $name: does not build, see $sby.txt"; failed=1; continue; fi
  broken=$(grep -o 'Assert failed in .*' "$sby/logfile.txt" | sed 's/.*: //' | sort -u | tr '\n' ' ')
  if [ -n "$broken" ]; then echo "CAUGHT mutant $name in $part: $broken"
  else echo "FAIL mutant $name is not caught: see $sby/logfile.txt"; failed=1; fi
  rm -rf "$sby/model" "$sby/src"
done << 'LIST'
branch_f3|decode|rv32imc_spec.sv|s/Legal = F3 != 3'b010 & F3 != 3'b011/Legal = F3 != 3'b010/
mul_f7|decode|rv32imc_spec.sv|s/MulDiv = F7 == 7'b0000001/MulDiv = F7[5:0] == 6'b000001/
wfi_code|decode|rv32imc_priv.sv|s/(WfiInstr = Sys & Adr == )12'h105/\112'h104/
fence_i|decode|rv32imc_spec.sv|s/7'b0001111: Legal = F3 == 3'b000/7'b0001111: Legal = F3[2:1] == 2'b00/
jalr_bit0|jump|rv32imc_spec.sv|s/\(Rs1Val \+ ImmI\) & ~32'd1/Rs1Val + ImmI/
link_size|jump|rv32imc_spec.sv|s/Compressed \? 32'd2 : 32'd4/32'd4/
rd_high|arith|rv32imc_spec.sv|s/Instr\[11:7\];/{1'b0, Instr[10:7]};/
sltu|arith|rv32imc_spec.sv|s/31'b0, Rs1Val < SrcB/31'b0, $signed(Rs1Val) < $signed(SrcB)/
sra|arith|rv32imc_spec.sv|s/\$signed\(Rs1Val\) >>> Shamt/Rs1Val >> Shamt/
mulh_half|muldiv|rv32imc_spec.sv|s/3'b001, 3'b010,/3'b001,/
quot_rem|muldiv|rv32imc_spec.sv|s/3'b100, 3'b101: RdVal = Quotient/3'b100: RdVal = Quotient/
mtval_zero|step|rv32imc_priv.sv|s/IllegalInstr \? Raw/IllegalInstr ? 32'd0/
mpp_legal|step|rv32imc_priv.sv|s/if \(CsrNew\[12:11\] == M . CsrNew\[12:11\] == U\) //
int_order|step|rv32imc_priv.sv|s/Pending\[0\] \? 5'd3 : 5'd7/Pending[1] ? 5'd7 : 5'd3/
mret_mprv|step|rv32imc_priv.sv|s/S.MPRV & S.MPP == M/S.MPRV/
user_counter|step|rv32imc_priv.sv|s/\(Num <= 5'd6 & S.CounterEn/(S.CounterEn/
instret_write|step|rv32imc_priv.sv|s/N.Instret = \{S.Instret\[63:32\], CsrNew\}/N.Instret[31:0] = CsrNew/
instret_alu|step|rv32imc_priv.sv|s/if \(~S.Inhibit\[2\]\)/if (~S.Inhibit[2] \& (Sys + Csr + Load + Store != 0))/
tvec_mode|step|rv32imc_priv.sv|s/\{CsrNew\[31:2\], 2'b00\}/{CsrNew[31:1], 1'b0}/
inhibit_time|step|rv32imc_priv.sv|s/CsrNew\[6:0\] & 7'h7D/CsrNew[6:0]/
read_only|step|rv32imc_priv.sv|s/ & ~\(WriteReq & Adr\[11:10\] == 2'b11\)//
tw_machine|step|rv32imc_priv.sv|s/WfiInstr & S.TW & S.Priv == U/WfiInstr \& S.TW/
store_cause|step|rv32imc_priv.sv|s/Store \? 5'd7 : 5'd5/Store ? 5'd5 : 5'd7/
fetch_tval|step|rv32imc_priv.sv|s/FetchFault \? FetchFaultAdr/FetchFault ? PC/
minstreth_inc|step|rv32imc_priv.sv|s/N.Instret = \{CsrNew, S.Instret\[31:0\]\}/N.Instret = {CsrNew, S.Instret[31:0] + {31'b0, ~S.Inhibit[2]}}/
mip_seip|step|rv32imc_priv.sv|s/CsrVal\[3\]\} = IP;/CsrVal[3], CsrVal[9]} = {IP, IP[2]};/
half_align|access|rv32imc_spec.sv|s/\(MemSize == 2'b01 & MemAdr\[0\]\) . //
lb_sign|access|rv32imc_spec.sv|s/\{24\{LoadShift\[7\]\}\}/{24{LoadShift[6]}}/
map_size|access|rv32imc_spec.sv|s/\(InRange\(MemAdr, P.UART_BASE, P.UART_RANGE\) & MemSize == 2'b00\)/InRange(MemAdr, P.UART_BASE, P.UART_RANGE)/
map_base|access|rv32imc_spec.sv|s/InRange\(MemAdr, P.SPI_BASE,/InRange(MemAdr, P.SPI_BASE ^ 64'h1000,/
store_half|access|rv32imc_spec.sv|s/4'b0011 << MemAdr/4'b0001 << MemAdr/
fault_second|fetch|rv32imc_spec.sv|s/ . \(~Compressed & ~InRange\(PC \+ 32'd2, P.IROM_BASE, P.IROM_RANGE\)\)//
fault_adr|fetch|rv32imc_spec.sv|s/P.IROM_RANGE\) \? PC \+ 32'd2 : PC;/P.IROM_RANGE) ? PC : PC;/
LIST
