#!/usr/bin/env bash
# One mutant: RESET if a theorem fails in a run from reset, INDUCTION if only the induction step fails, MISSED if nothing fails.
# INDUCTION is weaker: the step may fail in a state that no program reaches.
# The search from reset asks for a failure in step 8, then 11 and 14, or with interrupts, which need more instructions first, in step 14, then 17
# and 11.  mutants.txt can name other steps, as guide@step.  It leaves out a proof of the steps before, which would take most of the time.
# So the step in the result need not be the first one with a failure.
# The name "control" checks that the unchanged RTL passes in the same narrowed environment: for every number of steps, by induction with the helper
# invariants, which are more claims and not assumptions.  With one fixed program (guide 256 and up) thm_wakes is not inductive, and the control
# checks each step up to the given one.  It gives CONTROL or FAIL.  That the environment has runs of that length is seen from the failing mutant.
# Usage: mutant.sh <name> <guide> <work directory> [last step of control]       LIMIT: seconds for each solver run
# Origin: cv32e40p-v1/proof/core/mutant.sh, changed to use sby.
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
name=$1 guide=${2%@*} last=${4:-11}
work=$3/$name; [ "$name" != control ] || work=$3/control_$guide
rm -rf "$work"; mkdir -p "$work/tree/vendor/lowrisc_ip/dv/sv" "$work/tree/vendor/lowrisc_ip/ip/prim"
tree=$(realpath "$here/../../cve2")
cp -RL "$tree/rtl" "$work/tree/rtl"
cp -RL "$tree/vendor/lowrisc_ip/ip/prim/rtl" "$work/tree/vendor/lowrisc_ip/ip/prim/rtl"
cp -RL "$tree/vendor/lowrisc_ip/dv/sv/dv_utils" "$work/tree/vendor/lowrisc_ip/dv/sv/dv_utils"
if [ "$name" != control ]; then
  python3 "$here/mutate.py" "$here/mutants.txt" "$name" "$work/tree/rtl" || { echo "ERROR     $name: mutate"; exit 1; }
  [ "$(diff -rq "$tree/rtl" "$work/tree/rtl" | wc -l)" = 1 ] || { echo "ERROR     $name: not one changed file"; exit 1; }
fi
cd "$here" || exit 1
fails() { grep -aoE 'Assert failed in cve2_refine: [^ ]*' "$1" | sed 's/.*: //' | sort -u | head -4 | tr '\n' ' '; }
laststep() { grep -aoE 'Checking assertions in step [0-9]+' "$1" | tail -1 | grep -oE 'step [0-9]+'; }
status() { cut -d' ' -f1 "$1/status" 2> /dev/null || echo none; }
export RTL=$work/tree
if [ "$name" = control ]; then
  task=controlall; [ $((guide & (256 | 1024))) != 256 ] || task=control   # thm_wakes is not inductive
  GUIDE=$guide DEPTH=$((last + 1)) LIMIT=${LIMIT:-14400} sby -f -d "$work/reset" core.sby $task > "$work/reset.log" 2>&1
  log=$work/reset/logfile.txt
  if [ "$(status "$work/reset")" = PASS ]; then
    if [ $task = control ]; then echo "CONTROL   guide $guide: the unchanged RTL passes to $(laststep "$log")"
    else echo "CONTROL   guide $guide: the unchanged RTL passes in every step, by induction"; fi
    exit 0
  fi
  echo "FAIL      control $guide: $(status "$work/reset") $(fails "$log")$(laststep "$log")"; exit 1
fi
searched= steps="8 11 14"; [ $((guide & 1)) = 0 ] || steps="14 17 11"
[[ $2 != *@* ]] || steps=${2#*@}
for step in $steps; do
  GUIDE=$guide SKIP=$step DEPTH=$((step + 1)) LIMIT=${LIMIT:-14400} sby -f -d "$work/reset$step" core.sby theorem > "$work/reset$step.log" 2>&1
  [ -s "$work/reset$step/model/design_prep.il" ] || { echo "ERROR     $name: build"; exit 1; }
  log=$work/reset$step/logfile.txt result=$(status "$work/reset$step")
  if [ "$result" = FAIL ]; then echo "RESET     $name: $(fails "$log")at $(laststep "$log"), guide $guide"; exit 0; fi
  searched+=" $step:$result"
done
LIMIT=${LIMIT:-7200} sby -f -d "$work/step" core.sby core > "$work/step.log" 2>&1
log=$work/step/logfile.txt
if [ "$(status "$work/step")" = PASS ]; then echo "MISSED    $name"; exit 1; fi
if grep -q 'induction: ##.*Status: failed' "$log"; then echo "INDUCTION $name: $(fails "$log")(from reset, step:result$searched, guide $guide)"; exit 0; fi
echo "UNKNOWN   $name: no answer"; exit 1
