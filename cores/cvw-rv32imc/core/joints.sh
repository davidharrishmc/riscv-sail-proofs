#!/usr/bin/env bash
# joints.sh: elaborate the core with rv32imc_refine.sv, and put models in the place of the blocks in joints.txt.  ../../cvw-common/joints/joints.sh does the work
# usage: joints.sh <src directory> <output directory> [-DEXTSTALL] [-DGUIDE=<n>] [-DSTRICT_INT]        rv32imc_refine.sv explains these
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$here/../../cvw-common rv32e=$here/../../cvw-rv32e
src=$(realpath "$1") out=$(realpath -m "$2")
shift 2
# A bit array starts with zeros in SystemVerilog, and Yosys needs 8 GB for the zeros of these memories.  A logic array starts with anything, so this proves
# more.  The copies of the two files differ from the RTL in that one word.
rm -rf "$out.copies"; mkdir -p "$out.copies"
for memory in ram1p1rwbe:RAM rom1p1r:ROM; do
  file=${memory%:*}.sv
  sed -E "s/^( *)bit( \[[A-Z_]+-1:0\] ${memory#*:} ?\[)/\1logic\2/" "$src/generic/mem/$file" > "$out.copies/$file"
  changed=$(diff "$src/generic/mem/$file" "$out.copies/$file" | grep -c '^>') || true
  [ "$changed" = 1 ] || { echo "$file does not declare its array as expected"; exit 1; }
done
# the memories named after their size are macros
mapfile -t files < <(find "$src" -name '*.sv' ! -name cvw.sv ! -path '*/rvvi/*' ! -path '*/generic/mem/*_*x*.sv' ! -name ram1p1rwbe.sv ! -name rom1p1r.sv | LC_ALL=C sort)
exec "$here/../../cvw-common/joints/joints.sh" "$out" rv32imc_refine "$here/joints.txt" "$@" -I "$root/config/rv32imc" -I "$root/config/shared" "$src/cvw.sv" "${files[@]}" "$out.copies"/*.sv \
  "$rv32e"/regfile_{model,joint}.sv "$here"/{regfile_size,any,mem_sizes,mdu_operands,rom_model,ram_model,mul_model,div_model,mem_joint,mdu_joint}.sv "$here"/rv32imc_{priv,spec,refine}.sv
