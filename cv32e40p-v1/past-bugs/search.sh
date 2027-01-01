#!/usr/bin/env bash
# search.sh: search for a failing run from reset whose first instructions are fixed, for the past bugs that the frozen test
# caught by induction only.  Then the unchanged RTL has to pass the same search to the step at which the bug fails.
# usage: search.sh <output directory> [row...]        for example: search.sh /tmp/search R14 R43
# LIMIT=<seconds> is the time limit of each search.  Exits 0 only if each bug fails and each control passes.
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
[ $# -ge 1 ] || { echo "usage: search.sh <output directory> [row...]"; exit 1; }
mkdir -p "$1"
out=$(realpath "$1") limit=${LIMIT:-20000} failed=0
shift
here=$(cd "$(dirname "$0")" && pwd)
source=$here/../cv32e40p

# csrwi mie,8     csrsi mstatus,8     lw x10,0(x0)     an illegal instruction
mie="32'h30445073" mstatus="32'h30046073" load="32'h00002503" illegal="32'h33d08f73"
interrupt="-DGUIDE=1 -DSTART0=$mie -DSTART1=$mstatus"
waiting="-DGUIDE=2 -DSTART0=$mie -DSTART1=$mstatus -DSTART2=$load"

# the core of the proof, with one more line that includes guide_start.svh
[ ! -e "$out/core" ] || { echo "search.sh: $out/core exists"; exit 1; }
cp -rL "$here/../proof/core" "$out/core"
cp "$here/guide_start.svh" "$out/core/"
awk '/^  \/\/ outputs of the interrupt and debug interface/ {print "  `include \"guide_start.svh\""} {print}' "$here/../proof/core/cv_refine.sv" > "$out/core/cv_refine.sv"
[ "$(diff "$here/../proof/core/cv_refine.sv" "$out/core/cv_refine.sv" | grep -c '^[<>]')" = 1 ] || { echo "search.sh: the line before which the include belongs is not there once"; exit 1; }

# search <name> <patch or nothing> <options> <steps>
search() {
  local dir=$out/$1
  mkdir -p "$dir"
  cp -rL "$source/rtl" "$dir/rtl"
  [ -z "$2" ] || patch -s -p1 -d "$dir" < "$here/patches/$2.patch" || return 1
  DEFS=$3 "$out/core/build.sh" "$dir/build" "$dir/rtl" > "$dir/build.txt" 2>&1 || return 1
  timeout "$limit" yosys-smtbmc -s bitwuzla --presat -t "$4" --dump-vcd "$dir/reset.vcd" "$dir/build/theorem.smt2" 2>&1 | tr '\r\b' '\n\n' | grep -a '##' > "$dir/log.txt"
  [ -s "$dir/log.txt" ]                                      # yosys-smtbmc ends with an error also when it finds a failure
}
row() {
  local id=$1 name=$2 options=$3 depth=$4 step claims
  search "$id" "$name" "$options" "$depth" || { echo "ERROR     $id $name: see $out/$id"; failed=1; return; }
  if ! grep -q 'Status: FAILED' "$out/$id/log.txt"; then echo "NOTHING   $id $name: no failure found, see $out/$id/log.txt"; failed=1; return; fi
  step=$(grep -aoE 'step [0-9]+' "$out/$id/log.txt" | tail -1 | grep -oE '[0-9]+')
  claims=$(grep -aoE 'Assert failed in cv_refine: [^ ]*' "$out/$id/log.txt" | sed 's/.*: //' | sort -u | tr '\n' ' ')
  echo "RESET     $id $name: ${claims}at step $step"
  search "$id.control" "" "$options" $((step + 1))
  if grep -q 'Status: PASSED' "$out/$id.control/log.txt"; then echo "CONTROL   $id: the unchanged RTL passes to step $step"
  else echo "FAIL      $id control: see $out/$id.control/log.txt"; failed=1; fi
}
for id in "${@:-all}"; do
  known=0
  while read -r name patch depth options; do
    [ "$id" = all ] || [ "$id" = "$name" ] || continue
    known=1
    row "$name" "$patch" "$options" "$depth"
  done << ROWS
R44 jump_no_irq 16 $interrupt
R26 mie_stale 16 $interrupt
R14 irq_vector_shift 16 $interrupt
R43 ebreak_mie 16 -DGUIDE=4 -DSTART0=$mstatus
R22 flush_mepc 18 $waiting
R23 flush_mcause 18 $waiting
R24 flush_mtvec 18 $waiting
R21 illegal_sticky 18 $waiting -DSTART3=$illegal
ROWS
  [ $known = 1 ] || { echo "search.sh: no row $id"; failed=1; }
done
exit $failed
