#!/usr/bin/env bash
# run.sh: does a planted bug give a wrong result in a simulation?  Runs the unchanged core and changed ones on a program, with
# 8 seeds and 5 bus latencies each, and compares all their stores.
# usage: run.sh <output directory> [jobs]        needs Verilator and a C++ compiler
# Exits 0 only if the unchanged core is right in all of its 40 runs of each program.  The results of the changed cores are only printed.
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
[ $# -ge 1 ] || { echo "usage: run.sh <output directory> [jobs]"; exit 1; }
mkdir -p "$1"
out=$(realpath "$1") jobs=${2:-1} failed=0
here=$(cd "$(dirname "$0")" && pwd)
core=$here/../.. proof=$here/../../proof
export out here core proof

# build <name>: a Verilator model of the unchanged core (unchanged), with a patch of ../patches, or with a mutant of ../../proof
build() {
  local name=$1 dir=$out/$1 file files=
  rm -rf "$dir"
  mkdir -p "$dir"
  cp -r "$core/cv32e40p/rtl" "$core/cv32e40p/bhv" "$dir/"
  case $name in
    unchanged) ;;
    div_zerosign) python3 "$proof/core/mutate.py" "$proof/units/mutants.txt" $name "$dir" ;;
    sleep_busy | wb_stall) python3 "$proof/core/mutate.py" "$proof/core/mutants.txt" $name "$dir/rtl" ;;
    *) patch -s -p1 -d "$dir" < "$here/../patches/$name.patch" ;;
  esac || { echo "$name: the change does not apply"; return 1; }
  for file in $(sed -nE 's|^\$\{DESIGN_RTL_DIR\}/((include/)?[a-z0-9_]+\.sv)$|\1|p' "$core/cv32e40p/cv32e40p_manifest.flist"); do files="$files $dir/rtl/$file"; done
  verilator --cc --exe --build -j 1 -Wno-fatal -Wno-lint -Wno-style -O3 --top-module cv32e40p_core "-I$dir/rtl/include" --Mdir "$dir/obj" \
    $files "$dir/bhv/cv32e40p_sim_clock_gate.sv" "$here/tb.cpp" -o sim > "$dir/build.log" 2>&1 || { echo "$name: does not build, see $dir/build.log"; return 1; }
}
export -f build

# compare <program> <first argument after the latency> <name...>
compare() {
  local program=$1 irq=$2 name seed latency same first reference=$out/$1.txt
  shift 2
  "$out/unchanged/obj/sim" "$here/$program.bin" 1 1 $irq > "$reference"
  if [ "$(tail -1 "$reference")" != END ] || grep -q '^700 ' "$reference"; then echo "$program: the unchanged core is wrong, see $reference"; failed=1; fi
  for name in unchanged "$@"; do
    same=0 first=
    for latency in 1 3 8 20 60; do
      for seed in 1 2 3 4 5 6 7 8; do
        "$out/$name/obj/sim" "$here/$program.bin" $seed $latency $irq > "$out/$name/stores.txt"
        if cmp -s "$reference" "$out/$name/stores.txt"; then same=$((same + 1))
        elif [ -z "$first" ]; then first=", first difference with seed $seed and latency $latency: $(diff "$reference" "$out/$name/stores.txt" | sed -n '2,4p' | tr '\n' ' ')... $(tail -1 "$out/$name/stores.txt")"; fi
      done
    done
    echo "$program $name: $same of 40 runs make the expected stores$first"
    [ $name != unchanged ] || [ $same = 40 ] || failed=1
  done
}

patches="a_carry a_instret a_intprio a_jalrld a_linger a_miebyp a_nowake a_vector b_misalign b_wakemie"
mutants="sleep_busy div_zerosign wb_stall"
printf '%s\n' unchanged $patches $mutants | xargs -P "$jobs" -I{} bash -c 'build {}' || exit 1
compare directed 0 $patches
compare wfi_div 1 $mutants
exit $failed
