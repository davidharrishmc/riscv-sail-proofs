#!/usr/bin/env bash
# Prove that the core refines cv_spec and cv_priv.  Usage: check.sh <output directory> [rtl directory]
# CERTIFY=1 also solves both formulas with CaDiCaL and checks its proofs with cake_lpr (hours).  MUTANTS=1 also runs mutants.sh (hours).
# Exits 0 only if every step passes.  ../../README.md lists what is assumed, trusted and not covered.
# Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=$(realpath -m "$1"); mkdir -p "$out"
rtl=$(realpath "${2:-$here/../../cv32e40p/rtl}")
limit=${LIMIT:-20000}               # seconds for each step, of wall time on a machine that may be busy
failed=0
step() { # name, log, command
  local name=$1 log=$2 start=$SECONDS; shift 2
  if "$@" > "$log" 2>&1; then echo "PASS $name: $((SECONDS - start)) s"; else echo "FAIL $name: see $log"; failed=1; fi
}
smt() { # log lines hide behind the spinner, so the answer is taken from the split lines
  timeout "$limit" yosys-smtbmc -s bitwuzla --presat "$@" | tr '\r\b' '\n\n'
  [ "${PIPESTATUS[0]}" = 0 ]
}
passed() { smt "$@" > "$out/answer" 2>&1; local code=$?; cat "$out/answer"; [ $code = 0 ] && grep -aq 'Status: PASSED' "$out/answer"; }
# the constraints in the elaborated design are those of ../assumptions.txt, and no input is tied that ../ties.txt does not list
. "$here/../common/checks.sh"
listed() {
  local slang; slang=$(sed -n 's/^read_slang --allow-genblk-reference --top cv_refine //p' "$out/build1.ys")
  ports "$out/dut.json" cv32e40p_core --allow-genblk-reference "$slang" && ports "$out/spec.json" cv_spec "$here/cv_spec.sv" && ports "$out/priv.json" cv_priv "$here/cv_priv.sv" &&
    constraints "$out/refine.il" core "$out/ties.json" cv_refine dut="$out/dut.json" spec="$out/spec.json" priv="$out/priv.json"
}
rm -f "$out/refine.il" "$out/refine.smt2" "$out/theorem.smt2"
DEFS= step "core build" "$out/build.txt" "$here/build.sh" "$out" "$rtl"
[ -f "$out/theorem.smt2" ] || exit 1
step "core has only the listed constraints" "$out/constraints.txt" listed
# thm_mulrule and thm_divrule justify env_mul and env_div, so they must not use a result of the same cycle.  thm_exres does: the control
same_cycle() {
  yosys -q -p "read_rtlil $out/refine.il; select -set any w:*mult_i.AnyResult w:*alu_div_i.AnyResult %u; select -assert-count 2 @any; \
    select -set rules t:\$assert */*thm_mulrule* */*thm_divrule* %u %i; select -assert-count 2 @rules; \
    select -assert-none @rules %ci*:-\$dff,\$dffe,\$sdff,\$sdffe,\$adff,\$adffe @any %i; \
    select -assert-min 1 t:\$assert */*thm_exres* %i %ci*:-\$dff,\$dffe,\$sdff,\$sdffe,\$adff,\$adffe @any %i"
}
step "core rules use no result of the same cycle" "$out/same_cycle.txt" same_cycle
step "core first cycle" "$out/base.log" passed -t 1 "$out/refine.smt2"
step "core induction" "$out/induction.log" passed -i -t 1 "$out/refine.smt2"
step "core covers from reset" "$out/cover.txt" "$here/cover.sh" "$out/cover" "$limit" 40 "$rtl"
if [ "${CERTIFY:-0}" = 1 ]; then timeout "$limit" "$here/../common/certify.sh" "$out/refine.il" 1 "$out/cert/core" || failed=1; fi
if [ "${MUTANTS:-0}" = 1 ]; then "$here/mutants.sh" "$out/mutants" || failed=1; fi
exit $failed
