#!/usr/bin/env bash
# Break the multiplier, the divider, their part of the EX block and the clock gate in the ways of mutants.txt.
# RESET: a claim of the contract fails in a run from reset.  INDUCTION: only a step of the proof fails.  MISSED: nothing fails.
# The operands of the search from reset are those of GUIDE in md_equiv.sv.  Then the control: the unchanged RTL passes the same search, with the
# same operations and in the same step, for every step at which a planted bug was found.
# usage: mutants.sh <work directory> [jobs]     ONLY="name|name" runs some of them.  LIMIT: seconds for each solver run
# Exits 0 if no planted bug is missed and every control passes.
# Origin: cv32e40p-v1/proof/units/mutants.sh, changed to use sby and to search one step.
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$1"; work=$(cd "$1" && pwd)
export LIMIT=${LIMIT:-14400}
fails() { grep -aoE 'Assert failed in [^ ]*: [^ ]*' "$1" | sed 's/.*: //' | sort -u | tr '\n' ' '; }
search() { # directory with the tree, mask, step: status of the search from reset, in $status and $log
  local dir=$1
  DEFS="-D GUIDE=$2" BUILD=1 REPO=$dir/tree "$here/check.sh" "$dir/guided" 1 > "$dir/guided.txt" 2>&1
  yosys -q -p "read_rtlil $dir/guided/md/design.il; select -assert-min 1 t:\$assume */*guide_few* %i; chformal -assert2assume */*thm_md*; delete t:\$cover; select -set t t:\$assert */*_thm_* %i; select -assert-count 3 @t; delete t:\$assert @t %d; setattr -unset keep t:\$mul; opt_clean; write_rtlil $dir/theorem.il" > "$dir/theorem.txt" 2>&1 || { status=ERROR; return; }
  IL=$dir/theorem.il MODE=bmc SKIP=$3 DEPTH=$(($3 + 1)) sby -f -d "$dir/reset" "$here/step.sby" > /dev/null 2>&1
  status=$(cut -d' ' -f1 "$dir/reset/status" 2> /dev/null || echo none) log=$dir/reset/logfile.txt
}
one() {
  local name=$1 part=${2%%:*} mask=${2#*:} dir=$3/$1 step task status=none log="" tree
  step=${mask#*@} mask=${mask%@*}
  [ "$name" != control ] || dir=$3/control_$part${mask}_$step
  tree=$(realpath "$here/../../cve2")
  rm -rf "$dir"; mkdir -p "$dir/tree/vendor/lowrisc_ip/dv/sv" "$dir/tree/vendor/lowrisc_ip/ip/prim"
  cp -RL "$tree/rtl" "$dir/tree/rtl"
  cp -RL "$tree/vendor/lowrisc_ip/ip/prim/rtl" "$dir/tree/vendor/lowrisc_ip/ip/prim/rtl"
  cp -RL "$tree/vendor/lowrisc_ip/dv/sv/dv_utils" "$dir/tree/vendor/lowrisc_ip/dv/sv/dv_utils"
  if [ "$name" != control ]; then
    python3 "$here/../core/mutate.py" "$here/mutants.txt" "$name" "$dir/tree/rtl" || { echo "ERROR     $name: mutate"; return; }
    [ "$(diff -rq "$tree/rtl" "$dir/tree/rtl" | wc -l)" = 1 ] || { echo "ERROR     $name: not one changed file"; return; }
  fi
  if [ "$part" = gate ]; then
    # the control of the clock gate is its proof, for every number of steps
    task=gate_theorem; [ "$name" != control ] || task=gate
    (cd "$here" && REPO=$dir/tree sby -f -d "$dir/reset" gate.sby $task) > /dev/null 2>&1
    status=$(cut -d' ' -f1 "$dir/reset/status" 2> /dev/null || echo none) log=$dir/reset/logfile.txt step="" mask=""
  else search "$dir" "$mask" "$step"; fi
  if [ "$name" = control ]; then
    if [ "$status" = PASS ]; then echo "CONTROL   $part ${mask:+funct3 mask $mask, step }$step: the unchanged RTL passes"; else echo "FAIL      control $2: $status"; fi
  elif [ "$status" = FAIL ]; then echo "RESET     $name: $(fails "$log")at $(grep -aoE 'Checking assertions in step [0-9]+' "$log" | tail -1 | grep -oE 'step [0-9]+'), search $2"
  elif [ "$part" = md ] && MD=1 REPO=$dir/tree "$here/check.sh" "$dir/proof" 1 > "$dir/proof.txt" 2>&1; then echo "MISSED    $name (from reset: $status)"
  elif [ "$part" = md ]; then echo "INDUCTION $name: $(grep -a '^FAIL' "$dir/proof.txt" | head -3 | sed 's/^FAIL //; s/: see.*//' | tr '\n' ';') (from reset: $status), search $2"
  else echo "MISSED    $name (from reset: $status)"; fi
}
export -f one search fails; export here
python3 "$here/../core/mutate.py" "$here/mutants.txt" --list | grep -E "^(${ONLY:-.*}) " |
  xargs -P "${2:-3}" -L1 bash -c 'one "$1" "$2" "$0"' "$work" | tee "$work/result.txt"
sed -n 's/^RESET .*, search \(.*\)$/\1/p' "$work/result.txt" | sort -u |
  xargs -r -P "${2:-3}" -L1 bash -c 'one control "$1" "$0"' "$work" | tee "$work/control.txt"
[ -s "$work/result.txt" ] && ! grep -qvE '^(RESET|INDUCTION) ' "$work/result.txt" && ! grep -qv '^CONTROL ' "$work/control.txt"
