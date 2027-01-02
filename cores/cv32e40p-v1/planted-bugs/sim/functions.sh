# shellcheck shell=bash
# functions.sh: build changed cores and compare them with the unchanged one.  Read by sim/run.sh here and in ../past-bugs.
# It expects: out, the output directory; here, the directory of the programs; patches, the directory of the patches.
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
bench=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
core=$bench/../.. proof=$bench/../../proof failed=0
export out here patches bench core proof

# build <name>: a Verilator model of the unchanged core (unchanged), with a patch of the directory patches, or with a mutant of ../../proof
build() {
  local name=$1 dir=$out/$1 file files=
  rm -rf "$dir"
  mkdir -p "$dir"
  cp -r "$core/cv32e40p/rtl" "$core/cv32e40p/bhv" "$dir/"
  case $name in
    unchanged) ;;
    div_zerosign) python3 "$proof/core/mutate.py" "$proof/units/mutants.txt" $name "$dir" ;;
    sleep_busy | wb_stall) python3 "$proof/core/mutate.py" "$proof/core/mutants.txt" $name "$dir/rtl" ;;
    *) patch -s -p1 -d "$dir" < "$patches/$name.patch" ;;
  esac || { echo "$name: the change does not apply"; return 1; }
  for file in $(sed -nE 's|^\$\{DESIGN_RTL_DIR\}/((include/)?[a-z0-9_]+\.sv)$|\1|p' "$core/cv32e40p/cv32e40p_manifest.flist"); do files="$files $dir/rtl/$file"; done
  verilator --cc --exe --build -j 1 -Wno-fatal -Wno-lint -Wno-style -O3 --top-module cv32e40p_core "-I$dir/rtl/include" --Mdir "$dir/obj" \
    $files "$dir/bhv/cv32e40p_sim_clock_gate.sv" "$bench/tb.cpp" -o sim > "$dir/build.log" 2>&1 || { echo "$name: does not build, see $dir/build.log"; return 1; }
}
export -f build

# compare <program> <1: the timer interrupt toggles from the start, or 0> <name...>
compare() {
  local program=$1 irq=$2 name seed latency same first reference=$out/$1.txt
  shift 2
  "$out/unchanged/obj/sim" "$here/$program.bin" 1 1 "$irq" > "$reference"
  if [ "$(tail -1 "$reference")" != END ] || grep -q '^700 ' "$reference"; then echo "$program: the unchanged core is wrong, see $reference"; failed=1; fi
  for name in unchanged "$@"; do
    same=0 first=
    for latency in 1 3 8 20 60; do
      for seed in 1 2 3 4 5 6 7 8; do
        "$out/$name/obj/sim" "$here/$program.bin" $seed $latency "$irq" > "$out/$name/stores.txt"
        if cmp -s "$reference" "$out/$name/stores.txt"; then same=$((same + 1))
        elif [ -z "$first" ]; then first=", first difference with seed $seed and latency $latency: $(diff "$reference" "$out/$name/stores.txt" | sed -n '2,4p' | tr '\n' ' ')... $(tail -1 "$out/$name/stores.txt")"; fi
      done
    done
    echo "$program $name: $same of 40 runs make the expected stores$first"
    [ $name != unchanged ] || [ $same = 40 ] || failed=1
  done
}
