#!/usr/bin/env bash
# check.sh: check every part of the multiplier, divider and decompressor proofs from source
# usage: check.sh <sail-riscv 0.17.1 checkout> <output directory> [jobs]
# Exits 0 only if every step passes.  LIMIT is the time limit in seconds of each solver run (default 1800).
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
. "$here/../../cvw-common/clean_env.sh" LIMIT
export PYTHONDONTWRITEBYTECODE=1
model=$(realpath "$1")
out=$(realpath -m "$2")
export JOBS=${3:-4}
[ -f "$model/model/extensions/C/zca_insts.sail" ] || { echo "check.sh: $model is not a sail-riscv checkout"; exit 1; }
mkdir -p "$out"
failed=0

"$here/mdu.sh" "$out/mdu" || failed=1
echo "== The official Sail model: compressed instructions, MUL, DIV and REM"
"$here/sail.sh" "$out/sail" "$model" "$JOBS" || failed=1
. "$here/../../cvw-common/sby.sh"
netlist_check "netlist checks of the units" "$out/netlists.log" "$out"/{mdu,sail} -- --starts "$here/starts.txt"
pairs=()
for dir in "$out"/sail/sail_*; do pairs+=("$dir/registers.json" "$dir/wallyspec.sv"); done
free_registers "free registers of Sail in the units" "$out/registers.log" "" "${pairs[@]}"
exit $failed
