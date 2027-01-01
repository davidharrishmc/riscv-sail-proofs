#!/usr/bin/env bash
# check.sh: the whole cve2 proof, from source: cve2_top refines cve2_spec and cve2_priv, with a model of the multiplier and divider
# and an enable in place of the clock gate; the RTL of the multiplier, the divider and the clock gate does what these two stand for;
# and cve2_spec, cve2_priv and mdu_result agree with the official Sail model
# usage: check.sh <sail-riscv 0.17.1 checkout> <output directory> [jobs]       jobs: solver processes at the same time, 3 by default
# MUTANTS=0    leave out the planted bugs
# PARTS="core units sail"    run only some of the parts.  The check that the parts fit together needs all of them.
# Exits 0 only if every step passes.  README.md says what is claimed, and assumptions.txt what is assumed.
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
. "$here/common/clean_env.sh" MUTANTS LIMIT PARTS
export PYTHONDONTWRITEBYTECODE=1 LIMIT=${LIMIT:-14400}
[ $# -ge 2 ] || { echo "usage: check.sh <sail-riscv 0.17.1 checkout> <output directory> [jobs]"; exit 1; }
sail=$(realpath "$1"); mkdir -p "$2"; out=$(cd "$2" && pwd) jobs=${3:-3} core=$here/core parts=" ${PARTS:-core units sail} "
repo=$here/../cve2 commit=48e6c278868278fe24e8f7d7bfd7a1dff4d10e8e
rm -rf "$out"/sby_* "$out/ties" "$out/mutants" "$out/units" "$out/unit_mutants" "$out/planted" "$out/core_cert" "$out/sail" "$out/units_sail" "$out/samples" "$out"/*.log          # so that no step can use an old result
failed=0
step() { # name, log file, command
  local name=$1 log=$out/$2
  shift 2
  if "$@" > "$log" 2>&1; then echo "PASS $name: $(tail -1 "$log")"; else echo "FAIL $name: see $log"; failed=1; fi
}
. "$here/common/sby.sh"
for tool in sby slang yosys yosys-smtbmc bitwuzla yices-smt2 z3 cvc5 cadical cake_lpr sail sail_riscv_sim verilator python3 git; do command -v $tool > /dev/null || { echo "check.sh: $tool is not on PATH"; exit 1; }; done

has() { [[ "$parts" == *" $1 "* ]]; }
inputs() { # a hash of every file that the run reads, besides the RTL, which source_ok checks
  (cd "$here" && find . -type f -not -path '*/__pycache__/*' -not -name '*.md' -print0 | sort -z | xargs -0 sha256sum
   cd "$sail/model" && find . -name '*.sail*' -type f -print0 | sort -z | xargs -0 sha256sum) | sha256sum
}
inputs_ok() { [ "$(inputs)" = "$before" ] && echo "no input of the proof changed during the run"; }
source_ok() {
  [ "$(git -C "$repo" rev-parse HEAD)" = $commit ] && [ -z "$(git -C "$repo" status --porcelain)" ] && echo "cve2 is at $commit, without changes"
}
rtl_files() { # the RTL files of the build, as core.sby lists them
  sed -n 's/^names = "\(.*\)"$/\1/p' "$core/core.sby" | tr ' ' '\n' | sed 's/.*/cve2_&.sv/'
}
case_items_ok() { # no constant occurs twice in a case; yosys-slang does not report this, slang does.  No unique case has wildcards, which slang does not compare.
  local prim=$repo/vendor/lowrisc_ip/ip/prim/rtl
  ! (cd "$repo/rtl" && grep -nE "unique +case[xz]|case *\(.*\) *inside" $(rtl_files)) || return 1
  (cd "$repo/rtl" && slang --top cve2_top -DSYNTHESIS -I "$prim" -I "$repo/vendor/lowrisc_ip/dv/sv/dv_utils" -I . -Wnone -Wcase-dup -Werror=case-dup \
    "$prim/prim_ram_1p_pkg.sv" $(rtl_files) cve2_multdiv_fast.sv cve2_clock_gate.sv) &&
    echo "no constant occurs twice in a case"
}
unique_ok() { # each "unique case (1'b1)" is in unique.txt, and the design has the claims that it names
  local line claims files
  files=$(rtl_files)
  (cd "$repo/rtl" && grep -nE "unique +(case[xz]?|if) *\(1'b1\)|unique +if" $files | cut -d: -f1,2) | sort > "$out/unique_found.txt"
  sed -n 's/^\(cve2_[^ ]*\) ||| .*/\1/p' "$here/unique.txt" | sort | diff "$out/unique_found.txt" - || return 1
  claims=$(grep -oE 'thm_unique_[a-z]+' "$here/unique.txt" | sort -u)
  for line in $claims; do grep -q "yosys-smt2-assert [0-9]* $line\$" "$out/sby_core/model/design_smt2.smt2" || { echo "no claim $line"; return 1; }; done
  line=$(grep -c "yosys-smt2-assert [0-9]* .*assertpmux" "$out/sby_core/model/design_smt2.smt2")
  [ "$line" -gt 0 ] && echo "$(wc -l < "$out/unique_found.txt") statements, $(wc -w <<< "$claims") claims, $line parallel muxes with an assertion"
}
ports() { # module, file...: the ports of a module elaborated by itself
  local top=$1 prim=$repo/vendor/lowrisc_ip/ip/prim/rtl
  shift
  yosys -m slang -q -p "read_slang --no-proc --top $top -DSYNTHESIS -I $prim -I $repo/vendor/lowrisc_ip/dv/sv/dv_utils -I $repo/rtl $*; proc -norom -noopt; json -o $out/ties/$top.json $top"
}
ties_ok() {
  local prim=$repo/vendor/lowrisc_ip/ip/prim/rtl
  mkdir -p "$out/ties"
  ports cve2_top "$prim/prim_ram_1p_pkg.sv" "$repo/rtl/cve2_pkg.sv" $(ls "$repo"/rtl/cve2_*.sv | grep -vE '_(pkg|top_tracing|tracer|branch_predict|register_file_(fpga|latch)|multdiv_slow|sim_clock_gate|clock_gate)\.sv') "$core/clock_gate_box.sv" &&
  ports cve2_spec "$core/cve2_spec.sv" && ports cve2_priv "$core/cve2_priv.sv" && ports cve2_fault "$core/cve2_spec.sv" && ports md_protocol "$repo/rtl/cve2_pkg.sv" "$core/md_protocol.sv" && ports imd_regs "$core/imd_regs.sv" &&
  python3 "$here/common/ties.py" "$out/sby_core/src/ties.json" cve2_refine core "$here/ties.txt" dut="$out/ties/cve2_top.json" spec="$out/ties/cve2_spec.json" priv="$out/ties/cve2_priv.json" fault="$out/ties/cve2_fault.json" \
    md="$out/ties/md_protocol.json" imd="$out/ties/imd_regs.json"
}
unit_ties_ok() { # the same for units/md_equiv.sv and units/gate_equiv.sv; the lemmas have no RTL in them
  ports cve2_ex_block "$repo"/rtl/cve2_{pkg,alu,multdiv_fast,ex_block}.sv && ports md_count "$core/md_count.sv" && ports cve2_clock_gate "$repo/rtl/cve2_clock_gate.sv" &&
  python3 "$here/common/ties.py" "$out/units/md/ties.json" md_equiv md "$here/ties.txt" ex="$out/ties/cve2_ex_block.json" imd="$out/ties/imd_regs.json" count="$out/ties/md_count.json" prot="$out/ties/md_protocol.json" &&
  python3 "$here/common/ties.py" "$out/units/gate/sby_gate/src/ties.json" gate_equiv gate "$here/ties.txt" gate="$out/ties/cve2_clock_gate.json"
}
outputs_ok() { python3 "$here/common/outputs.py" "$out/ties/cve2_top.json" "$out/sby_core/model/design_smt2.smt2" "$here/outputs.txt"; }
feedback_ok() {
  yosys -q -p "read_rtlil $out/sby_core/src/gated.il; write_json $out/core.json" && python3 "$core/feedback.py" "$out/core.json" && rm "$out/core.json"
}
gate_list_ok() { python3 "$here/common/assumptions.py" "$out/units/gate/sby_gate/model/design_prep.il" gate "$here/assumptions.txt"; }
planted_ok() { # the check of the assumptions finds one that is planted in a copy of the RTL
  local tree=$out/planted/tree
  rm -rf "$out/planted"; mkdir -p "$tree/vendor/lowrisc_ip/dv/sv" "$tree/vendor/lowrisc_ip/ip/prim"
  cp -RL "$repo/rtl" "$tree/rtl" && cp -RL "$repo/vendor/lowrisc_ip/ip/prim/rtl" "$tree/vendor/lowrisc_ip/ip/prim/rtl" &&
    cp -RL "$repo/vendor/lowrisc_ip/dv/sv/dv_utils" "$tree/vendor/lowrisc_ip/dv/sv/dv_utils" || return 1
  sed -i 's/^endmodule/  always_comb planted: assume (~data_err_i);\nendmodule/' "$tree/rtl/cve2_load_store_unit.sv"
  (cd "$core" && RTL=$tree DEPTH=1 sby -f -d "$out/planted/sby" core.sby control) || return 1
  if (cd "$out/planted/sby/model" && python3 "$here/common/assumptions.py" design_prep.il core "$here/assumptions.txt") > "$out/planted/found.txt" 2>&1; then echo "not found"; return 1; fi
  cat "$out/planted/found.txt"
  [ "$(grep -c '^not listed' "$out/planted/found.txt")" = 1 ] && grep -q '^not listed: cve2_load_store_unit.sv ||| .*planted' "$out/planted/found.txt" && echo "the planted assumption is reported, and nothing else"
}
assumptions_ok() { (cd "$out/sby_core/model" && python3 "$here/common/assumptions.py" design_prep.il core "$here/assumptions.txt"); }

before=$(inputs)
echo "== Source"
step "source" source.log source_ok
if has core; then
echo "== The core refines the specification: first cycle from reset, induction, and covers from reset"
covers=(cover_quiet cover_int cover_err cover_slow cover_free)
sby_solve "$core/core.sby" "$out" "$jobs" core "${covers[@]}"
sby_half "core first cycle" "$out/sby_core" basecase
sby_half "core induction" "$out/sby_core" induction
for group in "${covers[@]}"; do sby_pass "covers ${group#cover_}: $(grep -c 'Reached cover' "$out/sby_$group/logfile.txt") reached" "$out/sby_$group"; done
step "core certificate" core_cert.log "$here/common/certify.sh" "$out/sby_core/model/design_prep.il" 1 "$out/core_cert/core"
echo "== Lists"
step "assumptions in the netlist" assumptions.log assumptions_ok
step "planted assumption" planted.log planted_ok
step "tied and open inputs" ties.log ties_ok
step "outputs of the core" outputs.log outputs_ok
step "unique case, constants" case_items.log case_items_ok
step "unique case, claims" unique.log unique_ok
fi
if has units; then
echo "== Units: the multiplier and divider meet the contract that the core proof uses"
"$here/units/check.sh" "$out/units" "$jobs" || failed=1
echo "== Units: the enable that replaces the clock gate"
mkdir -p "$out/units/gate"
sby_solve "$here/units/gate.sby" "$out/units/gate" "$jobs" gate gate_covers
sby_pass "clock gate" "$out/units/gate/sby_gate"
sby_pass "clock gate covers" "$out/units/gate/sby_gate_covers"
step "clock gate certificate" gate_cert.log "$here/common/certify.sh" "$out/units/gate/sby_gate/model/design_prep.il" 4 "$out/units/gate/gate"
step "clock gate, assumptions" gate_list.log gate_list_ok
fi
if has sail; then
  # Sail's exports and the certificates use one process each at a time, but more memory, so there are at most two
  echo "== Sail: compressed instructions, MUL, DIV and REM"
  "$here/units_sail/check.sh" "$out/units_sail" "$sail" $((jobs > 2 ? 2 : jobs)) || failed=1
  echo "== Sail: a test on the unmodified simulator"
  "$here/sail/samples.sh" "$out/samples" || failed=1
  echo "== Sail: the rest of the specification"
  MUTANTS=${MUTANTS:-1} "$here/sail/check.sh" "$sail/model" "$out/sail" $((jobs > 2 ? 2 : jobs)) || failed=1
fi
if [[ "$parts" == *core*units*sail* ]]; then
echo "== The parts fit together"
step "tied and open inputs of the units" unit_ties.log unit_ties_ok
step "no feedback within a cycle" feedback.log feedback_ok
step "every assumption is listed or proved" solver_files.log python3 "$here/common/solver_files.py" "$out"
fi
if [ "${MUTANTS:-1}" = 1 ]; then
  echo "== Planted bugs in the RTL"
  for part in core units; do
    has $part || continue
    dir=$out/mutants; [ $part = core ] || dir=$out/unit_mutants
    if env -u LIMIT "$here/$part/mutants.sh" "$dir" "$jobs"; then echo "PASS planted bugs, $part: $(cat "$dir/result.txt" "$dir/control.txt" | cut -d' ' -f1 | sort | uniq -c | tr -s ' \n' ' ')"
    else echo "FAIL planted bugs, $part"; failed=1; fi
  done
fi
step "source unchanged" source_after.log source_ok
step "inputs unchanged" inputs.log inputs_ok
if [ $failed = 0 ]; then echo "ALL STEPS PASSED$([ "$parts" = " core units sail " ] || echo ", but only the parts$parts")"; else echo "SOME STEPS FAILED"; fi
exit $failed
