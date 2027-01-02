#!/usr/bin/env bash
# run.sh: does the proof notice the past bugs?  Runs search.py on the unchanged RTL and on each patch in patches/, one after the other
# usage: run.sh <output directory> [name...]        for example: run.sh /tmp/past control csrrw_x0
# The result of a patch is
#   RANDOM     a claim (thm_*) fails in a run of a random program from reset, and the induction fails
#   DIRECTED   the same, but only in a run of the program that was written for this bug
#   INDUCTION  only the induction fails: this alone does not show that a claim is wrong
#   MISSED     the induction passes, and no claim fails
#   NO ANSWER  the solver or the simulator stopped without one, for example at its time limit
#   ERROR      anything else
# Writes results.tsv in the output directory.  Exits 0 only if the control passes and there is no ERROR and no NO ANSWER, and if no result is worse than that in results.tsv here.
# results.tsv is the test itself, with the proof and the programs of commit c4609dc.  A result can be better now, because the random programs got more resets and instructions after it.
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
[ $# -ge 1 ] || { echo "usage: run.sh <output directory> [name...]"; exit 1; }
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$1"
out=$(realpath "$1") failed=0
shift
[ $# -gt 0 ] || set -- control $(awk -F'\t' '$2 == "RUN" {print $10}' "$here/bugs.tsv")
export PYTHONDONTWRITEBYTECODE=1
printf 'patch\tpredicted\tresult\trandom programs\tdirected program\tinduction\twall time s\tCPU s\tlargest process kB\n' > "$out/results.tsv"
for name in "$@"; do
  line=$(python3 "$here/search.py" "$out" "$name" 2> "$out/$name.err" | tail -1)
  IFS='|' read -r _ random directed induction seconds cpu memory <<< "$(tr '\t' '|' <<< "$line")"
  runs="$random $directed"
  result=ERROR
  case "${induction:-none}" in
    fails*) if [[ "$random" == thm_* ]]; then result=RANDOM; elif [[ "$directed" == thm_* ]]; then result=DIRECTED; elif [[ "$runs" != *ERROR* ]]; then result=INDUCTION; else result="NO ANSWER"; fi ;;
    passes) [[ "$runs" == *thm_* || "$runs" == *ERROR* ]] || result=MISSED ;;
    *"no answer"*) result="NO ANSWER" ;;
  esac
  predicted=$(awk -F'\t' -v n="$name" '$10 == n {print $11}' "$here/bugs.tsv")
  if [ "$name" = control ]; then
    predicted=PASS
    if [ "$result" = MISSED ] && [[ "$runs" != *env_* ]]; then result=PASS; else result=ERROR; fi
  fi
  case "$result" in ERROR | "NO ANSWER") failed=1 ;; esac
  if [ -f "$here/results.tsv" ]; then
    want=$(awk -F'\t' -v n="$name" '$1 == n {print $3}' "$here/results.tsv")
    if [ "$want" != "$result" ]; then
      order="MISSED INDUCTION DIRECTED RANDOM" now=${order%%"$result"*} then=${order%%"$want"*}     # from bad to good
      if [[ "$order" == *"$result"* && "$order" == *"$want"* && ${#now} -gt ${#then} ]]; then echo "$name: $result, better than $want in results.tsv"; else echo "$name: $result, and not $want as in results.tsv"; failed=1; fi
    fi
  fi
  printf '%s\t' "$name" "$predicted" "$result" "${random:-}" "${directed:-}" "${induction:-}" "${seconds:-}" "${cpu:-}" >> "$out/results.tsv"
  echo "${memory:-}" >> "$out/results.tsv"
  echo "$result $name: random programs: ${random:-}; directed program: ${directed:-}; the induction ${induction:-}; ${seconds:-} s"
done
exit $failed
