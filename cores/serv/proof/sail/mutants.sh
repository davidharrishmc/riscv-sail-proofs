# shellcheck shell=bash
# mutants.sh: sourced by check.sh.  Each mutant is one change to a scratch copy of the specification; the named proof must then
# fail on an assertion.  The Sail exports do not change.  A mutant counts only if the proof of the unchanged specification passed.
# Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
clean=$core
while IFS='|' read -r name part file expr; do
  [ "$MUTANTS" = 1 ] || [[ " $MUTANTS " == *" $name "* ]] || continue
  [ -f "$out/$part/spec.sv" ] || { echo "SKIP mutant $name: there is no export for $part"; continue; }
  grep -q "Status: PASSED" "$out/$part/proof.log" 2> /dev/null || { echo "FAIL mutant $name: the unchanged proof of $part has not passed"; failed=1; continue; }
  core=$out/mutants/$name/core
  rm -rf "$core"; mkdir -p "$core" "$out/m_$name"
  cp "$clean/serv_spec.sv" "$clean/serv_priv.sv" "$core"
  sed -i -E "$expr" "$core/$file"
  if cmp -s "$core/$file" "$clean/$file"; then echo "FAIL mutant $name: the change does not apply"; failed=1; continue; fi
  cp "$out/$part/spec.sv" "$out/$part/tops" "$out/$part"/*.svh "$out/m_$name" 2> /dev/null
  # shellcheck disable=SC2046
  if ! PART=$part build "m_$name" ${part}_equiv $(sources $part) "$here/${part}_equiv.sv"; then echo "FAIL mutant $name: does not build"; failed=1; continue; fi
  timeout "$limit" yosys-smtbmc -s "$solver" --presat -t 1 "$out/m_$name/design.smt2" > "$out/m_$name/proof.log" 2>&1 < /dev/null
  broken=$(grep -o 'Assert failed in .*' "$out/m_$name/proof.log" | sed 's/.*: //' | sort -u | tr '\n' ' ')
  if [ -n "$broken" ]; then echo "CAUGHT mutant $name in $part: $broken"
  else echo "FAIL mutant $name is not caught: see $out/m_$name/proof.log"; failed=1; fi
  rm -f "$out/m_$name/spec.sv" "$out/m_$name/design.smt2" "$out/m_$name"/*.il
done << 'LIST'
branch_f3|decode|serv_spec.sv|s/Legal = F3 != 3'b010 & F3 != 3'b011/Legal = F3 != 3'b010/
branch_less|decode|serv_spec.sv|s/Legal = F3 != 3'b010 & F3 != 3'b011/Legal = F3 != 3'b010 \& F3 != 3'b011 \& F3 != 3'b111/
mul_f7|decode|serv_spec.sv|s/MulDiv = F7 == 7'b0000001/MulDiv = F7[5:0] == 6'b000001/
fence_f3|decode|serv_spec.sv|s/Legal  = F3 == 3'b000 \| Instr/Legal  = F3[1:0] == 2'b00 | Instr/
fence_i|decode|serv_spec.sv|s/FenceI = F3 == 3'b001/FenceI = F3 == 3'b000/
csr_f3|decode|serv_spec.sv|s/Csr = F3\[1:0\] != 2'b00/Csr = F3 != 3'b000/
jalr_bit0|jump|serv_spec.sv|s/\(Rs1Val \+ ImmI\) & ~32'd1/Rs1Val + ImmI/
link_size|jump|serv_spec.sv|s/Compressed \? 32'd2 : 32'd4/32'd4/
bltu|jump|serv_spec.sv|s/Branch & Rs1Val < Rs2Val/Branch \& $signed(Rs1Val) < $signed(Rs2Val)/
rd_high|arith|serv_spec.sv|s/assign Rd   = Instr\[11:7\];/assign Rd   = {1'b0, Instr[10:7]};/
imm_sign|arith|serv_spec.sv|s/ImmI = \{\{20\{Instr\[31\]\}\}/ImmI = {{20{1'b0}}/
mul_op|muldiv|serv_spec.sv|s/assign MulDivOp = F3;/assign MulDivOp = {F3[2:1], ~F3[0]};/
half_strb|access|serv_spec.sv|s/4'b0011 : 4'b1111/4'b0001 : 4'b1111/
load_shift|access|serv_spec.sv|s/Word >> \{MemAdr\[1:0\]/Word >> {1'b0, MemAdr[0]/
lb_sign|access|serv_spec.sv|s/\{24\{LoadShift\[7\]\}\}/{24{LoadShift[6]}}/
store_shift|access|serv_spec.sv|s/Rs2Val << \{MemAdr\[1:0\]/Rs2Val << {1'b0, MemAdr[0]/
mis_word|access|serv_spec.sv|s/MemAdr\[1:0\] != 2'b00\)/MemAdr[1])/
mis_half|access|serv_spec.sv|s/\(F3\[1:0\] == 2'b01 & MemAdr\[0\]\)/(F3 == 3'b001 \& MemAdr[0])/
mret_code|step|serv_priv.sv|s/12'h302, 13'b0/12'h102, 13'b0/
int_cause|step|serv_priv.sv|s/TakeInt \? 4'd7/TakeInt ? 4'd3/
int_order|step|serv_priv.sv|s/CauseCode = TakeInt \? 4'd7 : Ecall \? 4'd11 : Ebreak \? 4'd3/CauseCode = Ebreak ? 4'd3 : TakeInt ? 4'd7 : Ecall ? 4'd11/
tvec_low|step|serv_priv.sv|s/\{S.Tvec\[31:2\], 2'b00\}/S.Tvec/
trap_mpie|step|serv_priv.sv|s/\{S.MIE, 1'b0\}/{1'b1, 1'b0}/
mret_mie|step|serv_priv.sv|s/N.MIE = S.MPIE/N.MIE = 1'b1/
trap_epc|step|serv_priv.sv|s/N.EPC       = PC;/N.EPC       = ExecNextPC;/
mis_cause|step|serv_priv.sv|s/Store \? 4'd6 : 4'd4/4'd4/
mis_tval|step|serv_priv.sv|s/Ebreak \? PC : MemAdr/Ebreak ? PC : 32'd0/
ebreak_tval|step|serv_priv.sv|s/Ebreak \? PC : MemAdr/Ebreak ? 32'd0 : MemAdr/
csr_clear|step|serv_priv.sv|s/CsrVal & ~Operand;/CsrVal \& Operand;/
csr_imm|step|serv_priv.sv|s/Instr\[14\] \? \{27'b0, Instr\[19:15\]\} : Rs1Val/Instr[14] ? {{27{Instr[19]}}, Instr[19:15]} : Rs1Val/
mtie_bit|step|serv_priv.sv|s/N.MTIE    = CsrNew\[7\]/N.MTIE    = CsrNew[3]/
epc_align|step|serv_priv.sv|s/N.EPC     = CsrNew;/N.EPC     = {CsrNew[31:2], 2'b0};/
tval_adr|chain|serv_priv.sv|s/12'h343: CsrVal/12'h345: CsrVal/
alias_all|chain|serv_priv.sv|s/Alias = Csr & ~Exists/Alias = Csr/
LIST
core=$clean
