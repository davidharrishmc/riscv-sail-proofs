#!/usr/bin/env bash
# Break the RTL in the ways of mutants.txt.  Then the control: the unchanged RTL passes each of the same guided searches from
# reset, as far as the last step at which a mutant failed.  Usage: mutants.sh <work directory> [jobs]
# ONLY="name|name" runs some mutants.  Exits 0 if the proof fails for every mutant and every control passes.
# Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
work=$(realpath -m "$1") jobs=${2:-4}; mkdir -p "$work"
python3 "$here/mutate.py" "$here/mutants.txt" --list | grep -E "^(${ONLY:-.*}) " | xargs -P "$jobs" -L1 bash -c '"$0/mutant.sh" "$2" "$3" "$1"' "$here" "$work" | tee "$work/result.txt"
# "at step N, guide G": yosys-smtbmc numbers steps from 0, so a search of N + 1 steps ends with step N
sed -n 's/^RESET .*at step \([0-9]*\), guide \([0-9]*\)$/\2 \1/p' "$work/result.txt" | sort -k1,1n -k2,2nr | sort -u -k1,1n |
  xargs -P "$jobs" -L1 bash -c '"$0/mutant.sh" control "$2" "$1" $(($3 + 1))' "$here" "$work" | tee "$work/control.txt"
! grep -qvE '^(RESET|INDUCTION) ' "$work/result.txt" && ! grep -qv '^CONTROL ' "$work/control.txt"
