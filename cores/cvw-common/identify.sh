#!/usr/bin/env bash
# identify.sh: print what these proofs compare and the versions of their tools; fails if one side is not the stated commit, unchanged
# usage: identify.sh <sail-riscv 0.17.1 checkout>
# Another commit of cvw, from fetch-rtl.sh, is not a failure here.  The SOURCE line of the RTL then says that it is not the pinned one.
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
[ $# = 1 ] || { echo "usage: identify.sh <sail-riscv 0.17.1 checkout>" >&2; exit 1; }
identify=$here/../../identify.sh failed=0
pinned=$(cat "$here/cvw-commit")
rtl() { GIT_DIR=$here/cvw.git GIT_WORK_TREE=$here "$@"; }     # the git directory of src and config, which fetch-rtl.sh writes
# The pinned commit is main and the first four commits of a pull request that is not merged.  Print both, and fail if these commits change more than settings of reference models.
pin() {
  local base changed other
  base=$(cat "$here/cvw-base")
  changed=$(rtl git diff --name-only "$base" HEAD -- ':(top)src' ':(top)config' 2> /dev/null) || { echo "FAIL pin: $here/cvw.git lacks commit $base. Run fetch-rtl.sh"; return 1; }
  echo "BASE RTL: the pinned commit is branch main, commit $base, $(TZ=UTC rtl git show -s --format=%cd --date=format-local:%Y-%m-%d "$base"), and the first four commits of" \
    "https://github.com/openhwfoundation/cvw/pull/2270 (Give Sail and ImperasDV the platform of each Wally configuration), which was open and not merged on 2027-01-01"
  other=$(echo "$changed" | grep -vE '^config/[a-z0-9]+/(act/sail\.json|imperas(fpm)?\.ic)$')
  [ -z "$other" ] || { echo "FAIL pin: the pinned commit differs from main in $(echo "$other" | paste -s -d ' ' -)"; return 1; }
  echo "BASE RTL: these four commits change no RTL and no config.vh. In src and config they change $(echo "$changed" | paste -s -d ' ' -)"
  echo "BASE RTL: of these files the proofs read only config/rv32imc/act/sail.json. The proofs will move to main when the pull request is merged"
}
if commit=$(rtl git rev-parse HEAD 2> /dev/null); then
  if [ "$commit" = "$pinned" ]; then branch="dh/sail-platform of pull request 2270, its fourth commit"; else branch="not recorded, NOT the pinned commit $pinned"; fi
  rtl "$identify" source RTL "$here" https://github.com/openhwfoundation/cvw "$branch" - "$commit" src config || failed=1
  [ "$commit" != "$pinned" ] || pin || failed=1
else
  echo "FAIL RTL: $here/cvw.git is missing. Run fetch-rtl.sh"; failed=1
fi
"$identify" source "Sail model" "$1" https://github.com/riscv/sail-riscv master 0.17.1 23337e32c831e3cb569f5c3ffd7e3bfea1c62524 || failed=1
"$identify" proof
"$identify" tools sby yosys yosys-smtbmc bitwuzla yices-smt2 z3 cvc5 sail cadical cake_lpr sail_riscv_sim python3 || failed=1
[ $failed != 0 ] || echo "PASS both sides are the commits above, unchanged"
exit $failed
