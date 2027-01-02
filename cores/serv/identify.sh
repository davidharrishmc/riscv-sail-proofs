#!/usr/bin/env bash
# identify.sh: print what this proof compares and the versions of its tools; fails if one side is not the stated commit, unchanged
# usage: identify.sh <sail-riscv 0.17.1 checkout>
# Adapted from cv32e40p-v1/identify.sh
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
[ $# = 1 ] || { echo "usage: identify.sh <sail-riscv 0.17.1 checkout>" >&2; exit 1; }
identify=$here/../../identify.sh
"$identify" source SERV "$here/rtl/serv" https://github.com/olofk/serv main - f200eb2ed7b69ac1c6b8eddd47654522aeee5ce8
"$identify" source "MDU of SERV" "$here/rtl/mdu" https://github.com/zeeshanrafique23/mdu dev - 8016099f24422e62fdd32c6f684a54cf4e4d868b
"$identify" source "Sail model" "$1" https://github.com/riscv/sail-riscv master 0.17.1 23337e32c831e3cb569f5c3ffd7e3bfea1c62524
"$identify" proof
"$identify" tools yosys yosys-smtbmc bitwuzla yices-smt2 z3 cvc5 sail cadical cake_lpr sail_riscv_sim python3
echo "PASS all sides are the stated commits, unchanged"
