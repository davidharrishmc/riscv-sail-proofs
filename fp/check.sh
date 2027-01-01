#!/usr/bin/env bash
# check.sh: prove that the FMA of an FPU gives the result and the flags of spec/fma_spec.sv.  acl2/check.sh proves that these are the ones of IEEE 754 and RISC-V
# usage: check.sh cvfpu | hardfloat <new output directory> [jobs]
# FORMATS="h s d"  the formats: half, single, double.  h alone is a first try
# BUGS=1           also check that planted bugs are caught and that the audit notices a broken proof, in half precision
# LIMIT=7200       seconds for each solver run
# Exits 0 only if every step passes.
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
[ $# -ge 2 ] || { echo "usage: check.sh cvfpu | hardfloat <new output directory> [jobs]"; exit 1; }
tools="yosys yosys-smtbmc bitwuzla yices-smt2 z3 cvc5 cadical cake_lpr python3"
for tool in $tools; do command -v "$tool" > /dev/null || { echo "check.sh: $tool is not on PATH"; exit 1; }; done
fpu=$1 jobs=${3:-2} formats=${FORMATS:-h s d} failed=0
mkdir -p "$2"
out=$(cd "$2" && pwd -P)
[ -z "$(ls -A "$out")" ] || { echo "check.sh: $out is not empty, and an old result could be used by mistake"; exit 1; }
export PYTHONDONTWRITEBYTECODE=1
inputs() { (cd "$here" && find lemmas spec "$fpu" ./*.py -type f -not -path '*/.git/*' -print0 | sort -z | xargs -0 sha256sum) | sha256sum; }
"$here/identify.sh" "$fpu" || { echo "FAIL both sides are the stated versions, unchanged: see above"; failed=1; }
# shellcheck disable=SC2086
"$here/../identify.sh" tools $tools || failed=1
before=$(inputs)
zones=$(sed -n 's/^ZONES = //p' "$here/$fpu/design.py")
reuse=() passed=0
for format in $formats; do
  for ((zone = 0; zone < zones; zone++)); do
    part=$out/$format$zone
    echo "######## $fpu, format $format, zone $zone"
    # a lemma that is the same in two parts is proved once
    if python3 "$here/prove.py" "$fpu" "$format" "$zone" "$part" --jobs "$jobs" --limit "${LIMIT:-7200}" --reuse ${reuse[@]+"${reuse[@]}"}; then
      passed=$((passed + 1))
    else echo "The part $format$zone failed"; failed=1; fi
    reuse+=("$part")
  done
done
if [ "${BUGS:-0}" = 1 ]; then
  python3 "$here/test-audit.py" "$fpu" "$out/test-audit" --jobs "$jobs" || failed=1
  python3 "$here/planted-bugs.py" "$fpu" "$out/planted-bugs" --jobs "$jobs" || failed=1
fi
if [ "$(inputs)" = "$before" ]; then echo "PASS inputs did not change during the run"; else echo "FAIL inputs did not change during the run: they did"; failed=1; fi
echo "NOTE formats proved: $formats.  That the specification is IEEE 754 and RISC-V is proved by acl2/check.sh, not here"
if [ $failed = 0 ] && [ $passed -gt 0 ]; then echo "ALL STEPS PASSED"; else echo "SOME STEPS FAILED"; exit 1; fi
