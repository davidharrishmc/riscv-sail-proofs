#!/usr/bin/env bash
# Prove the RTL of the multiplier and divider of SERV.  Usage: check.sh <output directory>      MUTANTS=1: planted errors too
# Exits 0 only if every step passes.
# Adapted from cv32e40p-v1/proof/units/check.sh
# Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -euo pipefail
out=$(realpath -m "$1")
here=$(cd "$(dirname "$0")" && pwd)
lib=$(realpath "$here/../../../cv32e40p-v1/proof/units")   # lemmas that do not depend on a core
rtl=$(realpath "${2:-$here/../../rtl/mdu/rtl}")
. "$here/lib.sh"
mkdir -p "$out"
core=$here/../core
echo "== Lemmas"
build ring mul_ring "" "$lib/mul_ring.sv"
ladder ring ring_expand:yices,z3
build low low_half "" "$lib/mdu_lemmas.sv"
ladder low low_same:bitwuzla,yices,z3
build unique div_unique "" "$lib/div_unique.sv"
ladder unique unique_result:cvc5int,z3int
build long div_long "-D LONG_STEPS=1" "$lib/mul_ring.sv" "$lib/div_unique.sv" "$lib/div_long.sv"
ladder long ring_expand:lemma unique_result:lemma long0_:lemma long1_:bitwuzla,cvc5,yices long2_left:bitwuzla,yices long2_low:bitwuzla,yices long2_rest:bitwuzla,yices long2_sum:bitwuzla,yices \
  long3_:cvc5,z3 long4_:cvc5,z3 long5_:cvc5,z3 \
  long6_:uf_bitwuzla,uf_yices long7_:uf_bitwuzla,uf_yices long8_:uf_bitwuzla,uf_yices long9_:bitwuzla,yices
covers long 40
echo "== mdu_top"
INLINED="dut=mdu_top model=mdu_model" build mdu mdu_equiv "" "$rtl/mdu_top.v" "$core/any.sv" "$core/mdu_model.sv" "$core/mdu_rule.sv" "$lib/mul_ring.sv" "$lib/mul_product.sv" "$lib/div_unique.sv" \
  "$lib/mdu_result.sv" "$lib/mdu_lemmas.sv" "$lib/div_long.sv" "$here/mdu_equiv.sv"
ladder mdu low_same:lemma step1_:bitwuzla,cert long0_:bitwuzla,cert step2_:bitwuzla,cert long9_:lemma step3_:bitwuzla,cert step4_:uf_bitwuzla,uf_yices step6_:uf_bitwuzla,uf_yices
covers mdu 40
ports "$out/mdu/rule.json" mdu_rule "$core/mdu_rule.sv"     # for joint.py
code=0
"$here/../common/ports.py" "$out/mdu/dut.json" "$out/mdu/ties.json" mdu_equiv dut mdu "$here/../ports.txt" > "$out/mdu/ports.txt" 2>&1 || code=1
report $code "mdu ports are all listed, with the claims that read them" "$out/mdu/ports.txt"
[ "${MUTANTS:-0}" != 1 ] || "$here/mutants.sh" "$out/mutants" || failed=1
exit $failed
