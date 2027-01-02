#!/usr/bin/env bash
# check.sh: check every part of the rv32e proof from source, and print what it assumes
# usage: check.sh --steps | check.sh <sail-riscv checkout> <output directory> <jobs>
# MUTANTS=1    also run mutants.sh, which shows that changes to the RTL are caught
# Follows the contract in ../cvw-common/README.md.
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
. "$here/../cvw-common/clean_env.sh" MUTANTS
case ${MUTANTS:-0} in 0 | 1) ;; *) echo "check.sh: MUTANTS is 0 or 1"; exit 1 ;; esac
certify=$here/../cvw-common/certify.sh
read -ra classes <<< "$(python3 "$here/sail/extract.py" --classes)"

stall="with EXTERNAL_STALL_SUPPORTED = 1"    # in the core_extstall steps.  The others that have the core use config.vh, where it is 0
unused="not in this configuration, register file with flip-flops"      # config.vh selects latches

if [ "${1:-}" = --steps ]; then
  printf '%s\n' "core induction" "core first cycle" "core covers"
  printf "core_extstall %s $stall\n" induction "first cycle" covers
  printf '%s\n' "core netlist" "core_extstall netlist $stall" "netlist checks"{,\ of\ the\ comparison\ with\ Sail}
  printf "free registers of Sail, %s\n" classes decoder
  printf "joint regfile %s\n" base induction
  printf "joint regfile %s $stall\n" base induction
  printf "$unused %s\n" base induction
  printf 'sail %s\n' configuration programs "${classes[@]}" "${classes[@]/#/samples }"
  printf '%s\n' {,certificate\ }"sail "{enabled,decode}\ complete "sail "{enabled,decode}{,\ covers} "certificate sail "{enabled,decode} assumptions
  for design in refine core_extstall joint_regfile joint_extstall_regfile unused_regfile "${classes[@]/#/sail_}"; do
    printf "certificate $design.%s\n" base step
  done
  exit
fi

[ $# = 3 ] || { echo "usage: check.sh --steps | check.sh <sail-riscv checkout> <output directory> <jobs>"; exit 1; }
for tool in sby yosys yosys-smtbmc bitwuzla yices-smt2 sail sail_riscv_sim z3 cadical cake_lpr python3; do
  command -v $tool > /dev/null || { echo "check.sh: $tool is not on PATH"; exit 1; }
done
model=$(realpath "$1")
out=$(realpath -m "$2")
jobs=$3
cd "$here"
mkdir -p "$out"
export LIMIT=7200                  # seconds for each task
rm -rf "$out"/{cert,sail,decode,mutants} "$out"/sby* "$out"/net_* "$out"/*.{il,smt2}   # so that no step can use an old result
failed=0
step() { # name, log file, command
  local name=$1 log=$2
  shift 2
  if "$@" > "$log" 2>&1; then echo "PASS $name"; else echo "FAIL $name: see $log"; failed=1; fi
}

. ../cvw-common/sby.sh
solve() { sby_solve "$here/rv32e.sby" "$out" "$jobs" "$@"; }

# rv32e.sby has the steps that need a solver.  The export of the whole decoder takes longest, so it runs beside the others.
echo "== The RTL refines rv32e_spec"
if [ "$jobs" -gt 1 ]; then sail/decode.sh "$out/decode" "$model" > "$out/decode.log" 2>&1 & jobs=$((jobs - 1)); else sail/decode.sh "$out/decode" "$model" > "$out/decode.log" 2>&1 || failed=1; fi
netlist "core netlist" ./joints.sh ../cvw-common/src "$out/net_core"
netlist "core_extstall netlist $stall" ./joints.sh ../cvw-common/src "$out/net_extstall" -DEXTSTALL
solve core{,_cover} core_extstall{,_cover} joint_{core,extstall}_regfile unused_regfile
JOBS=$jobs netlist_check "netlist checks" "$out/netlists.log" "$out"/sby_{core,joint}* -- --also ../cvw-common/joints/starts.txt
sby_half "core induction" "$out/sby_core" induction
sby_half "core first cycle" "$out/sby_core" basecase
sby_pass "core covers" "$out/sby_core_cover"
sby_half "core_extstall induction $stall" "$out/sby_core_extstall" induction
sby_half "core_extstall first cycle $stall" "$out/sby_core_extstall" basecase
sby_pass "core_extstall covers $stall" "$out/sby_core_extstall_cover"
for half in basecase induction; do
  sby_half "joint regfile ${half%case}" "$out/sby_joint_core_regfile" "$half"
  sby_half "joint regfile ${half%case} $stall" "$out/sby_joint_extstall_regfile" "$half"
  sby_half "$unused ${half%case}" "$out/sby_unused_regfile" "$half"
done

echo "== rv32e_spec agrees with the official Sail model"
sail/sail.sh "$out/sail" "$model" "$jobs" || failed=1
tasks=("${classes[@]/#/sail_}" "${classes[@]/#/samples_}")
solve "${tasks[@]}" "${tasks[@]/%/_cover}"
[ -z "$(jobs -p)" ] || wait %1 || { echo "The export of the decoder failed: see $out/decode.log"; failed=1; }
solve {enabled,decode}{,_cover}
# it has no register, so no start value is allowed
JOBS=$jobs netlist_check "netlist checks of the comparison with Sail" "$out/netlists_sail.log" "$out"/sby_{sail,samples,enabled,decode}*
pairs=()
for class in "${classes[@]}"; do pairs+=("$out/sby_sail_$class/model/registers.json" "$out/sail/$class/wallyspec.sv"); done
free_registers "free registers of Sail, classes" "$out/registers.log" "" "${pairs[@]}"
free_registers "free registers of Sail, decoder" "$out/registers_decode.log" "" "$out"/{sby_enabled/model/registers.json,decode/enabled/wallyspec.sv,sby_decode/model/registers.json,decode/decode/wallyspec.sv}
for class in "${classes[@]}"; do
  sby_pass "sail $class" "$out/sby_sail_$class"{,_cover}
  sby_pass "sail samples $class" "$out/sby_samples_$class"{,_cover}
done
for part in enabled decode; do
  sby_pass "sail $part" "$out/sby_$part"
  sby_pass "sail $part covers" "$out/sby_${part}_cover"
done
# sail_equiv.sv compares every result: sail/wrap.py puts those without a port into Same
../cvw-rv32imc/sail/complete.sh "sail enabled complete" "$out/sby_enabled/src/modules.il" "$out/decode/enabled/complete" enabled_equiv enabled || failed=1
../cvw-rv32imc/sail/complete.sh "sail decode complete" "$out/sby_decode/src/modules.il" "$out/decode/decode/complete" rv32e_decode_equiv decode || failed=1

echo "== Second solver, with proofs checked by cake_lpr, of the models that sby solved"
{ printf '%s\n' "core refine 1" "core_extstall core_extstall 1" "joint_core_regfile joint_regfile 3" "joint_extstall_regfile joint_extstall_regfile 3" "unused_regfile unused_regfile 2"; for class in "${classes[@]}"; do echo "sail_$class sail_$class 1"; done; } |
  xargs -P "$jobs" -L1 sh -c '"$0" "$1/sby_$2/model/design_prep.il" "$4" "$1/cert/$3"' "$certify" "$out" || failed=1

(
  here=../cvw-rv32imc/sail out=$out/decode root=
  . ../cvw-rv32imc/sail/lib.sh
  for part in enabled decode; do certificate $part "${out%/decode}/sby_$part/model/design_prep.il"; done
  exit $failed
) || failed=1

echo "== Assumptions in the elaborated designs"
step "assumptions" "$out/assumptions.log" ../cvw-common/assumptions.py assumptions.txt "$out"
grep -E '^(ASSUME|unexpected|.*Error)' "$out/assumptions.log" || true

if [ "${MUTANTS:-0}" = 1 ]; then echo "== Mutants"; ./mutants.sh "$out/mutants" || failed=1; fi
echo "== Everything else that is trusted is listed in README.md"
if [ $failed = 0 ]; then echo "ALL STEPS PASSED"; else echo "SOME STEPS FAILED"; fi
exit $failed
