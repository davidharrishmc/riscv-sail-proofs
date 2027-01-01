#!/usr/bin/env bash
# joints.sh: elaborate a core with its RTL and with models of some blocks beside them, and write
#   <output directory>/net.json          the core with the models in the place of these blocks, for the proof of the core
#   <output directory>/<name>.json       each block with its checker, at the parameters and the size that the core gives it, for a proof of its own
# usage: joints.sh <output directory> <top module> <list of joints> <arguments of read_slang>...
#   <output directory>/<name>.ys            the Yosys script that builds the design of that proof
# A line of the list is: <name> <registers, arrays or phases> <instance> <checker> <output>=<signal of the checker>... : <input port>...
# "registers" makes registers of its memories, and "arrays" keeps them for the solver, which a large one needs, and one that nothing writes, because
# memory_map would give each read another value.  check_netlist.py then refuses an array with more rows than the RTL has.
# "phases" is for a block with latches or with both edges of the clock: one step of the solver is half a cycle.
# Exits 0 only if the two netlists are the same except for these blocks, and nothing in the one with models uses another clock edge.
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=$1 top=$2 list=$3
shift 3
rm -rf "$out"; mkdir -p "$out"
# an undriven signal becomes a free one before anything can read it as a constant.  No memory_collect: it needs a start value for each bit of a memory
cat > "$out/elaborate.ys" << YS
plugin -i slang
read_slang --allow-genblk-reference --top $top $*
hierarchy -check -top $top
setundef -undriven -anyseq
proc
flatten
opt_expr -keepdc
opt_clean
write_json $out/complete.json
YS
yosys -q -l "$out/elaborate.log" "$out/elaborate.ys"
grep -v '^#' "$list" > "$out/list.txt"
sed -E 's/^[^ ]+ [^ ]+ //; s/ : .*//' "$out/list.txt" > "$out/pairs.txt"
"$here/give_values.py" "$out/complete.json" "$out/pairs.txt" "$out/given.json"
while read -r name way instance checker rest; do
  # shellcheck disable=SC2086
  "$here/take_instance.py" "$out/given.json" "$instance" "$checker" "$out/$name.json" ${rest#* : } | tee "$out/$name.taken"
  if grep -q "'assume'" "$out/$name.taken"; then echo "The checker of $name assumes something"; exit 1; fi
  case $way in
    registers) shape="memory_map
select -assert-none t:\$mem* t:*dlatch*" ;;
    arrays) shape="select -assert-min 1 t:\$mem*
select -assert-none t:*dlatch*" ;;
    phases)
      "$here/phases.py" "$out/$name.json" > "$out/$name.phases.v"
      shape="memory_map
select -assert-none t:\$mem*
read_verilog -formal $out/$name.phases.v
hierarchy -check -top phases
proc
flatten
opt_clean
dffunmap
techmap -map $here/toggle.v t:\$dff t:\$dlatch
select -assert-none t:*latch* t:\$*ff* t:\$ff %d" ;;
    *) echo "$name: no such way to build it: $way"; exit 1 ;;
  esac
  cat > "$out/$name.ys" << YS
read_json $out/$name.json
hierarchy -check -top taken
$shape
async2sync
chformal -lower
setundef -undriven -anyseq
setundef -anyseq
opt -full
setundef -undriven -anyseq
setundef -anyseq
opt_clean
check -assert
YS
done < "$out/list.txt"
"$here/put_models.py" "$out/complete.json" "$out/pairs.txt" "$out/put.json"
"$here/same_but_models.py" "$out/complete.json" "$out/put.json" "$out/pairs.txt"
yosys -q -p "read_json $out/put.json; memory_collect; opt_clean; write_json $out/net.json"
"$here/one_edge.py" "$out/net.json" "$out/complete.json" "$out/pairs.txt" clk
rm "$out"/{given,put}.json
