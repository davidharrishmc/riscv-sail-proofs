#!/usr/bin/env bash
# sail.sh: prove serv_expand (../core/serv_spec.sv) and the results of M against the official Sail model
# usage: sail.sh <output directory> <sail-riscv 0.17.1 checkout> [jobs]       CLASSES and EXPORT as in the script that it calls.  MUTANTS=1: planted errors too
# The expansion is the text that cv32e40p-v1 proves, which is checked first, and mdu_result.sv is the file of cv32e40p-v1.  So its proof is run.
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
template=$(realpath "$here/../../../cv32e40p-v1/proof")
[ -d "$template/../cv32e40p/rtl" ] || { echo "FAIL run cv32e40p-v1/fetch-rtl.sh first: its script reads a package of that core"; exit 1; }
mkdir -p "$1"
text() { sed -n "/^module $2 /,/^endmodule/p" "$1" | sed "1s/^module $2 /module expand /"; }
text "$here/../core/serv_spec.sv" serv_expand > "$1/serv_expand.txt"
text "$template/core/cv_spec.sv" cv_expand > "$1/cv_expand.txt"
if [ "$(grep -c . "$1/serv_expand.txt")" -gt 50 ] && cmp "$1/serv_expand.txt" "$1/cv_expand.txt"; then echo "PASS serv_expand is the text that is proved here, cv_expand"
else echo "FAIL serv_expand is the text that is proved here, cv_expand: see $1"; exit 1; fi
"$template/units/sail.sh" "$@" || exit 1
[ "${MUTANTS:-0}" = 1 ] || exit 0

# Change one thing at a time in a copy of that proof, and run the class that it touches again with the Sail files from above: it has to fail on an assertion
set +e      # the runs below fail on purpose
out=$(realpath "$1") failed=0
while IFS='|' read -r name class file expr; do
  [[ " ${CLASSES:-$class} " == *" $class "* ]] || continue
  tree=$out/mutant_$name
  rm -rf "$tree"; mkdir -p "$tree/a"
  cp -RL "$template" "$tree/a/proof"; ln -s "$template/../cv32e40p" "$tree/a/cv32e40p"
  sed -i -E "$expr" "$tree/a/proof/$file"
  if cmp -s "$tree/a/proof/$file" "$template/$file"; then echo "FAIL mutant $name: the change does not apply"; failed=1; continue; fi
  EXPORT=$out CLASSES=$class "$tree/a/proof/units/sail.sh" "$tree/out" "$2" 1 > "$tree/log.txt" 2>&1
  broken=$(cat "$tree/out/sail_$class"/all.*.base "$tree/out/sail_$class"/all.*.step 2> /dev/null | tr '\r\b' '\n\n' | grep -ao 'Assert failed in .*' | sed 's/.*: //' | sort -u | tr '\n' ' ')
  if [ -n "$broken" ] && grep -q "^PASS sail_$class has only the listed constraints" "$tree/log.txt"; then echo "CAUGHT mutant $name in class $class: $broken"; rm -rf "$tree/a" "$tree/out"
  else echo "FAIL mutant $name in class $class is not caught: see $tree/log.txt"; failed=1; fi
done << 'LIST'
c_swsp|store|core/cv_spec.sv|s/I = \{4'b0, C\[8:7\], C\[12\], C\[6:2\]/I = {4'b0, C[7], C[8], C[12], C[6:2]/
c_srai|shiftr|core/cv_spec.sv|s/I = \{1'b0, C\[10\], 5'b0/I = {1'b0, 1'b0, 5'b0/
mulhsu|mul|units/mul_product.sv|s/SignedB = F == 3'b001;/SignedB = F == 3'b001 | F == 3'b010;/
div_zero|div|units/mdu_result.sv|s/Rem  = B == 0 \? A  :/Rem  = B == 0 ? '0 :/
LIST
exit $failed
