# shellcheck shell=bash
# mutants.sh: sourced by check.sh.  Each mutant is one change to a scratch copy of the specification; the named proof must then
# fail on an assertion.  The Sail exports do not change.  A mutant counts only if the proof of the unchanged specification passed.
# Parts from the formal proofs of CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
clean=$core
while IFS='|' read -r name part file expr; do
  [ "$MUTANTS" = 1 ] || [[ " $MUTANTS " == *" $name "* ]] || continue
  [ -f "$out/$part/spec.sv" ] || { echo "SKIP mutant $name: there is no export for $part"; continue; }
  grep -q "Status: PASSED" "$out/$part/proof.log" 2> /dev/null || { echo "FAIL mutant $name: the unchanged proof of $part has not passed"; failed=1; continue; }
  core=$out/mutants/$name/core
  rm -rf "$core"; mkdir -p "$core" "$out/m_$name"
  cp "$clean/cv_spec.sv" "$clean/cv_priv.sv" "$core"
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
branch_f3|decode|cv_spec.sv|s/Legal = F3 != 3'b010 & F3 != 3'b011/Legal = F3 != 3'b010/
mul_f7|decode|cv_spec.sv|s/MulDiv = F7 == 7'b0000001/MulDiv = F7[5:0] == 6'b000001/
wfi_code|decode|cv_priv.sv|s/12'h105, 13'b0/12'h104, 13'b0/
fence_f3|decode|cv_spec.sv|s/Legal  = F3 == 3'b000 . F3 == 3'b001;/Legal  = ~F3[2];/
fence_i|decode|cv_spec.sv|s/FenceI = F3 == 3'b001/FenceI = F3 == 3'b000/
jalr_bit0|jump|cv_spec.sv|s/\(Rs1Val \+ ImmI\) & ~32'd1/Rs1Val + ImmI/
link_size|jump|cv_spec.sv|s/Compressed \? 32'd2 : 32'd4/32'd4/
bltu|jump|cv_spec.sv|s/Branch & Rs1Val < Rs2Val/Branch \& $signed(Rs1Val) < $signed(Rs2Val)/
rd_high|arith|cv_spec.sv|s/assign Rd   = Instr\[11:7\];/assign Rd   = {1'b0, Instr[10:7]};/
imm_sign|arith|cv_spec.sv|s/ImmI = \{\{20\{Instr\[31\]\}\}/ImmI = {{20{1'b0}}/
mul_op|muldiv|cv_spec.sv|s/assign MulDivOp = F3;/assign MulDivOp = {F3[2:1], 1'b0};/
half_strb|access|cv_spec.sv|s/4'b0011 : 4'b1111/4'b0001 : 4'b1111/
second_word|access|cv_spec.sv|s/\{Word1, Word0\} >>/{Word0, Word0} >>/
lb_sign|access|cv_spec.sv|s/\{24\{LoadShift\[7\]\}\}/{24{LoadShift[6]}}/
store_shift|access|cv_spec.sv|s/\{32'b0, Rs2Val\} << \{MemAdr\[1:0\]/{32'b0, Rs2Val} << {1'b0, MemAdr[0]/
int_order|step|cv_priv.sv|s/Pending\[3\] \? 5'd3 : 5'd7/Pending[7] ? 5'd7 : 5'd3/
int_vector|step|cv_priv.sv|s/\(TakeInt & S.TvecMode\) \? IntCode/S.TvecMode ? IntCode/
trap_mpie|step|cv_priv.sv|s/\{S.MIE, 1'b0\}/{1'b1, 1'b0}/
mret_mpie|step|cv_priv.sv|s/\{S.MPIE, 1'b1\}/{S.MPIE, S.MPIE}/
trap_epc|step|cv_priv.sv|s/N.EPC       = PC;/N.EPC       = ExecNextPC;/
csr_clear|step|cv_priv.sv|s/CsrVal & ~Operand;/CsrVal \& Operand;/
csr_imm|step|cv_priv.sv|s/Instr\[14\] \? \{27'b0, Instr\[19:15\]\} : Rs1Val/Instr[14] ? {{27{Instr[19]}}, Instr[19:15]} : Rs1Val/
read_only|step|cv_priv.sv|s/Exists & ~\(WriteReq & Adr\[11:10\] == 2'b11\)/Exists/
write_x0|step|cv_priv.sv|s/Instr\[13:12\] == 2'b01 . Instr\[19:15\] != 5'd0/1'b1/
instret|step|cv_priv.sv|s/if \(~S.Inhibit\[2\]\) N.Instret/N.Instret/
instret_write|step|cv_priv.sv|s/N.Instret = \{CsrNew, S.Instret\[31:0\]\}/N.Instret[63:32] = CsrNew/
epc_align|step|cv_priv.sv|s/\{CsrNew\[31:1\], 1'b0\}/{CsrNew[31:2], 2'b0}/
ebreak_cause|step|cv_priv.sv|s/Ebreak \? 5'd3/Ebreak ? 5'd11/
event_num|chain|cv_priv.sv|s/Num >= 5'd3/Num >= 5'd2/
counter1|chain|cv_priv.sv|s/7'b1011000, 7'b1100000: begin Exists = Num != 5'd1/7'b1011000, 7'b1100000: begin Exists = 1'b1/
LIST
core=$clean
