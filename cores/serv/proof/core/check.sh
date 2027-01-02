#!/usr/bin/env bash
# Prove that the core refines serv_spec and serv_priv.  Usage: check.sh <output directory> [serv rtl directory]
# CERTIFY=1 also solves both formulas with CaDiCaL and checks its proofs with cake_lpr.
# Exits 0 only if every step passes.  ../../README.md lists what is assumed, trusted and not covered.
# Adapted from cv32e40p-v1/proof/core/check.sh
# Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=$(realpath -m "$1"); mkdir -p "$out"
rtl=$(realpath "${2:-$here/../../rtl/serv/rtl}")
limit=${LIMIT:-7200}                # seconds for each step, of wall time on a machine that may be busy
failed=0
step() { # name, log, command
  local name=$1 log=$2 start=$SECONDS; shift 2
  if "$@" > "$log" 2>&1; then echo "PASS $name: $((SECONDS - start)) s"; else echo "FAIL $name: see $log"; failed=1; fi
}
passed() { # the spinner of yosys-smtbmc can stand in front of a message, so split the lines
  timeout "$limit" yosys-smtbmc -s bitwuzla --presat "$@" > "$out/answer.raw" 2>&1; local code=$?
  tr '\r\b' '\n\n' < "$out/answer.raw" | tee "$out/answer"
  [ $code = 0 ] && grep -aq 'Status: PASSED' "$out/answer"
}
. "$here/../common/checks.sh"
# the constraints in the elaborated design are those of ../assumptions.txt, and no input is tied that ../ties.txt does not list
listed() {
  local slang; slang=$(sed -n 's/^read_slang --allow-genblk-reference --top serv_refine //p' "$out/build1.ys")
  ports "$out/dut.json" serv_rf_top --allow-genblk-reference "$slang" && constraints "$out/refine.il" core "$out/ties.json" serv_refine dut="$out/dut.json"
}
rm -f "$out/refine.il" "$out/refine.smt2" "$out/theorem.smt2"
DEFS= step "core build" "$out/build.txt" "$here/build.sh" "$out" "$rtl"
[ -f "$out/theorem.smt2" ] || exit 1
step "core has only the listed constraints" "$out/constraints.txt" listed
# thm_mduhold, thm_mdurule and thm_mduready justify env_mdu, so they must not use a result of the same cycle.  env_mdu itself does: the control
same_cycle() {
  yosys -q -p "read_rtlil $out/refine.il; select -set any w:dut.cpu.i_ext_rd; select -assert-count 1 @any; \
    select -set rules t:\$assert */thm_mduhold */thm_mdurule */thm_mduready %u %u %i; select -assert-count 3 @rules; \
    select -assert-none @rules %ci*:-\$dff,\$dffe,\$sdff,\$sdffe,\$adff,\$adffe @any %i; \
    select -assert-count 1 t:\$assume */env_mdu %i %ci*:-\$dff,\$dffe,\$sdff,\$sdffe,\$adff,\$adffe @any %i"
}
step "core ports are all listed, with the claims that read them" "$out/ports.txt" "$here/../common/ports.py" "$out/dut.json" "$out/refine.il" serv_refine dut core "$here/../ports.txt"
step "core values taken from the RTL are all listed" "$out/from_rtl.txt" "$here/../common/from_rtl.py" "$here/serv_refine.sv" "$here/../from_rtl.txt"
step "core rules use no result of the same cycle" "$out/same_cycle.txt" same_cycle
step "core first cycle" "$out/base.log" passed -t 1 "$out/refine.smt2"
step "core induction" "$out/induction.log" passed -i -t 1 "$out/refine.smt2"
step "core covers from reset" "$out/cover.txt" "$here/cover.sh" "$out/cover" "$limit" 112 "$rtl"
if [ "${CERTIFY:-0}" = 1 ]; then timeout "$limit" "$here/../common/certify.sh" "$out/refine.il" 1 "$out/cert/core" || failed=1; fi
exit $failed
