#!/usr/bin/env bash
# run.sh: does a planted bug give a wrong result in a simulation?  Runs the unchanged core and changed ones on a program, with
# 8 seeds and 5 bus latencies each, and compares all their stores.
# usage: run.sh <output directory> [jobs]        needs Verilator and a C++ compiler
# Exits 0 only if the unchanged core is right in all of its 40 runs of each program.  The results of the changed cores are only printed.
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
[ $# -ge 1 ] || { echo "usage: run.sh <output directory> [jobs]"; exit 1; }
mkdir -p "$1"
out=$(realpath "$1") jobs=${2:-1}
here=$(cd "$(dirname "$0")" && pwd)
patches=$here/../patches
. "$here/functions.sh"

names="a_carry a_instret a_intprio a_jalrld a_linger a_miebyp a_nowake a_vector b_misalign b_wakemie"
mutants="sleep_busy div_zerosign wb_stall"
printf '%s\n' unchanged $names $mutants | xargs -P "$jobs" -I{} bash -c 'build {}' || exit 1
compare directed 0 $names
compare wfi_div 1 $mutants
exit $failed
