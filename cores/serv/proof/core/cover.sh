#!/usr/bin/env bash
# Reach every cover of serv_cover.svh from reset.  Usage: cover.sh <outdir> <timeout s> [depth] [serv rtl directory] [cover...]
# With names of covers only these: ../../planted-bugs/run.py uses that.
# Adapted from cv32e40p-v1/proof/core/cover.sh
# Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=$1; limit=$2; depth=${3:-112}
keep='select -assert-min 49 t:$cover'
if [ $# -gt 4 ]; then
  names=("${@:5}")
  keep="select -set keep ${names[*]/#/*/} %% t:\$cover %i; select -assert-count ${#names[@]} @keep; delete t:\$cover @keep %d"
fi
DEFS="${DEFS:-} -DCOVER" "$here/build.sh" "$out" "${4:-$here/../../rtl/serv/rtl}" || { echo "FAIL covers: build"; exit 1; }
yosys -q -p "read_rtlil $out/refine.il; delete t:\$assert; $keep; opt_clean; dffunmap; write_rtlil $out/cover.il; write_smt2 -wires $out/cover.smt2" || exit 1
timeout "$limit" yosys-smtbmc -s bitwuzla --presat -c -t "$depth" "$out/cover.smt2" > "$out/cover.raw" 2>&1
code=$?
# the spinner of yosys-smtbmc can stand in front of a message on the same line, so split the lines and do not drop them
tr '\r\b' '\n\n' < "$out/cover.raw" | grep -aoE '(Checking cover|Reached cover|Unreached cover|Status:).*' > "$out/cover.log"
want=$(grep -c '^; yosys-smt2-cover' "$out/cover.smt2")
got=$(grep 'Reached cover' "$out/cover.log" | sed 's/.* at //' | sort -u | wc -l)
echo "covers reached: $got of $want"
grep 'Unreached cover' "$out/cover.log"
if [ "$code" = 0 ] && [ "$got" = "$want" ] && grep -q 'Status: PASSED' "$out/cover.log"; then echo "PASS covers"; else echo "FAIL covers, exit code $code, see $out/cover.log"; exit 1; fi
