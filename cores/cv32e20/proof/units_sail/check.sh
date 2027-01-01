#!/usr/bin/env bash
# check.sh: prove cve2_expand (../core/cve2_spec.sv) and mdu_result.sv against the official Sail model
# usage: check.sh <output directory> <sail-riscv 0.17.1 checkout> [jobs]
# Set CLASSES to run only some of the classes of extract.py.  Set EXPORT to an output directory of an earlier run to use its generated files (*/wallyspec.sv) again.
# Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
# Origin: cv32e40p-v1/proof/units, adapted to cve2
set -euo pipefail
out=$(realpath -m "$1")
model=$(realpath "$2")
jobs=${3:-5}
here=$(cd "$(dirname "$0")" && pwd)
. "$here/lib.sh"
export out model here limit EXPORT="${EXPORT:-}"

prove() {
  . "$here/lib.sh"
  local class=$1 dir=$out/sail_$1 top=expand_equiv kind=pair files="$here/../core/cve2_spec.sv $here/expand_equiv.sv"
  if [ "$class" = mul ] || [ "$class" = div ]; then
    top=mdu_sail kind=single files="$here/../units/mul_product.sv $here/../units/mdu_result.sv $here/mdu_lemmas.sv $here/mdu_sail.sv"
  fi
  rm -rf "$dir"
  mkdir -p "$dir"
  if [ -n "$EXPORT" ]; then
    cp "$EXPORT/sail_$class/wallyspec.sv" "$dir/"
  else
    python3 "$here/extract.py" "$model" "$dir/model" "$class"
    (cd "$dir/model" && sail --no-warn --strict-var --memo-z3-path "$dir/z3" --config rv32imc.json \
      --sv --sv-comb --sv-inregs --sv-outregs --sv-no-strings --sv-nomem --sv-no-write-flush \
      --sv-global-prefix sail_globals --sv-toplevel wally_step --Oconstant-fold \
      --sv-output-dir "$dir" -o wallyspec $(cat wally.files)) > "$dir/sail.log" 2>&1 || { report 1 "sail $class export" "$dir/sail.log"; exit 1; }
  fi
  python3 "$here/wrap.py" "$dir/wallyspec.sv" "$dir" $kind > "$dir/wrap.log"
  cat > "$dir/build.ys" <<EOF
read_slang --top $top -G CLASS="$class" -I $(sail --dir)/lib/sv $dir/spec.sv $files
hierarchy -check -top $top
proc
json -o $dir/ties.json $top
flatten
select -assert-none t:*dlatch* t:*ff*
# before any other pass, so that every reader of an undriven in_* signal sees the same arbitrary value
setundef -undriven -anyseq
setundef -anyseq
json -o $dir/free.json
opt_clean -purge
chformal -lower
opt -full
# opt can leave undefined bits, which write_smt2 would read as 0; make them arbitrary too
setundef -undriven -anyseq
setundef -anyseq
opt_clean
check -assert
write_rtlil $dir/design.il
dffunmap
write_smt2 -wires $dir/design.smt2
EOF
  yosys -q -m slang -l "$dir/build.log" "$dir/build.ys" > "$dir/build.out" 2>&1 || { report 1 "sail $class build" "$dir/build.out"; exit 1; }
  local code=0 inlined=
  python3 "$here/../common/free_registers.py" "$dir/free.json" "$dir/wallyspec.sv" > "$dir/free.txt" 2>&1 || code=1
  report $code "sail_$class starts in any state of Sail's registers" "$dir/free.txt"
  rm -f "$dir/free.json"
  code=0
  if [ $kind = single ]; then
    ports "$dir/result.json" mdu_result $files; inlined="result=$dir/result.json"
  else
    ports "$dir/dut.json" cve2_expand "$here/../core/cve2_spec.sv"; ports "$dir/sail_pair.json" sail_pair -I "$(sail --dir)/lib/sv" "$dir/spec.sv"
    inlined="dut=$dir/dut.json sail=$dir/sail_pair.json"
  fi
  constraints "$dir/design.il" units_sail_$kind "$dir/ties.json" $top $inlined > "$dir/constraints.txt" 2>&1 || code=1
  report $code "sail_$class has only the listed constraints" "$dir/constraints.txt"
  ladder "sail_$class" $2
  [ $kind = single ] || certificate "sail_$class" all
  covers "sail_$class" 1
  exit $failed
}
export -f prove

steps() { # the steps for a class: only the arithmetic classes need their own solver
  case $1 in
    mul) echo low_same:lemma bound_quot:lemma all:uf_bitwuzla,uf_yices ;;
    div) echo low_same:lemma bound_quot:lemma all:uf_bitwuzla,uf_z3 ;;
    move) echo all:bitwuzla ;;           # yices does not finish; the certificate is the second opinion
    *)   echo all:bitwuzla,yices ;;
  esac
}
export -f steps
# the two lemmas that mul and div assume, for all values
build low low_half "" "$here/mdu_lemmas.sv"
ladder low low_same:bitwuzla,yices,z3
build bound quot_bound "" "$here/mdu_lemmas.sv"
ladder bound bound_quot:bitwuzla,yices,z3
classes=${CLASSES:-$(python3 "$here/extract.py" --list)}
printf '%s\n' $classes | xargs -P "$jobs" -I{} bash -c 'prove {} "$(steps {})"' || failed=1
exit $failed
