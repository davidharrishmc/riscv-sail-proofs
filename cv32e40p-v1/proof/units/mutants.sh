#!/usr/bin/env bash
# Break the multiplier, the divider and the clock gate in the ways of mutants.txt.  Usage: mutants.sh <work directory> [jobs]
# RESET: a theorem fails in a run from reset.  INDUCTION: only a step of the proof fails.
# Then the control: the unchanged RTL passes the same search as far as the last step at which a mutant of its unit failed.
# Exits 0 if no mutant is missed and every control passes.  ONLY="name|name" runs some of them.
# PART=<part>:<depth> runs the RTL in the directory TREE instead, for ../patch.sh, also with the control if only a step of the proof fails.
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
work=$(realpath -m "$1"); mkdir -p "$work"
one() {
  local name=$1 part=${2%:*} depth=${2#*:} work=$3/$1 limit=${LIMIT:-20000} il failed step
  [ "$name" != control ] || work=$3/control_$part
  rm -rf "$work"; mkdir -p "$work/copy"
  local tree=$here/../../cv32e40p; [ "$name" != patch ] || tree=$TREE
  cp -rL "$tree/rtl" "$tree/bhv" "$work/copy/"
  [[ $name == @(control|patch) ]] || python3 "$here/../core/mutate.py" "$here/mutants.txt" "$name" "$work/copy" || { echo "ERROR     $name: mutate"; return 1; }
  if [ "$part" = gate ]; then LIMIT=$limit "$here/gate.sh" "$work/proof" "$work/copy" > "$work/proof.txt" 2>&1; il=$work/proof/gate.il
  else ONLY=$part LIMIT=$limit "$here/check.sh" "$work/proof" "$work/copy/rtl" > "$work/proof.txt" 2>&1; il=$work/proof/$part/design.il; fi
  failed=$(grep -a '^FAIL' "$work/proof.txt" | sed 's/^FAIL //; s/: see.*//' | head -3 | tr '\n' ';')
  if [ "$name" != control ] && [ -z "$failed" ]; then echo "PASSES    $name"; return 1; fi
  [ -f "$il" ] || { echo "ERROR     $name: $failed"; return 1; }
  # the theorems alone, from reset, for the multiplier and the divider with the operands of GUIDE
  if [ "$part" != gate ]; then
    DEFS="-D GUIDE=1" BUILD_ONLY=1 ONLY=$part "$here/check.sh" "$work/guided" "$work/copy/rtl" > "$work/guided.txt" 2>&1
    il=$work/guided/$part/design.il
    grep -q guide_few "$il" || { echo "ERROR     $name: guide"; return 1; }
  fi
  # step2_thm_ready, and step2_thm_other and step5_thm, or step7_thm and step8_low; not split4_thm, which is a lemma
  local theorems='*step*_thm*'; [ "$part" != gate ] || theorems='*thm_*'
  yosys -q -p "read_rtlil $il; delete t:\$cover; select -set t t:\$assert */$theorems %i t:\$assert */*step8_low* %i %u; select -assert-min $([ "$part" = gate ] && echo 2 || echo 3) @t; select -assert-max 3 @t; delete t:\$assert @t %d; opt_clean; dffunmap; write_smt2 -wires $work/theorem.smt2" > "$work/theorem.txt" 2>&1 || { echo "ERROR     $name: theorem"; return 1; }
  timeout "$limit" yosys-smtbmc -s bitwuzla --presat -t "$depth" --dump-vcd "$work/reset.vcd" "$work/theorem.smt2" 2>&1 | stdbuf -oL tr '\r\b' '\n\n' | grep -a --line-buffered '##' > "$work/reset.log"
  step=$(grep -aoE 'step [0-9]+' "$work/reset.log" | tail -1)
  if [ "$name" = control ]; then
    if [ -z "$failed" ] && grep -q 'Status: PASSED' "$work/reset.log"; then echo "CONTROL   $part: the unchanged RTL passes to $step"; else echo "FAIL      control $part: $failed $step"; fi
  elif grep -q 'Status: FAILED' "$work/reset.log"; then echo "RESET     $name: $(grep -aoE 'Assert failed in .*' "$work/reset.log" | sed 's/.*: //' | sort -u | tr '\n' ' ')at $step, part $part"
  else echo "INDUCTION $name: $failed (no failure from reset to $step)"; fi
}
export -f one; export here
list() { if [ -n "${PART:-}" ]; then echo "patch $PART"; else python3 "$here/../core/mutate.py" "$here/mutants.txt" --list | grep -E "^(${ONLY:-.*}) "; fi; }
controls() {
  sed -n 's/^RESET .*at step \([0-9]*\), part \([a-z]*\)$/\2 \1/p' "$work/result.txt" | sort -k1,1 -k2,2nr | sort -u -k1,1
  if [ -n "${PART:-}" ] && grep -q '^INDUCTION' "$work/result.txt"; then echo "${PART%:*} $((${PART#*:} - 1))"; fi
}
list | xargs -P "${2:-3}" -L1 bash -c 'one "$1" "$2" "$0"' "$work" | tee "$work/result.txt"
controls |
  xargs -P "${2:-3}" -L1 bash -c 'one control "$1:$(($2 + 1))" "$0"' "$work" | tee "$work/control.txt"
! grep -qvE '^(RESET|INDUCTION) ' "$work/result.txt" && ! grep -qv '^CONTROL ' "$work/control.txt"
