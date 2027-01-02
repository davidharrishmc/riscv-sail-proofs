#!/usr/bin/env bash
# Elaborate serv_refine with yosys-slang.  Usage: build.sh <outdir> [serv rtl directory]      DEFS="-DCOVER" adds the covers
# Adapted from cv32e40p-v1/proof/core/build.sh
# Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=$1
rtl=${2:-$here/../../rtl/serv/rtl}
DEFS=${DEFS:-}
mkdir -p "$out"
files=
for f in serv_bufreg serv_bufreg2 serv_alu serv_csr serv_ctrl serv_decode serv_immdec serv_mem_if serv_rf_if serv_rf_ram_if serv_rf_ram serv_state \
  serv_aligner serv_compdec serv_top serv_rf_top; do files="$files $rtl/$f.v"; done
cat > "$out/build1.ys" <<YS
plugin -i slang
read_slang --allow-genblk-reference --top serv_refine -I $here $files $here/any.sv $here/mdu_model.sv $here/mdu_rule.sv $DEFS $here/serv_priv.sv $here/serv_rows.sv $here/serv_spec.sv $here/serv_refine.sv
hierarchy -check -top serv_refine
proc -noopt
json -o $out/ties.json serv_refine
# undefined and undriven bits become arbitrary, one free value for each net, before opt can choose values for them
setundef -undriven -anyseq
setundef -anyseq
flatten
opt_clean
select -assert-none t:\$memrd_v2 r:CLK_ENABLE=1 %i
write_rtlil -readable $out/elaborated.il
YS
cat > "$out/build2.ys" <<YS
read_rtlil $out/elaborated.il
prep -top serv_refine -flatten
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
# the reset and initial values of a read port without clock have no meaning; build1.ys checks that no port has a clock
if grep -vE '^ *parameter .(ARST|SRST|INIT)_VALUE ' "$out/elaborated.il" | grep -qE "^ *(connect|parameter|assign|switch|case).*[1-9][0-9]*'[01m-]*x"; then echo "build.sh: undefined bits are left before opt"; exit 1; fi
yosys -l "$out/build2.log" -q "$out/build2.ys"
