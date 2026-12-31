#!/usr/bin/env bash
# Prove that ../core/ungate.py replaces the clock gate correctly.  Usage: gate.sh <output directory> [cv32e40p directory]
# Parts from the formal proofs of CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -euo pipefail
out=$(realpath -m "$1")
here=$(cd "$(dirname "$0")" && pwd)
top=$(realpath "${2:-$here/../../cv32e40p}")
mkdir -p "$out"
cat > "$out/build.ys" <<YS
plugin -i slang
read_slang --top gate_equiv $top/bhv/cv32e40p_sim_clock_gate.sv $here/gate_equiv.sv
hierarchy -check -top gate_equiv
proc
json -o $out/ties.json gate_equiv
opt_clean
# the registers of global_flop have no clock; every other clock is a signal like any other
select -set global w:past.Q w:start.Q w:load.Q %u %u %ci1 t:\$dff %i
select -assert-count 3 @global
techmap -map $here/dff2ff.v @global
select -assert-count 3 t:\$ff
flatten
select -assert-min 1 t:\$dlatch
opt_clean
clk2fflogic
select -assert-none t:\$dff* t:\$adff* t:\$dlatch*
chformal -lower
setundef -undriven -anyseq
setundef -anyseq
opt -full
setundef -anyseq
opt_clean
write_rtlil $out/gate.il
write_smt2 -wires $out/gate.smt2
YS
yosys -q -l "$out/build.log" "$out/build.ys" > "$out/build.out" 2>&1 || { echo "FAIL gate build: see $out/build.out"; exit 1; }
. "$here/../common/checks.sh"
failed=0
ports "$out/cell.json" cv32e40p_clock_gate $top/bhv/cv32e40p_sim_clock_gate.sv
if constraints "$out/gate.il" gate "$out/ties.json" gate_equiv gate="$out/cell.json" > "$out/constraints.txt" 2>&1; then echo "PASS gate has only the listed constraints"; else echo "FAIL gate has only the listed constraints: see $out/constraints.txt"; failed=1; fi
run() { # name, options
  local name=$1; shift
  if timeout 600 yosys-smtbmc -s bitwuzla --presat "$@" "$out/gate.smt2" > "$out/$name.log" 2>&1 && grep -q 'Status: PASSED' "$out/$name.log"; then echo "PASS gate $name"; else echo "FAIL gate $name: see $out/$name.log"; failed=1; fi
}
run base -t 4
run induction -i -t 4
run covers -c -t 16
if timeout 600 "$here/../common/certify.sh" "$out/gate.il" 4 "$out/cert/gate" > "$out/cert.log" 2>&1; then cat "$out/cert.log"; else echo "FAIL gate certificate: see $out/cert.log"; failed=1; fi
exit $failed
