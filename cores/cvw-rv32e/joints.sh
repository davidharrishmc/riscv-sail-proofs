#!/usr/bin/env bash
# joints.sh: elaborate the core with rv32e_refine.sv, and put regfile_model.sv in the place of its register file.  ../cvw-common/joints/joints.sh does the work
# usage: joints.sh <src directory> <output directory> [-DEXTSTALL]        rv32e_refine.sv then sets EXTERNAL_STALL_SUPPORTED to 1
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$here/../cvw-common
src=$(realpath "$1") out=$(realpath -m "$2")
shift 2
# the memories named after their size are macros
mapfile -t files < <(find "$src" -name '*.sv' ! -name cvw.sv ! -path '*/generic/mem/*_*x*.sv' | LC_ALL=C sort)
exec "$here/../cvw-common/joints/joints.sh" "$out" rv32e_refine "$here/joints.txt" "$@" -I "$root/config/rv32e" -I "$root/config/shared" "$src/cvw.sv" "${files[@]}" \
  "$here"/regfile_{size,model,joint}.sv "$here"/rv32e_{spec,refine}.sv
