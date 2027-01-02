#!/usr/bin/env bash
# wrong_lemmas.sh: show that both solvers of the four lemmas on division refuse a wrong lemma
# usage: wrong_lemmas.sh <output directory>
# Each lemma is changed in a scratch copy.  CAUGHT means that the solver answered "sat": there is a counterexample.
# A timeout or a build error is a FAIL here.  z3 4.13.0 then crashes when yosys-smtbmc asks it for the values, so the name of the assertion is not in its log.
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
units=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$units/../../cvw-common" && pwd)
work=$(realpath -m "$1")
. "$units/lib.sh"                     # it reads here, root, out and limit
limit=${LIMIT:-600}
export root limit
bad=0
while IFS='|' read -r design top file lemma solvers expr; do
  out=$work/$lemma here=$work/$lemma/units
  rm -rf "$out"; mkdir -p "$out"; cp -R "$units" "$here"
  sed -i "$expr" "$here/$file"
  if cmp -s "$here/$file" "$units/$file"; then echo "FAIL wrong lemma $lemma: the change does not apply"; bad=1; continue; fi
  build "$design" "$top" "" "$here/$file" && ladder "$design" "$lemma:$solvers" > "$out/log"
  for solver in ${solvers//,/ }; do
    if grep -qs "BMC failed!" "$out/$design/$lemma.$solver.base"; then echo "CAUGHT wrong lemma $lemma ($solver)"
    else echo "FAIL wrong lemma $lemma ($solver): no counterexample, see $out"; bad=1; fi
  done
done << 'LIST'
unique|div_unique|div_unique.sv|unique_result|cvc5int,z3int|s/R < B;/R <= B;/
width|udiv_width|sdiv_lemma.sv|width_|cvc5int,z3int|s/WideQ == {96'b0, Q}/WideQ == {96'b0, Q ^ 32'(A == 32'hdeadbeef)}/
sdiv|sdiv_lemma|sdiv_lemma.sv|step1_quot|bitwuzla,ufs_yices|s/? -AbsQuot : AbsQuot/? -AbsQuot : (A == 128'd100 \& B == 128'd7) ? 128'd15 : AbsQuot/
sdiv|sdiv_lemma|sdiv_lemma.sv|step2_rem|bitwuzla,ufs_yices|s/(A\[127\] ? -AbsRem/(B[127] ? -AbsRem/
LIST
exit $bad
