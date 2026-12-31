#!/usr/bin/env bash
# Prove the RTL of the multiplier and the divider.  Usage: check.sh <output directory> [rtl directory]
# Exits 0 only if every step passes.
# Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -euo pipefail
out=$(realpath -m "$1")
here=$(cd "$(dirname "$0")" && pwd)
rtl=$(realpath "${2:-$here/../../cv32e40p/rtl}")
. "$here/lib.sh"
mkdir -p "$out"
# the models of ../core under other names, next to the RTL that they stand for
sed 's/^module cv32e40p_mult /module mult_model /' "$here/../core/mult_model.sv" > "$out/mult_model.sv"
sed 's/^module cv32e40p_alu_div /module alu_div_model /' "$here/../core/div_model.sv" > "$out/div_model.sv"
sed -e 's/^module cv32e40p_alu /module alu_with_model /' -e 's/^  cv32e40p_alu_div /  alu_div_model /' "$rtl/cv32e40p_alu.sv" > "$out/alu_with_model.sv"
grep -q '^module mult_model ' "$out/mult_model.sv" && grep -q '^module alu_div_model ' "$out/div_model.sv" &&
  grep -q '^module alu_with_model ' "$out/alu_with_model.sv" && [ "$(grep -c 'alu_div_model' "$out/alu_with_model.sv")" = 1 ] || { echo "FAIL units: renaming"; exit 1; }
any=$here/../core/any.sv

if [ "${ONLY:-mul}" = mul ]; then
echo "== Lemmas"
build ring mul_ring "" "$here/mul_ring.sv"
ladder ring ring_expand:yices,z3
build width mul_width "" "$here/mul_lemmas.sv" "$here/mul_ring.sv" "$here/mul_product.sv"
ladder width width_:bitwuzla,cert
build shift mul_shift "" "$here/mul_lemmas.sv" "$here/mul_ring.sv" "$here/mul_product.sv"
ladder shift shift_out:bitwuzla,yices
build low low_half "" "$here/mdu_lemmas.sv"
ladder low low_same:bitwuzla,yices,z3
build split mul_split "" "$here/mul_lemmas.sv" "$here/mul_ring.sv" "$here/mul_product.sv"
ladder split ring_expand:lemma width_:lemma shift_out:lemma split1_:bitwuzla,cert split2_:uf_bitwuzla,uf_yices split3_:bitwuzla,cert split4_:uf_bitwuzla,uf_yices
echo "== Multiplier"
INLINED="dut=cv32e40p_mult model=mult_model" build mul mul_equiv "" "$rtl/cv32e40p_mult.sv" "$out/mult_model.sv" "$any" "$here/mul_lemmas.sv" "$here/mul_ring.sv" "$here/mul_product.sv" "$here/mdu_lemmas.sv" "$here/mul_equiv.sv"
ladder mul low_same:lemma ring_expand:lemma width_:lemma shift_out:lemma split1_:lemma split2_:lemma split3_:lemma split4_:lemma \
  step1_:bitwuzla,cert step2_:bitwuzla,cert step3_:uf_bitwuzla,uf_yices prod_lh:bitwuzla,z3 step4_:uf_bitwuzla,uf_yices step5_:uf_bitwuzla,uf_yices \
  step6_:uf_bitwuzla,uf_yices step7_:uf_bitwuzla,uf_yices step8_:uf_bitwuzla,uf_yices
covers mul 8
echo "== Multiplier under the rule that the core proves"
INLINED="equiv=mul_equiv" build muljoint mul_joint "" "$rtl/cv32e40p_mult.sv" "$out/mult_model.sv" "$any" "$here/../core/mdu_rule.sv" "$here/mul_lemmas.sv" "$here/mul_ring.sv" "$here/mul_product.sv" "$here/mdu_lemmas.sv" "$here/mdu_result.sv" "$here/mul_equiv.sv" "$here/mul_joint.sv"
ladder muljoint low_same:lemma ring_expand:lemma width_:lemma shift_out:lemma split1_:lemma split2_:lemma split3_:lemma split4_:lemma \
  step1_:lemma step2_:lemma step3_:lemma prod_lh:lemma step4_:lemma step5_:lemma step6_:lemma step7_:lemma step8_:lemma joint1_:bitwuzla,cert joint2_:uf_bitwuzla,uf_yices
covers muljoint 8
fi
if [ "${ONLY:-div}" = div ]; then
echo "== Divider"
build unique div_unique "" "$here/div_unique.sv"
ladder unique unique_result:cvc5int,z3int
build long div_long "-D LONG_STEPS=1" "$here/mul_ring.sv" "$here/div_unique.sv" "$here/div_long.sv"
ladder long ring_expand:lemma unique_result:lemma long0_:lemma long1_:bitwuzla,cvc5,yices long2_left:bitwuzla,yices long2_low:bitwuzla,yices long2_rest:bitwuzla,yices long2_sum:bitwuzla,yices \
  long3_:cvc5,z3 long4_:cvc5,z3 long5_:cvc5,z3 \
  long6_:uf_bitwuzla,uf_yices long7_:uf_bitwuzla,uf_yices long8_:uf_bitwuzla,uf_yices long9_:bitwuzla,yices
covers long 40
INLINED="dut=cv32e40p_alu model=alu_with_model" build div div_equiv "" "$rtl/cv32e40p_popcnt.sv" "$rtl/cv32e40p_ff_one.sv" "$rtl/cv32e40p_alu_div.sv" "$rtl/cv32e40p_alu.sv" "$out/div_model.sv" "$out/alu_with_model.sv" \
  "$any" "$here/mul_ring.sv" "$here/mul_product.sv" "$here/div_unique.sv" "$here/mdu_result.sv" "$here/div_long.sv" "$here/div_equiv.sv"
ladder div long0_:bitwuzla,cert step1_:bitwuzla,cert step2_:bitwuzla,cert step3_:bitwuzla,cert step4_:bitwuzla,cert long9_:lemma step5_:uf_bitwuzla,uf_yices
covers div 45
echo "== Divider under the rule that the core proves"
INLINED="equiv=div_equiv" build divjoint div_joint "" "$rtl/cv32e40p_popcnt.sv" "$rtl/cv32e40p_ff_one.sv" "$rtl/cv32e40p_alu_div.sv" "$rtl/cv32e40p_alu.sv" "$out/div_model.sv" "$out/alu_with_model.sv" \
  "$any" "$here/../core/mdu_rule.sv" "$here/mul_ring.sv" "$here/mul_product.sv" "$here/div_unique.sv" "$here/mdu_result.sv" "$here/div_long.sv" "$here/div_equiv.sv" "$here/div_joint.sv"
ladder divjoint long0_:bitwuzla,cert step1_:lemma step2_:lemma step3_:lemma step4_:lemma long9_:lemma step5_:lemma joint1_:bitwuzla,cert joint2_:uf_bitwuzla,uf_yices
covers divjoint 45
fi
exit $failed
