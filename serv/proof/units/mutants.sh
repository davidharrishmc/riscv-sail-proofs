#!/usr/bin/env bash
# mutants.sh: plant one error at a time in a copy of mdu_top.v, and show that an assertion of mdu_equiv.sv fails
# usage: mutants.sh <new or old output directory> [name...]
# Only the steps without a large multiplication run: step1_, step2_ and step3_.  The control is the unchanged file: these steps have to hold for it.
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$1"; out=$(realpath "$1"); shift
lib=$(realpath "$here/../../../cv32e40p-v1/proof/units") rtl=$here/../../rtl/mdu/rtl core=$here/../core
. "$here/lib.sh"
while IFS='|' read -r name expr; do
  [ $# = 0 ] || [[ " $* " == *" $name "* ]] || continue
  dir=$out/$name
  PART=mdu INLINED="dut=mdu_top model=mdu_model"
  rm -rf "$out/rtl_$name"; mkdir -p "$out/rtl_$name"
  sed -E "$expr" "$rtl/mdu_top.v" > "$out/rtl_$name/mdu_top.v"
  if [ "$name" != control ] && cmp -s "$rtl/mdu_top.v" "$out/rtl_$name/mdu_top.v"; then report 1 "mutant $name: the change does not apply" -; continue; fi
  build "$name" mdu_equiv "" "$out/rtl_$name/mdu_top.v" "$core/any.sv" "$core/mdu_model.sv" "$core/mdu_rule.sv" "$lib/mul_ring.sv" "$lib/mul_product.sv" "$lib/div_unique.sv" \
    "$lib/mdu_result.sv" "$lib/mdu_lemmas.sv" "$lib/div_long.sv" "$here/mdu_equiv.sv" || continue
  cat > "$dir/steps.ys" << EOF
read_rtlil $dir/design.il
delete t:\$cover
select -set steps t:\$assert */*step1_* */*step2_* */*step3_* %u %u %i
select -assert-min 15 @steps
select -set others t:\$assert @steps %d
delete @others
opt_clean
dffunmap
write_smt2 -wires $dir/steps.smt2
EOF
  yosys -q "$dir/steps.ys" > "$dir/steps.out" 2>&1 || { report 1 "mutant $name: build" "$dir/steps.out"; continue; }
  timeout "$limit" yosys-smtbmc -s bitwuzla --presat -t 1 "$dir/steps.smt2" > "$dir/base.log" 2>&1
  timeout "$limit" yosys-smtbmc -s bitwuzla --presat -i -t 1 "$dir/steps.smt2" > "$dir/step.log" 2>&1
  broken=$(cat "$dir/base.log" "$dir/step.log" | tr '\r\b' '\n\n' | grep -o 'Assert failed in .*' | sed 's/.*: //' | sort -u | tr '\n' ' ')
  passed=$(cat "$dir/base.log" "$dir/step.log" | grep -c 'Status: PASSED')
  if [ "$name" = control ]; then
    [ "$passed" = 2 ]; report $? "control of the planted errors of the MDU" "$dir/*.log"
  elif [ -n "$broken" ]; then echo "CAUGHT mutant $name in mdu_top: $broken"
  else report 1 "mutant $name in mdu_top is not caught" "$dir/*.log"; fi
done << 'LIST'
control|
div_zero_sign|s/ & \(\|i_mdu_rs2\)\)/)/
rem_sign|s/is_rem & i_mdu_rs1\[31\]/is_rem \& i_mdu_rs2[31]/
div_order|s/divisor <= dividend/divisor < dividend/
div_early|s/quotient_msk <= 1 << 31/quotient_msk <= 1 << 30/
mulhsu_b|s/rdata_b <= \$unsigned\(i_mdu_rs2\);/rdata_b <= {i_mdu_op[1:0] == 2'b10 \& i_mdu_rs2 == 32'hffffffff, i_mdu_rs2};/
mulh_a|s/rdata_a <= \$signed\(i_mdu_rs1\);/rdata_a <= \$unsigned(i_mdu_rs1);/
LIST
exit $failed
