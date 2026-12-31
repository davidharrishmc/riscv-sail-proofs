#!/usr/bin/env bash
# Run the proof of CV32E40P v1.0.0 from source, and print what it assumes.  README.md says what the parts prove together.
# Usage: check.sh <sail-riscv 0.17.1 checkout> <output directory> [jobs]
# CERTIFY=0    without the certificates of the core, which take minutes to hours
# MUTANTS=1    also check that changes to the RTL and to the specification are caught, which takes hours
# LIMIT=40000  seconds for each solver run or export
# Exits 0 only if every step passes.
# Parts from the formal proofs of CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
[ $# -ge 2 ] || { echo "usage: check.sh <sail-riscv 0.17.1 checkout> <output directory> [jobs]"; exit 1; }
for tool in yosys yosys-smtbmc bitwuzla yices-smt2 z3 cvc5 sail cadical cake_lpr sail_riscv_sim verilator python3; do
  command -v $tool > /dev/null || { echo "check.sh: $tool is not on PATH"; exit 1; }
done
sail=$(realpath "$1") out=$(realpath -m "$2") jobs=${3:-2}
mkdir -p "$out"
rm -rf "$out"/{core,units,gate,unit-mutants,unit-sail,samples,sail}    # so that no step can use an old result
unset ONLY REUSE EXPORT CLASSES DEFS DEFINES BUILD_ONLY PART TREE SOLVER                           # settings that would leave something out or use something again
export LIMIT=${LIMIT:-40000} CERTIFY=${CERTIFY:-1} MUTANTS=${MUTANTS:-0} PYTHONDONTWRITEBYTECODE=1
failed=0
part() { # name, command
  local name=$1 start=$SECONDS; shift
  echo "######## $name"
  "$@" || { echo "The part $name failed"; failed=1; }
  echo "######## $name took $((SECONDS - start)) s"
}
inputs() {
  (cd "$here" && find cv32e40p/rtl cv32e40p/bhv proof -type f -not -path '*/__pycache__/*' -print0 | sort -z | xargs -0 sha256sum
   cd "$sail/model" && find . -name '*.sail*' -type f -print0 | sort -z | xargs -0 sha256sum) | sha256sum
}
release() { # the RTL is the release, without changes
  [ "$(git -C "$here/cv32e40p" rev-parse HEAD)" = 120ac3ee79ef56a57fe07dd8701cd4ee94458fd5 ] && [ -z "$(git -C "$here/cv32e40p" status --porcelain)" ]
}
if release; then echo "PASS the RTL is the unchanged release"; else echo "FAIL the RTL is the unchanged release: it is not"; failed=1; fi
before=$(inputs)
part core "$here/proof/core/check.sh" "$out/core"
part units "$here/proof/units/check.sh" "$out/units"
part gate "$here/proof/units/gate.sh" "$out/gate"
[ "$MUTANTS" != 1 ] || part unit-mutants "$here/proof/units/mutants.sh" "$out/unit-mutants" "$jobs"
part unit-sail "$here/proof/units/sail.sh" "$out/unit-sail" "$sail" "$jobs"
part samples "$here/proof/sail/samples.sh" "$out/samples"        # a test against the stock simulator, which also has to accept sail.json
part sail "$here/proof/sail/check.sh" "$sail/model" "$out/sail" "$jobs"
part solver-files python3 "$here/proof/common/solver_files.py" "$out"      # no design that a solver read has other constraints
if [ "$(inputs)" = "$before" ]; then echo "PASS inputs did not change during the run"; else echo "FAIL inputs did not change during the run: they did"; failed=1; fi
echo "== Assumptions in the proof files"
(cd "$here/proof" && grep -nE 'assume *\(' core/*.sv core/*.svh units/*.sv sail/*.sv | sed 's/^/ASSUME /')
if [ $failed = 0 ]; then echo "ALL STEPS PASSED"; else echo "SOME STEPS FAILED"; fi
exit $failed
