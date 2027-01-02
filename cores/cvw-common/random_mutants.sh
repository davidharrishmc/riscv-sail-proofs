#!/usr/bin/env bash
# random_mutants.sh: plant bugs in a core at places that Yosys chooses, and see what the proof of Theorem 1 says
# usage: random_mutants.sh <directory of the core proof> <sby file> <number> <seed> <cycles> <output directory> [number of a place...]
#   The scripts with the same name in ../cvw-rv32e and ../cvw-rv32imc/core call it, and have the seed.  0 is the control, the unchanged netlist.
# Each bug is one change of the netlist that the solver step "core" reads, made by the Yosys command mutate.  Results:
#   RESET      a run from reset breaks a claim of the theorem, in this step
#   INDUCTION  the search from reset found nothing in its time, and the induction fails for these claims.  It may start in a state that no program reaches
#   PASSES     the search found nothing and the induction passes
#   ERROR      no result: a tool failed or was stopped, or the induction reached its time limit
# The control has to pass the same search, to the last cycle, and the same induction.
# JOBS, default 4; SEARCH and INDUCT, seconds for each, default 1200 and 7200; CONTROL, seconds for the search of the control, default 28800
# MEMORY=<GB>  start a bug only while this much memory is available
# Writes <output directory>/table.md, with the places that it ran.  Exits 0 only if the control passes, if it ran, and there is no ERROR.
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
proof=$(cd "$1" && pwd) sby=$2 number=$3 seed=$4 cycles=$5
out=$(mkdir -p "$6" && cd "$6" && pwd)
shift 6
src=$here/src
[ -d "$src" ] || { echo "First run ../cvw-common/fetch-rtl.sh"; exit 1; }
export here proof sby cycles out src

"$proof/joints.sh" "$src" "$out/net_core" > "$out/net_core.log" 2>&1 || { echo "ERROR: no netlist, see $out/net_core.log"; exit 1; }
"$here/joints/random_places.py" mark "$out/net_core/net.json" "$src" "$out/marked.json" || exit 1
# twice as many as needed, because pick leaves out clock pins
yosys -q -p "read_json $out/marked.json; mutate -list $((2 * number)) -seed $seed -o $out/list.txt a:rtl" > "$out/list.log" 2>&1 || { echo "ERROR: no list, see $out/list.log"; exit 1; }
"$here/joints/random_places.py" pick "$out/net_core/net.json" "$src" "$out/list.txt" "$number" "$out/places.txt" || exit 1

run() { # task, directory of the netlist, limit in s
  (cd "$proof" && DEPTH=$cycles OUT=$2 LIMIT=$3 sby -f -j 1 -d "$2/sby_$1" "$sby" "$1") > "$2/$1.txt" 2>&1
}
broken() { grep -oE 'Assert failed in [^ ]+: .*' "$1/logfile.txt" | sed 's/.*: //' | sort -u; }
one() { # number of a place
  local n=$1 d=$out/$1 change search claim step="" limit=${SEARCH:-1200} claims
  rm -rf "$d"; mkdir -p "$d/net_core"
  (
    flock 9
    while [ "$(awk '/MemAvailable/ {print int($2 / 1048576)}' /proc/meminfo)" -lt "${MEMORY:-0}" ]; do sleep 20; done
    [ "${MEMORY:-0}" = 0 ] || sleep 20                                  # so that the next one sees what this one needs
  ) 9> "$out/lock"
  change="mutate -mode none"
  if [ "$n" = 0 ]; then limit=${CONTROL:-28800}; else change="mutate $(awk -F'\t' -v n="$n" '$1 == n {print $2}' "$out/places.txt")"; fi
  answer() { printf '%s\t%s\n' "$1" "$2" > "$d/result"; echo "$n $1 $2"; [ "$n" = 0 ] || rm -rf "$d"/sby_*/{model,src} "$d/net_core" "$d/changed.json"; }
  if ! yosys -q -p "read_json $out/net_core/net.json; $change; write_json $d/changed.json" > "$d/mutate.log" 2>&1 ||
    ! "$here/joints/random_places.py" name "$out/net_core/net.json" "$src" "$d/changed.json" "$d/net_core/net.json" >> "$d/mutate.log" 2>&1; then answer ERROR "the change cannot be made"; return; fi
  run core_theorem "$d" "$limit"
  search=$d/sby_core_theorem
  claim=$(broken "$search" | head -1)
  step=$(grep -o 'Checking assertions in step [0-9]*' "$search/logfile.txt" | tail -1 | grep -o '[0-9]*$')
  if [ -n "$claim" ]; then answer RESET "\`$claim\` in step $step"; return; fi
  if grep -qs '^PASS 0 ' "$search/status"; then step="passes all $cycles cycles"
  elif [ "$n" != 0 ] && grep -qs '^TIMEOUT ' "$search/status"; then step="stopped by its time limit in step ${step:-0}"
  else answer ERROR "the search from reset gave no answer"; return; fi
  run core "$d" "${INDUCT:-7200}"
  claims=$(broken "$d/sby_core" | sed 's/.*/`&`/' | paste -sd' ')
  if [ -n "$claims" ]; then answer INDUCTION "$claims; the search $step"
  elif grep -qs '^PASS 0 ' "$d/sby_core/status"; then answer PASSES "the search $step"
  else answer ERROR "the induction gave no answer; the search $step"; fi
}
export -f one run broken
if [ $# = 0 ]; then mapfile -t places < <(seq 0 "$number"); else places=("$@"); fi
printf '%s\n' "${places[@]}" | xargs -P "${JOBS:-4}" -I{} bash -c 'one {}'

listed() { [[ " ${places[*]} " == *" $1 "* ]]; }
# with numbers, the table has only these places
get() { cat "$out/$1/result" 2> /dev/null || printf 'ERROR\tnot run, or stopped\n'; }
{
  printf '| Number | Place | Kind | Result | Claim, or how far the search went |\n|---|---|---|---|---|\n'
  if listed 0; then IFS=$'\t' read -r result detail < <(get 0); echo "| control | none | none | $result | $detail |"; fi
  while IFS=$'\t' read -r n _ place kind; do
    listed "$n" || continue
    IFS=$'\t' read -r result detail < <(get "$n")
    echo "| $n | $place | $kind | $result | $detail |"
  done < "$out/places.txt"
} > "$out/table.md"
bad=0
for result in RESET INDUCTION PASSES ERROR; do echo "$result: $(grep -v '^| control' "$out/table.md" | grep -c "| $result |")"; done
! listed 0 || grep -q '^| control .*| PASSES |' "$out/table.md" || { echo "The control does not pass"; bad=1; }
! grep -q '| ERROR |' "$out/table.md" || bad=1
exit $bad
