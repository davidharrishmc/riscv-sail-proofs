#!/usr/bin/env bash
# run.sh: does the proof notice the planted bugs?  Runs ../proof/patch.sh, with its control, on each patch in patches/
# usage: run.sh <output directory> [jobs] [name...]        for example: run.sh /tmp/planted 1 a_shamt
# PATCHES names another directory of patches
# Exits 0 only if every bug is caught and every control passes.
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
[ $# -ge 1 ] || { echo "usage: run.sh <output directory> [jobs] [name...]"; exit 1; }
mkdir -p "$1"
out=$(realpath "$1") jobs=${2:-1}
here=$(cd "$(dirname "$0")" && pwd)
patches=$(realpath "${PATCHES:-$here/patches}")
export out here patches
one() {
  local code=0
  "$here/../proof/patch.sh" "$patches/$1.patch" "$out/$1" > "$out/$1.log" 2>&1 || code=1
  echo "$1: $(grep -E '^(RESET|INDUCTION|PASSES|CONTROL|FAIL|ERROR|UNKNOWN|CAUGHT|NOT|patch.sh)' "$out/$1.log" | tr -s ' ' | tr '\n' ';')"
  return $code
}
export -f one
if [ $# -gt 2 ]; then printf '%s\n' "${@:3}"; else basename -a -s .patch "$patches"/*.patch; fi | xargs -P "$jobs" -I{} bash -c 'one {}'
