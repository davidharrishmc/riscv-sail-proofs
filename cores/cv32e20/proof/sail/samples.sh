#!/usr/bin/env bash
# samples.sh: a test of cve2_spec and cve2_priv against the unmodified simulator of sail-riscv 0.17.1, on random programs
# usage: samples.sh <output directory> [programs]
# Prints PASS or FAIL.  SPEC is the directory of cve2_spec.sv and cve2_priv.sv, for mutants.
# Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
# Origin: cv32e40p-v1/proof/sail/samples.sh, adapted to cve2
set -uo pipefail
export PYTHONDONTWRITEBYTECODE=1
here=$(cd "$(dirname "$0")" && pwd)
out=$(realpath -m "$1"); mkdir -p "$out"
spec=$(realpath "${SPEC:-$here/../core}")
fail() { echo "FAIL sail samples: $1"; exit 1; }
[ "$(sail_riscv_sim --version)" = 0.17.1 ] || fail "sail_riscv_sim is not 0.17.1"
sail_riscv_sim --config "$here/sail.json" --validate-config > "$out/config.txt" 2>&1 || fail "the simulator rejects sail.json, see $out/config.txt"
echo "PASS sail_riscv_sim 0.17.1 accepts sail.json"
if [ "${REUSE:-0}" = 0 ] || [ ! -f "$out/samples.txt" ]; then
  python3 "$here/samples.py" "$here/sail.json" "$out/samples.txt" "${2:-800}" > "$out/samples.log" 2>&1 || fail "see $out/samples.log"
fi
rm -rf "$out/obj" "$out/run.log"
verilator --binary --timing -Wno-fatal -Wno-lint --top-module samples_tb -Mdir "$out/obj" "$spec/cve2_priv.sv" "$spec/cve2_spec.sv" "$here/../units/mul_product.sv" "$here/../units/mdu_result.sv" "$here/samples_tb.sv" > "$out/verilator.log" 2>&1 || fail "see $out/verilator.log"
"$out/obj/Vsamples_tb" "+file=$out/samples.txt" > "$out/run.log" 2>&1
grep -q '^samples_tb: PASSED' "$out/run.log" || fail "see $out/run.log"
echo "PASS sail samples: $(sed -n 's/^samples_tb: PASSED, //p' "$out/run.log")"
