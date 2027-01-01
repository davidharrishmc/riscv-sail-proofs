#!/usr/bin/env bash
# Run the proof of CV32E20 from source.  README.md says what the parts prove together.
# Usage: check.sh <sail-riscv 0.17.1 checkout> <output directory> [jobs]
# MUTANTS=1    also check that changes to the RTL and to the specification are caught, which takes hours
# LIMIT=40000  seconds for each solver run or export
# Exits 0 only if every step passes.
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
[ $# -ge 2 ] || { echo "usage: check.sh <sail-riscv 0.17.1 checkout> <output directory> [jobs]"; exit 1; }
"$here/identify.sh" "$1" || { echo "FAIL both sides are the stated commits, unchanged: see above"; exit 1; }
# PARTS is for work by hand: this script always runs all of them
env -u PARTS MUTANTS="${MUTANTS:-0}" LIMIT="${LIMIT:-40000}" "$here/proof/check.sh" "$1" "$2" "${3:-2}" || exit 1
"$here/identify.sh" "$1" > /dev/null || { echo "FAIL a source changed during the run"; exit 1; }
