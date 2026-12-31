#!/usr/bin/env bash
# Elaborate cv_refine with yosys-slang.  Usage: build.sh <outdir> [rtl dir]      DEFS="-DLEVEL=1" selects a stage
# Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=$1
rtl=${2:-$here/../../cv32e40p/rtl}
DEFS=${DEFS:-}
mkdir -p "$out"
# the RTL of the manifest, without the three modules that models replace
files=
for f in include/cv32e40p_apu_core_pkg include/cv32e40p_fpu_pkg include/cv32e40p_pkg cv32e40p_if_stage cv32e40p_cs_registers cv32e40p_register_file_ff \
  cv32e40p_load_store_unit cv32e40p_id_stage cv32e40p_aligner cv32e40p_decoder cv32e40p_compressed_decoder cv32e40p_fifo cv32e40p_prefetch_buffer \
  cv32e40p_hwloop_regs cv32e40p_int_controller cv32e40p_ex_stage cv32e40p_alu cv32e40p_ff_one cv32e40p_popcnt cv32e40p_apu_disp cv32e40p_controller \
  cv32e40p_obi_interface cv32e40p_prefetch_controller cv32e40p_sleep_unit cv32e40p_core; do files="$files $rtl/$f.sv"; done
cat > "$out/build1.ys" <<YS
plugin -i slang
read_slang --allow-genblk-reference --top cv_refine -I $rtl/include -I $here $files $here/any.sv $here/clock_gate_box.sv $here/mult_model.sv $here/div_model.sv $here/mdu_rule.sv $DEFS $here/cv_priv.sv $here/cv_spec.sv $here/cv_refine.sv
hierarchy -check -top cv_refine
proc -noopt
json -o $out/ties.json cv_refine
# undefined and undriven bits become arbitrary, one free value for each net, before opt can choose values for them
setundef -undriven -anyseq
setundef -anyseq
flatten
opt_clean
opt_expr
opt_dff -nodffe -nosdff
opt_clean
write_rtlil -readable $out/gated.il
YS
cat > "$out/build2.ys" <<YS
read_rtlil $out/ungated.il
setundef -undriven -anyseq
prep -top cv_refine -flatten
memory_map
select -assert-none t:*dlatch*
select -assert-none t:*ff* r:CLK_POLARITY=0 %i
select -assert-none t:\$mem*
async2sync
chformal -lower
setundef -undriven -anyseq
setundef -anyseq
opt -full
# opt can leave undefined bits, which write_smt2 would read as 0; make them arbitrary too
setundef -undriven -anyseq
setundef -anyseq
opt_clean
check -assert
stat
write_rtlil $out/refine.il
dffunmap
write_smt2 -wires $out/refine.smt2
# the theorem without the helper invariants, to look for real failures from reset
delete t:*assert* n:*inv_* %i
select -assert-min 1 t:*assert* n:*thm_* %i
write_rtlil $out/theorem.il
write_smt2 -wires $out/theorem.smt2
YS
yosys -l "$out/build1.log" -q "$out/build1.ys"
if grep -qE "^ *(connect|parameter|assign|switch|case).*[1-9][0-9]*'[01m-]*x" "$out/gated.il"; then echo "build.sh: undefined bits are left before opt"; exit 1; fi
python3 "$here/ungate.py" "$out/gated.il" "$out/ungated.il"
yosys -l "$out/build2.log" -q "$out/build2.ys"
