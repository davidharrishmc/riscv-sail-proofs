#!/usr/bin/env bash
# complete.sh: the assertions of a comparison fix every result of Sail, except for the lines of uncompared.txt.  determined.py explains the proof
# usage: complete.sh <name of the step> <directory with modules.il> <top module> <part>        prints PASS or FAIL
# Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
name=$1 dir=$2 top=$3 part=$4
limit=${LIMIT:-86400}
fail() { echo "FAIL $name complete: see $1"; exit 1; }
rm -f "$dir/determined.smt2"
timeout "$limit" python3 "$here/determined.py" "$dir" "$top" "$part" "${UNCOMPARED:-$here/../uncompared.txt}" > "$dir/results.txt" 2> "$dir/complete.log" || fail "$dir/complete.log"
for solver in bitwuzla z3; do      # there is no certificate, so two solvers have to agree
  timeout "$limit" yosys-smtbmc -s $solver --presat -t 2 "$dir/determined.smt2" > "$dir/complete.$solver.log" 2>&1
  grep -q "Status: PASSED" "$dir/complete.$solver.log" || fail "$dir/complete.$solver.log"
done
if grep -q counts_ "$dir/box.v"; then
  timeout "$limit" yosys-smtbmc -s bitwuzla -c -t 2 "$dir/determined.smt2" > "$dir/complete.cover.log" 2>&1
  grep -q "Status: PASSED" "$dir/complete.cover.log" || fail "$dir/complete.cover.log"
fi
rm -f "$dir"/box.{il,json}      # solver_files.py reads determined.il
echo "PASS $name complete"
