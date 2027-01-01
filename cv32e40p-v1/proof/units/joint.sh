#!/usr/bin/env bash
# The rules of ../core/mdu_rule.sv watch the same signals of the multiplier and the divider in core and in units.  Then a wrong clock in a copy of the core has to be found.
# Usage: joint.sh <output of ../core/check.sh> <output of check.sh> <new output directory>
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
core=$(realpath "$1") units=$(realpath "$2") rtl=$(realpath "$here/../../cv32e40p/rtl") failed=0
mkdir -p "$3"; out=$(cd "$3" && pwd)
. "$here/../common/checks.sh"
flat() { yosys -q -p "read_rtlil $1; json -o $2" > "${2%.json}.out" 2>&1; }     # design.il, output.json
same() { python3 "$here/joint.py" "$1" "$out/muljoint.json" "$out/divjoint.json" "$out"; }
flat "$core/gated.il" "$out/core.json" && flat "$units/muljoint/design.il" "$out/muljoint.json" && flat "$units/divjoint/design.il" "$out/divjoint.json" &&
  ports "$out/mul_rule.json" mul_rule "$rtl/include/cv32e40p_pkg.sv" "$here/../core/mdu_rule.sv" &&
  ports "$out/div_rule.json" div_rule "$rtl/include/cv32e40p_pkg.sv" "$here/../core/mdu_rule.sv" || { echo "FAIL joint: the designs cannot be read"; exit 1; }
if same "$out/core.json" > "$out/same.txt" 2>&1; then echo "PASS core and units connect the rules alike: $(cat "$out/same.txt")"; else echo "FAIL core and units connect the rules alike: see $out/same.txt"; failed=1; fi
mkdir -p "$out/planted"; cp "$here"/../core/* "$out/planted/"
sed -i 's/mul_rule mulrule(.clk(dut.ex_stage_i.mult_i.clk)/mul_rule mulrule(.clk(clk_i)/' "$out/planted/cv_refine.sv"
# no solver reads this copy of the core
if ! cmp -s "$here/../core/cv_refine.sv" "$out/planted/cv_refine.sv" && "$out/planted/build.sh" "$out/planted/out" "$rtl" > "$out/planted/build.txt" 2>&1 && flat "$out/planted/out/gated.il" "$out/planted/core.json" &&
  ! same "$out/planted/core.json" > "$out/planted/same.txt" 2>&1 && [ "$(cat "$out/planted/same.txt")" = "core: mulrule.clk is not dut.ex_stage_i.mult_i.clk" ]; then
  echo "PASS a wrong connection is found: $(cat "$out/planted/same.txt")"; else echo "FAIL a wrong connection is found: see $out/planted"; failed=1; fi
rm -f "$out"/planted/out/*.smt2
exit $failed
