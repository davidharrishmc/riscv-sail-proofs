#!/usr/bin/env bash
# patch.sh: does the proof notice a change to the RTL?  Runs one patch, and then its control, the unchanged RTL.
# Usage: patch.sh <patch file> <work directory> ["guide..."]
# The patch is for a copy of the directory cv32e40p, such as the output of diff -u or git diff; the RTL itself is not changed.
#   PROOF      the assertions that fail in the first cycle or the induction step of the whole proof
#   RESET      a theorem fails in a run from reset.  Read it, *.vcd in the work directory: this is normally a real error, but thm_exres and
#              thm_trap also fix some inner timing of this version (../past-bugs/README.md, R25 and R41)
#   INDUCTION  the proof fails, and no search from reset found a run up to its depth or time limit
#   PASSES     the proof passes with the change.  Somebody has to decide: either no program goes wrong (PASS), or the proof does not see the error (MISSED)
#   CONTROL    the unchanged RTL passes the same search to the same step, and the same proof if only that failed
# The searches from reset of the core use the guides (GUIDE in core/cv_refine.sv) one after the other, LIMIT=1800 seconds each.
# Exits 0 only if every changed file is in the proof, the proof fails for every change and every control passes.
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source=$here/../cv32e40p

[ $# -ge 2 ] || { echo "usage: patch.sh <patch file> <work directory> [\"guide...\"]"; exit 1; }
patch=$(realpath "$1") work=$(realpath -m "$2") guides=${3:-4 3 1 36 0} limit=${LIMIT:-1800} failed=0
export TREE=$work/tree
[ ! -e "$work" ] || { echo "patch.sh: $work exists"; exit 1; }
mkdir -p "$TREE"
cp -rL "$source/rtl" "$source/bhv" "$TREE/"
for strip in 1 0 2 3 4 5 6 7 8 9; do
  if patch -s -f --dry-run -p$strip -d "$TREE" < "$patch" > "$work/patch.txt" 2>&1; then patch -s -f --no-backup-if-mismatch -p$strip -d "$TREE" < "$patch"; break; fi
done
changed=$(cd "$TREE" && find rtl bhv -type f | sort | while read -r file; do cmp -s "$file" "$source/$file" || echo "$file"; done)
[ -n "$changed" ] || { echo "patch.sh: the patch does not apply or changes nothing"; exit 1; }
parts=
for file in $changed; do
  name=$(basename "$file" .sv)
  case $file in
    rtl/cv32e40p_mult.sv) add="mul:8" ;;
    rtl/cv32e40p_alu_div.sv) add="div:40" ;;
    rtl/cv32e40p_alu.sv | rtl/cv32e40p_popcnt.sv | rtl/cv32e40p_ff_one.sv) add="core div:40" ;;
    rtl/include/*) add="core mul:8 div:40" ;;
    bhv/cv32e40p_sim_clock_gate.sv) add="gate:8" ;;
    *) if [[ $file == rtl/* ]] && grep -qw "$name" "$here/core/build.sh"; then add=core; else add=; echo "NOT IN THE PROOF: $file"; failed=1; fi ;;
  esac
  echo "$file: ${add:-none}"
  for part in $add; do [[ " $parts " == *" $part "* ]] || parts="$parts $part"; done
done

# solve <directory> <log> <options...>: the whole proof of the core, one of its two steps
solve() {
  local dir=$1 log=$2; shift 2
  timeout "${PROOF_LIMIT:-20000}" yosys-smtbmc -s bitwuzla --presat "$@" -t 1 "$dir/refine.smt2" 2>&1 | tr '\r\b' '\n\n' | grep -a '##' > "$log"
  grep -q 'Status: PASSED' "$log"
}
fails() { grep -ahoE 'Assert failed in cv_refine: [^ ]*' "$@" 2> /dev/null | sed 's/.*: //' | sort -u | head -6 | tr '\n' ' '; }
core() {
  local dir=$work/core guide line step broken result=
  mkdir -p "$dir"
  DEFS="" "$here/core/build.sh" "$dir/full" "$TREE/rtl" > "$dir/full.txt" 2>&1 || { echo "ERROR     core: build, see $dir/full.txt"; return 1; }
  if solve "$dir/full" "$dir/base.log" && solve "$dir/full" "$dir/step.log" -i; then echo "PASSES    core: the proof passes with the change"; return 1; fi
  broken=$(fails "$dir"/base.log "$dir"/step.log)
  [ -n "$broken" ] || { echo "UNKNOWN   core: no answer for the proof, see $dir"; return 1; }
  echo "PROOF     core: $broken"
  for guide in $guides; do
    line=$("$here/core/mutant.sh" patch "$guide" "$dir/guide_$guide" 16 "$limit")
    echo "$line"
    if [[ $line == RESET* ]]; then result=$line; break; fi
  done
  if [ -n "$result" ]; then
    step=$(sed -n 's/.*at step \([0-9]*\), guide.*/\1/p' <<< "$result")
    "$here/core/mutant.sh" control "$guide" "$dir" $((step + 1)) 20000
  else
    echo "INDUCTION core: $broken"
    DEFS="" "$here/core/build.sh" "$dir/control" > "$dir/control.txt" 2>&1 && solve "$dir/control" "$dir/control_base.log" && solve "$dir/control" "$dir/control_step.log" -i &&
      echo "CONTROL   core: the proof of the unchanged RTL passes" || { echo "FAIL      control core: see $dir"; return 1; }
  fi
}
for part in $parts; do
  echo "== ${part%:*}"
  if [ "$part" = core ]; then core || failed=1; else PART=$part LIMIT=${PROOF_LIMIT:-6000} "$here/units/mutants.sh" "$work/${part%:*}" 1 || failed=1; fi
done
if [ $failed = 0 ]; then echo "CAUGHT, and every control passed"; else echo "NOT CAUGHT, or a control or a step failed"; fi
exit $failed
