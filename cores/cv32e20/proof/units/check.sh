#!/usr/bin/env bash
# check.sh: the RTL of the multiplier and divider meets the contract in ../core/multdiv_model.sv
# usage: check.sh <output directory> [jobs]     REPO: another copy of the cve2 repository.  For mutants.sh: BUILD=1 only builds the design md, MD=1 leaves out the lemmas
# Exits 0 only if every step passes.  README.md in the directory above says what is claimed.
# Origin of the ladders: cv32e40p-v1/proof/units/check.sh
# Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$1"; out=$(cd "$1" && pwd) jobs=${2:-3}
repo=$(realpath "${REPO:-$here/../../cve2}")
. "$here/lib.sh"
rm -f "$out/jobs.txt"
core=$here/../core
md=("$repo"/rtl/cve2_{pkg,alu,multdiv_fast,ex_block}.sv "$core"/{clock_gate_box,md_count,md_protocol,imd_regs,ex_params}.sv
  "$here"/{mul_ring,mul_product,mul_lemmas,div_unique,div_long,mdu_result,md_equiv}.sv)
if [ "${BUILD:-0}" = 1 ]; then build md md_equiv "${md[@]}"; exit $failed; fi

echo "== Build"
if [ "${MD:-0}" != 1 ]; then
build ring mul_ring "$here/mul_ring.sv" &&
  ladder ring ring_expand:yices,z3
build width mul_width "$here/mul_lemmas.sv" "$here/mul_ring.sv" "$here/mul_product.sv" &&
  ladder width width_:bitwuzla,cert
build shift mul_shift "$here/mul_lemmas.sv" "$here/mul_ring.sv" "$here/mul_product.sv" &&
  ladder shift shift_out:bitwuzla,yices
build split mul_split "$here/mul_lemmas.sv" "$here/mul_ring.sv" "$here/mul_product.sv" &&
  ladder split ring_expand:lemma width_:lemma shift_out:lemma split1_:bitwuzla,cert split2_:uf_bitwuzla,uf_yices split3_:bitwuzla,yices split4_:uf_bitwuzla,uf_yices
build unique div_unique "$here/div_unique.sv" &&
  ladder unique unique_result:cvc5int,z3int
DEFS="-D LONG_STEPS=1" build long div_long "$here/mul_ring.sv" "$here/div_unique.sv" "$here/div_long.sv" &&
  ladder long ring_expand:lemma unique_result:lemma long0_:lemma long1_:bitwuzla,yices long2_left:bitwuzla,yices long2_low:bitwuzla,yices long2_rest:bitwuzla,yices \
    long2_sum:bitwuzla,yices long3_:cvc5,z3 long4_:cvc5,z3 long5_:cvc5,z3 long6_:uf_bitwuzla,uf_yices long7_:uf_bitwuzla,uf_yices long8_:uf_bitwuzla,uf_yices long9_:bitwuzla,yices
fi
build md md_equiv "${md[@]}" &&
  ladder md thm_md:lemma assertpmux:bitwuzla,cert step1_:bitwuzla,yices long0_:bitwuzla,cert div1_:bitwuzla,cert div2_:bitwuzla,cert \
    ring_expand:lemma width_:lemma shift_out:lemma split1_:lemma split2_:lemma split3_:lemma split4_:lemma \
    prod1_:bitwuzla,z3 prod2_:uf_bitwuzla,uf_yices,z3 prod3_:uf_bitwuzla,uf_yices,z3 prod4_:uf_bitwuzla,uf_yices,z3 \
    mul1_:uf_bitwuzla,uf_yices mul2_:uf_bitwuzla,uf_yices mul3_:uf_bitwuzla,uf_yices mul4_:uf_bitwuzla,uf_yices mul5_:uf_bitwuzla,uf_yices \
    long9_:lemma step9_:uf_bitwuzla,uf_yices &&
  covers md 45 thm_md
echo "== Solve"
solve
exit $failed
