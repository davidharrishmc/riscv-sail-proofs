#!/usr/bin/env bash
# Run the proof of SERV from source, and print what it assumes.  README.md says what the parts prove together, and which errors of SERV they leave out.
# Usage: check.sh <sail-riscv 0.17.1 checkout> <output directory> [jobs]
# CERTIFY=0    without the certificates of the core
# MUTANTS=1    also check that changes to the RTL, to the specification and to the statement are caught
# LIMIT=40000  seconds for each solver run or export
# Exits 0 only if every step passes.  If one of these options left something out, the line before the last one says so.
# Adapted from cv32e40p-v1/check.sh
# Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
[ $# -ge 2 ] || { echo "usage: check.sh <sail-riscv 0.17.1 checkout> <output directory> [jobs]"; exit 1; }
for tool in yosys yosys-smtbmc bitwuzla yices-smt2 z3 cvc5 sail cadical cake_lpr sail_riscv_sim python3; do
  command -v $tool > /dev/null || { echo "check.sh: $tool is not on PATH"; exit 1; }
done
sail=$(realpath "$1") out=$(realpath -m "$2") jobs=${3:-1}
mkdir -p "$out"
rm -rf "$out"/{core,mutants-needed,units,unit-sail,sail,mutants-planted,mutants-chosen}    # so that no step can use an old result
unset ONLY REUSE EXPORT CLASSES DEFS DEFINES BUILD_ONLY PART TREE SOLVER CERT UNCOMPARED    # settings that would leave something out or use something again
export LIMIT=${LIMIT:-40000} CERTIFY=${CERTIFY:-1} MUTANTS=${MUTANTS:-0} PYTHONDONTWRITEBYTECODE=1
failed=0
part() { # name, command
  local name=$1 start=$SECONDS; shift
  echo "######## $name"
  "$@" || { echo "The part $name failed"; failed=1; }
  echo "######## $name took $((SECONDS - start)) s"
}
inputs() {
  (cd "$here" && find check.sh identify.sh ../../identify.sh ../../known-errors.py bugs/known-errors.txt rtl/serv/rtl rtl/mdu/rtl proof planted-bugs ../cv32e40p-v1/proof ../cv32e40p-v1/cv32e40p/rtl -type f -not -path '*/__pycache__/*' -print0 | sort -z | xargs -0 sha256sum
   cd "$sail/model" && find . -name '*.sail*' -type f -print0 | sort -z | xargs -0 sha256sum) | sha256sum
}
"$here/identify.sh" "$sail" || { echo "FAIL all sides are the stated commits, unchanged: see above"; failed=1; }
before=$(inputs)
# the commit alone does not say what is proved if files were changed or are not committed
echo "INPUTS sha256 ${before%% *}: of the scripts, the proof, the RTL and the Sail model that this run reads"
if git -C "$here" rev-parse HEAD > /dev/null 2>&1; then
  new=$(git -C "$here" status --porcelain --untracked-files=all -- . ../../identify.sh ../../known-errors.py ../cv32e40p-v1/proof | wc -l)
  echo "INPUTS commit $(git -C "$here" rev-parse HEAD), $([ "$new" = 0 ] && echo "and all files of the proof are as in it" || echo "but $((new)) files of the proof were changed or are not committed: only the sha256 identifies them")"
fi
part core "$here/proof/core/check.sh" "$out/core"
part needed python3 "$here/proof/core/needed.py" "$out/mutants-needed" "$here/rtl/serv/rtl" "$jobs"      # tests, by simulation
part units "$here/proof/units/check.sh" "$out/units"
part joint python3 "$here/proof/units/joint.py" "$out/core" "$out/units"                # both connect the rule of the MDU to the same signals
part lists python3 "$here/proof/common/lists_test.py" "$out/core" "$out/units"          # the checks of ports.txt and from_rtl.txt can fail
part unit-sail "$here/proof/units/sail.sh" "$out/unit-sail" "$sail" "$jobs"
part sail "$here/proof/sail/check.sh" "$sail/model" "$out/sail" "$jobs"
part solver-files python3 "$here/proof/common/solver_files.py" "$out"      # no design that a solver read has other constraints
[ "$MUTANTS" != 1 ] || part planted python3 "$here/planted-bugs/run.py" "$out/mutants-planted" "$jobs"  # tests, by simulation
[ "$MUTANTS" != 1 ] || part chosen python3 "$here/planted-bugs/chosen.py" "$out/mutants-chosen" "$jobs"  # errors at places that a program chose
if [ "$(inputs)" = "$before" ]; then echo "PASS inputs did not change during the run"; else echo "FAIL inputs did not change during the run: they did"; failed=1; fi
echo "== Assumptions in the proof files"
(cd "$here/proof" && grep -nE 'assume *\(' core/*.sv core/*.svh units/*.sv sail/*.sv | sed 's/^/ASSUME /')
"$here/../../known-errors.py" "$here/bugs" 2>&1 || failed=1      # passed or not, the result names the errors that the statement leaves out
left=
[ "$CERTIFY" = 1 ] || left="$left  No certificates for the core (CERTIFY=$CERTIFY)."
[ "$MUTANTS" = 1 ] || left="$left  No planted errors (MUTANTS is not 1)."
[ -z "$left" ] || echo "NOT A COMPLETE RUN:$left"
if [ $failed = 0 ]; then echo "ALL STEPS PASSED"; else echo "SOME STEPS FAILED"; fi
exit $failed
