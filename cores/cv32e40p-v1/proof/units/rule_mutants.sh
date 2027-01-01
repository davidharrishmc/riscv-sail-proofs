#!/usr/bin/env bash
# Change the rule that joins the core to its multiplier and divider (../core/mdu_rule.sv) in the ways of rule_mutants.txt.
# A weaker rule must fail in the proof of the unit under the rule, and only there; a wrong rule must fail in the core.  Usage: rule_mutants.sh <work directory> [jobs]
# The control is the proof itself, with the unchanged rule.  Exits 0 if every change is noticed on the side that the list names.  ONLY="name|name" runs some of them.
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
work=$(realpath -m "$1"); mkdir -p "$work"
one() {
  local name=$1 side=$2 work=$3/$1 failed other
  rm -rf "${work:?}"; mkdir -p "$work"
  cp -RL "$here/.." "$work/proof"; ln -s "$(realpath "$here/../../cv32e40p")" "$work/cv32e40p"
  python3 "$here/../core/mutate.py" "$here/rule_mutants.txt" "$name" "$work/proof/core" || { echo "ERROR     $name: mutate"; return 1; }
  if [ "$side" = core ]; then CERTIFY=0 "$work/proof/core/check.sh" "$work/out" > "$work/proof.txt" 2>&1
  else ONLY=$side "$work/proof/units/check.sh" "$work/out" > "$work/proof.txt" 2>&1; fi
  failed=$(grep -a '^FAIL' "$work/proof.txt" | sed 's/^FAIL //; s/: see.*//' | sort -u)
  if [ "$side" = core ]; then failed=$(grep -x 'core first cycle\|core induction' <<< "$failed"); other=$(grep -a '^FAIL core \(build\|has only\)' "$work/proof.txt")
  else other=$(grep -v "${side}joint" <<< "$failed"); fi
  if [ -z "$failed" ]; then echo "PASSES    $name"; elif [ -n "$other" ]; then echo "ERROR     $name: $other"
  else echo "NOTICED   $name: $(tr '\n' ';' <<< "$failed")"; fi
}
export -f one; export here
python3 "$here/../core/mutate.py" "$here/rule_mutants.txt" --list | grep -E "^(${ONLY:-.*}) " | xargs -P "${2:-2}" -L1 bash -c 'one "$1" "$2" "$0"' "$work" | tee "$work/result.txt"
[ -s "$work/result.txt" ] && ! grep -qv '^NOTICED ' "$work/result.txt"
