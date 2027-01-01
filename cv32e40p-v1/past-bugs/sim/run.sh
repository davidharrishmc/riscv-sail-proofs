#!/usr/bin/env bash
# run.sh: does a past bug give a wrong result in a simulation?  Runs the unchanged core and changed ones on a program, with
# 8 seeds and 5 bus latencies each, and compares all their stores.
# usage: run.sh <output directory> [jobs]        needs Verilator and a C++ compiler
# Exits 0 only if the unchanged core is right in all of its 40 runs of each program.  The results of the changed cores are only printed.
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
[ $# -ge 1 ] || { echo "usage: run.sh <output directory> [jobs]"; exit 1; }
mkdir -p "$1/patches"
out=$(realpath "$1") jobs=${2:-1}
here=$(cd "$(dirname "$0")" && pwd)
patches=$out/patches
cp "$here"/../patches/*.patch "$here"/../later/*.patch "$patches/"
. "$here/../../planted-bugs/sim/functions.sh"

main="illegal_sticky flush_mepc flush_mcause flush_mtvec flush_counters mie_stale ecall_after_mul trap_csrs_early flush_before_ready jump_no_irq flush_trap_early flush_counters_not3"
csr="dret_mmode mtvec_mode_bit1 mip_masked"
printf '%s\n' unchanged $main $csr irq_vector_shift ebreak_mie | xargs -P "$jobs" -I{} bash -c 'build {}' || exit 1
compare main 0 $main
compare csr 0 $csr
compare irqvec 0 irq_vector_shift
compare ebreak 0 ebreak_mie
exit $failed
