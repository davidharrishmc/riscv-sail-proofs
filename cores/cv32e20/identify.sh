#!/usr/bin/env bash
# identify.sh: print what this proof compares and the versions of its tools; fails if one side is not the stated commit, unchanged
# usage: identify.sh <sail-riscv 0.17.1 checkout>
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
[ $# = 1 ] || { echo "usage: identify.sh <sail-riscv 0.17.1 checkout>" >&2; exit 1; }
identify=$here/../../identify.sh
"$identify" source RTL "$here/cve2" https://github.com/openhwfoundation/cve2 main - 48e6c278868278fe24e8f7d7bfd7a1dff4d10e8e
"$identify" source "Sail model" "$1" https://github.com/riscv/sail-riscv master 0.17.1 23337e32c831e3cb569f5c3ffd7e3bfea1c62524
"$identify" proof
"$identify" tools sby yosys yosys-smtbmc bitwuzla yices-smt2 z3 cvc5 sail cadical cake_lpr sail_riscv_sim verilator python3
echo "PASS both sides are the stated commits, unchanged"
