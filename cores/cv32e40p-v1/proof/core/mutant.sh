#!/usr/bin/env bash
# One mutant: RESET if a theorem fails in a run from reset, INDUCTION if only the induction step fails, PASSES if nothing fails (../patch.sh).
# The name "control" runs the same search on the unchanged RTL, which has to pass up to the depth: CONTROL or FAIL.
# The name "patch" takes the RTL from the directory TREE, for ../patch.sh, which has already run the induction step.
# Usage: mutant.sh <name> <guide> <work directory> [depth] [limit s]
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
name=$1 guide=$2 depth=${4:-16} limit=${5:-10000}
work=$3/$name; [ "$name" != control ] || work=$3/control_$guide
rm -rf "$work"; mkdir -p "$work"
tree=$here/../../cv32e40p; [ "$name" != patch ] || tree=$TREE
cp -rL "$tree/rtl" "$work/rtl"
[[ $name == @(control|patch) ]] || python3 "$here/mutate.py" "$here/mutants.txt" "$name" "$work/rtl" || { echo "ERROR $name: mutate"; exit 1; }
define=; [ "$guide" = 0 ] || define="-DGUIDE=$guide"
DEFS="$define" "$here/build.sh" "$work/guided" "$work/rtl" > "$work/guided.txt" 2>&1 || { echo "ERROR     $name: build"; exit 1; }
[[ $name == @(control|patch) ]] || DEFS= "$here/build.sh" "$work/full" "$work/rtl" > "$work/full.txt" 2>&1 || { echo "ERROR     $name: build"; exit 1; }
fails() { grep -aoE 'Assert failed in cv_refine: [^ ]*' "$1" | sed 's/.*: //' | sort -u | head -4 | tr '\n' ' '; }
laststep() { grep -aoE 'step [0-9]+' "$1" | tail -1; }
timeout "$limit" yosys-smtbmc -s bitwuzla --presat -t "$depth" --dump-vcd "$work/reset.vcd" "$work/guided/theorem.smt2" 2>&1 | stdbuf -oL tr '\r\b' '\n\n' | grep -a --line-buffered '##' > "$work/reset.log"
if [ "$name" = control ]; then
  if grep -q 'Status: PASSED' "$work/reset.log"; then echo "CONTROL   guide $guide: the unchanged RTL passes to $(laststep "$work/reset.log")"; exit 0; fi
  echo "FAIL      control $guide: $(fails "$work/reset.log")$(laststep "$work/reset.log")"; exit 1
fi
if grep -q 'Status: FAILED' "$work/reset.log"; then echo "RESET     $name: $(fails "$work/reset.log")at $(laststep "$work/reset.log"), guide $guide"; exit 0; fi
if [ "$name" = patch ]; then echo "SEARCH    patch: no failure from reset to $(laststep "$work/reset.log"), guide $guide"; exit 0; fi
timeout "$limit" yosys-smtbmc -s bitwuzla --presat -i -t 1 "$work/full/refine.smt2" 2>&1 | stdbuf -oL tr '\r\b' '\n\n' | grep -a --line-buffered '##' > "$work/step.log"
if grep -q 'Status: PASSED' "$work/step.log"; then echo "PASSES    $name"; exit 1; fi
if grep -q 'Status: FAILED' "$work/step.log"; then echo "INDUCTION $name: $(fails "$work/step.log")(no failure from reset to $(laststep "$work/reset.log"))"; exit 0; fi
echo "UNKNOWN   $name: time limit"; exit 1
