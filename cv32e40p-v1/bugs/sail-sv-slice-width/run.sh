#!/usr/bin/env bash
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
# Usage: run.sh        needs sail 0.20.3 and Verilator
set -euo pipefail
cd "$(dirname "$0")"
rm -rf out; mkdir out
echo "== interpreter"; printf 'main()\n:run\n:quit\n' > out/script; sail --is out/script slice.sail | grep top
echo "== SystemVerilog"
sail --sv --sv-comb --sv-toplevel top --sv-output-dir out -o slice slice.sail
${VERILATOR:-verilator} --binary --timing -Wno-fatal -Wno-lint -Mdir out/obj --top-module tb -I"$(sail --dir)/lib/sv" out/slice.sv tb.sv > out/verilator.log 2>&1 || { tail -5 out/verilator.log; exit 1; }
out/obj/Vtb | grep top
grep -n "\[8:0\], (" out/slice.sv | cut -c1-120
