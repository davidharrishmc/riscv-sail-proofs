#!/usr/bin/env bash
# identify.sh: print what these proofs compare and the versions of their tools; fails if one side is not the stated commit, unchanged
# usage: identify.sh <sail-riscv 0.17.1 checkout>
# Another commit of cvw, from fetch-rtl.sh, is not a failure here.  The SOURCE line of the RTL then says that it is not the pinned one.
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
[ $# = 1 ] || { echo "usage: identify.sh <sail-riscv 0.17.1 checkout>" >&2; exit 1; }
identify=$here/../identify.sh failed=0
pinned=$(cat "$here/cvw-commit")
rtl() { GIT_DIR=$here/cvw.git GIT_WORK_TREE=$here "$@"; }     # the git directory of src and config, which fetch-rtl.sh writes
if commit=$(rtl git rev-parse HEAD 2> /dev/null); then
  if [ "$commit" = "$pinned" ]; then branch=main; else branch="not recorded, NOT the pinned commit $pinned"; fi
  rtl "$identify" source RTL "$here" https://github.com/openhwfoundation/cvw "$branch" - "$commit" src config || failed=1
else
  echo "FAIL RTL: $here/cvw.git is missing. Run fetch-rtl.sh"; failed=1
fi
"$identify" source "Sail model" "$1" https://github.com/riscv/sail-riscv master 0.17.1 23337e32c831e3cb569f5c3ffd7e3bfea1c62524 || failed=1
"$identify" proof
"$identify" tools sby yosys yosys-smtbmc bitwuzla yices-smt2 z3 cvc5 sail cadical cake_lpr sail_riscv_sim python3 || failed=1
[ $failed != 0 ] || echo "PASS both sides are the commits above, unchanged"
exit $failed
