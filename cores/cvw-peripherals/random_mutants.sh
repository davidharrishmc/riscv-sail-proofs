#!/usr/bin/env bash
# random_mutants.sh: plant bugs in Wally's peripherals at places that Yosys chooses, and see what the proofs for every run say
# usage: random_mutants.sh <work directory> [spi|gpio|pwm|plic|uart-send [number of a place...]]
#   <work directory> is empty or that of run.sh.  Without a block, all five run.  Place 0 is the control, the unchanged design.
# Each bug is one change of the netlist, made by the Yosys command mutate.  Results:
#   RESET      a run from reset breaks a rule, in this step
#   INDUCTION  the search from reset found nothing, and the induction of "job.sh prove" fails for these claims.  It may start in a state that no run reaches
#   PASSES     the search found nothing and the induction passes
#   ERROR      no result: a tool failed or was stopped, or the induction reached its time limit
# The control has to pass the same search, to the last step, and the same induction.
# JOBS, default 3; SEARCH and INDUCT, seconds for each, default 1200 and 7200; CONTROL, seconds for the search of the control, default 28800
# MEMORY=<GB>  start a bug only while this much memory is available
# Writes <work directory>/random/<block>/table.md.  Exits 0 only if each control that ran passes and there is no ERROR.
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
places=$here/../cvw-common/joints/random_places.py
seed=20270102 number=10
mkdir -p "$1/jobs"; work=$(cd "$1" && pwd); shift
cvw=$work/fetched/cvw
[ -d "$cvw/src" ] || bash "$here/fetch.sh" "$work/fetched" || exit 1
blocks=(spi gpio pwm plic uart-send)
if [ $# -gt 0 ]; then blocks=("$1"); shift; fi

# net <block>: the netlist before job.sh changes it for the solver, in $out/net.json, and the rest of its script, in $out/rest.ys
net() {
  local script=$work/jobs/prove-$1-wally/build.ys
  [ -s "$script" ] && grep -q '^write_smt2' "$script" || bash "$here/job.sh" "$work" prove "$1" wally || return 1
  sed '/^prep /,$d' "$script" > "$out/net.ys"
  printf 'proc\nflatten\nopt_expr -keepdc\nopt_clean\nwrite_json %s\n' "$out/net.json" >> "$out/net.ys"
  sed -n '/^prep /,/^check -assert/p' "$script" > "$out/rest.ys"
  # job.sh deletes the copy of this file after the proof.  The lines are the same as in the source
  mkdir -p "$work/jobs/prove-$1-wally"
  # shellcheck disable=SC2016
  [ "$1" != uart-send ] || sed 's/\$write("%c", Din);//' "$cvw/src/uncore/uartPC16550D.sv" > "$work/jobs/prove-$1-wally/uartPC16550D.sv"
  yosys -q "$out/net.ys" > "$out/net.log" 2>&1 || return 1
  sed -i "s#[^\"|]*/prove-$1-wally/uartPC16550D.sv#$cvw/src/uncore/uartPC16550D.sv#g" "$out/net.json"
}
smtbmc() { timeout "$1" yosys-smtbmc -s bitwuzla --presat "${@:2}" 2>&1 | tr '\b' '\n'; }
broken() { grep -ohE 'Assert failed in [^ ]+: .*' "$@" | sed 's/.*: //; s/.*[.]//' | sort -u; }
one() { # number of a place
  local n=$1 d=$out/$1 change="mutate -mode none" limit=${SEARCH:-1200} claim claims step
  rm -rf "$d"; mkdir -p "$d"
  (
    flock 9
    while [ "$(awk '/MemAvailable/ {print int($2 / 1048576)}' /proc/meminfo)" -lt "${MEMORY:-0}" ]; do sleep 20; done
  ) 9> "$out/lock"
  answer() { printf '%s\t%s\n' "$1" "$2" > "$d/result"; echo "$block $n $1 $2"; rm -f "$d"/*.smt2 "$d"/*.json; }
  if [ "$n" = 0 ]; then limit=${CONTROL:-28800}; else change="mutate $(awk -F'\t' -v n="$n" '$1 == n {print $2}' "$out/places.txt")"; fi
  if ! { yosys -q -p "read_json $out/net.json; $change; write_json $d/changed.json" &&
    "$places" name "$out/net.json" "$cvw/src" "$d/changed.json" "$d/net.json" &&
    { echo "read_json $d/net.json"; cat "$out/rest.ys"; echo "dffunmap
write_smt2 -wires $d/all.smt2
select -set rules t:\$assert n:*.m_* n:m_* %u %i
select -assert-min 1 @rules
delete t:\$assert @rules %d
opt_clean
write_smt2 -wires $d/rules.smt2"; } > "$d/build.ys" && yosys -q "$d/build.ys"; } > "$d/build.log" 2>&1; then answer ERROR "the changed design cannot be built"; return; fi
  smtbmc "$limit" -t "$steps" "$d/rules.smt2" > "$d/search.log"
  claim=$(broken "$d/search.log" | head -1)
  step=$(grep -o 'Checking assertions in step [0-9]*' "$d/search.log" | tail -1 | grep -o '[0-9]*$')
  if [ -n "$claim" ]; then answer RESET "\`$claim\` in step $step"; return; fi
  if grep -q 'Status: PASSED' "$d/search.log"; then step="passes all $steps steps"
  elif [ "$n" != 0 ] && ! grep -qE 'Status:|Traceback|rror' "$d/search.log"; then step="stopped by its time limit in step ${step:-0}"
  else answer ERROR "the search from reset gave no answer"; return; fi
  smtbmc "${INDUCT:-7200}" -t "$base" "$d/all.smt2" > "$d/base.log"
  smtbmc "${INDUCT:-7200}" -i -t "$k" "$d/all.smt2" > "$d/induction.log"
  claims=$(broken "$d/base.log" "$d/induction.log" | sed 's/.*/`&`/' | paste -sd' ')
  if [ -n "$claims" ]; then answer INDUCTION "$claims; the search $step"
  elif grep -q 'Status: PASSED' "$d/base.log" && grep -q 'Status: PASSED' "$d/induction.log"; then answer PASSES "the search $step"
  else answer ERROR "the induction gave no answer; the search $step"; fi
}
export -f one smtbmc broken
export places cvw

bad=0
for block in "${blocks[@]}"; do
  out=$work/random/$block; mkdir -p "$out"
  case $block in                                                 # steps of the search; base and k are those of job.sh
    spi) steps=60 base=20 k=4 ;;                                # a step is half a clock cycle
    gpio) steps=50 base=12 k=2 ;;
    pwm) steps=20 base=12 k=2 ;;
    plic) steps=45 base=44 k=2 ;;
    uart-send) steps=90 base=40 k=2 ;;
    *) echo "no such block: $block"; exit 1 ;;
  esac
  steps=${STEPS:-$steps}
  export block out steps base k
  net "$block" || { echo "ERROR: no netlist of $block"; bad=1; continue; }
  "$places" mark "$out/net.json" "$cvw/src" "$out/marked.json" claims || exit 1
  yosys -q -p "read_json $out/marked.json; mutate -list $((2 * number)) -seed $seed -o $out/list.txt a:rtl" > "$out/list.log" 2>&1 || exit 1
  "$places" pick "$out/net.json" "$cvw/src" "$out/list.txt" $number "$out/places.txt" || exit 1
  run=("$@"); [ $# -gt 0 ] || mapfile -t run < <(seq 0 $number)
  printf '%s\n' "${run[@]}" | xargs -P "${JOBS:-3}" -I{} bash -c 'one {}'
  {
    printf '| Number | Place | Kind | Result | Claim, or how far the search went |\n|---|---|---|---|---|\n'
    { printf '0\t\tnone\tnone\n'; cat "$out/places.txt"; } | while IFS= read -r line; do
      n=$(cut -f1 <<< "$line")
      [[ " ${run[*]} " == *" $n "* ]] || continue
      IFS=$'\t' read -r result detail < <(cat "$out/$n/result" 2> /dev/null || printf 'ERROR\tnot run, or stopped\n')
      echo "| $([ "$n" = 0 ] && echo control || echo "$n") | $(cut -f3 <<< "$line") | $(cut -f4 <<< "$line") | $result | $detail |"
    done
  } > "$out/table.md"
  for result in RESET INDUCTION PASSES ERROR; do echo "$block $result: $(grep -v '^| control' "$out/table.md" | grep -c "| $result |")"; done
  if grep -qE '^[|] control .*[|] (RESET|INDUCTION|ERROR) [|]' "$out/table.md"; then echo "The control of $block does not pass"; bad=1; fi
  ! grep -q '| ERROR |' "$out/table.md" || bad=1
done
exit $bad
