#!/usr/bin/env bash
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
# wb_check.sh <rtl/verilog of uart16550> <output directory>: proves wb_check.sv for every run, and shows that three planted errors in uart_wb.v fail it
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); core=$1; mkdir -p "$2"; out=$(cd "$2" && pwd); bad=0
build() { yosys -q -p "plugin -i slang; read_slang --top wb_check -I $core $1 $here/wb_check.sv; prep -top wb_check -flatten; async2sync; chformal -lower; setundef -undriven -anyseq; opt -full; check -assert; dffunmap; write_smt2 -wires $2.smt2" > "$2.build.log" 2>&1; }
run() { yosys-smtbmc -s bitwuzla --presat "$@" 2>&1; }
build "$core/uart_wb.v" "$out/wb" || { echo "FAIL build"; exit 1; }
run -t 12 "$out/wb.smt2" > "$out/base.log"            && echo "PASS first cycles" || { echo "FAIL first cycles"; bad=1; }
run -i -t 10 "$out/wb.smt2" > "$out/induction.log"     && echo "PASS induction"    || { echo "FAIL induction"; bad=1; }
run -c -t 14 "$out/wb.smt2" > "$out/cover.log"         && echo "PASS covers"       || { echo "FAIL covers"; bad=1; }
planted() { # name, sed script
  sed -E "$2" "$core/uart_wb.v" > "$out/$1.v"; cmp -s "$core/uart_wb.v" "$out/$1.v" && { echo "FAIL $1: no change"; bad=1; return; }
  build "$out/$1.v" "$out/$1" || { echo "FAIL $1: does not build"; bad=1; return; }
  if run -t 14 "$out/$1.smt2" > "$out/$1.log"; then echo "FAIL $1 is not seen"; bad=1; else echo "PASS planted $1: $(grep -o 'Assert failed.*' "$out/$1.log" | head -1)"; fi
}
planted twice   's/^assign we_o =.*/assign we_o = wb_we_is \& wb_stb_is \& wb_cyc_is \& (wre | wbstate == 1);/'
planted address 's/^assign wb_adr_int = wb_adr_is;/assign wb_adr_int = {wb_adr_is[2:1], wb_adr_is[0] \& ~wb_we_is};/'
planted answer  's/wb_dat_o <= wb_dat8_o;/wb_dat_o <= wb_we_is ? wb_dat8_o : wb_dat_o;/'
exit $bad
