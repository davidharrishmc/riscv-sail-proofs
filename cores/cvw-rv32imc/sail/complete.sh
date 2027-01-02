#!/usr/bin/env bash
# complete.sh: the claims of a comparison fix every result of Sail, except for the lines of uncompared.txt.  determined.py explains the proof
# usage: complete.sh <name of the step> <modules.il of the comparison> <output directory> <top module> <part>        prints PASS or FAIL
# UNCOMPARED names another list, for mutants.sh
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
name=$1 dir=$3 top=$4 part=$5
limit=${LIMIT:-7200}
fail() { echo "FAIL $name: see $1"; exit 1; }
rm -rf "$dir"
mkdir -p "$dir" && cp "$2" "$dir/modules.il" || fail "$dir"
timeout "$limit" python3 "$here/determined.py" "$dir" "$top" "$part" "${UNCOMPARED:-$here/uncompared.txt}" > "$dir/results.txt" 2> "$dir/complete.log" || fail "$dir/complete.log"
[ -s "$dir/results.txt" ] || fail "$dir/results.txt"
timeout "$limit" yosys-smtbmc -s bitwuzla --presat --keep-going -t 2 "$dir/determined.smt2" >> "$dir/complete.log" 2>&1
grep -q "Status: PASSED" "$dir/complete.log" || fail "$dir/complete.log"
if grep -q counts_ "$dir/box.v"; then         # a case without a claim must not be every case
  timeout "$limit" yosys-smtbmc -s bitwuzla -c -t 2 "$dir/determined.smt2" > "$dir/complete.cover.log" 2>&1
  grep -q "Status: PASSED" "$dir/complete.cover.log" || fail "$dir/complete.cover.log"
fi
# the same by induction over one step, with a certificate: the two steps may then start in any state
timeout "$limit" "$here/../../cvw-common/certify.sh" "$dir/determined.il" 1 "$dir/cert" > "$dir/cert.log" 2>&1 || { echo "FAIL certificate $name: see $dir/cert.log"; exit 1; }
[ "$(grep -c '^CHECKED' "$dir/cert.log")" = 2 ] || { echo "FAIL certificate $name: see $dir/cert.log"; exit 1; }
rm -f "$dir"/cert.*.{cnf,check} "$dir"/cert.aag "$dir"/{modules,box,determined}.il "$dir"/{box.json,determined.smt2}
echo "PASS $name"
echo "CHECKED certificate $name"
