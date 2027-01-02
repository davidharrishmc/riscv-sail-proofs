# shellcheck shell=bash
# sby.sh: run sby, and turn its results into the PASS and FAIL lines of a check.sh.  Source it; it sets failed=1 on a failure.
# sby writes <task directory>/status, "<result> <exit code> <seconds>", as its last act.  Only PASS 0 passes, so a task that was
# stopped, ran out of time, lost its solver or got no answer from it is a failure.
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

# sby_solve <file> <output directory> <jobs> <task>...: solve each task in <output directory>/sby_<task>
# One sby for each task: in a common one, LIMIT counts from the start of the first, and one that reaches it can stop the others.
# -d, not --prefix: with --prefix they share a status database, which sby -f deletes even if another sby has just opened it.
sby_solve() {
  (cd "$(dirname "$1")" && printf '%s\n' "${@:4}" | OUT=$2 xargs -P "$3" -I{} sby -f -j 1 -d "$2/sby_{}" "$(basename "$1")" {}) >> "$2/sby.log" 2>&1 || failed=1
}

sby_pass() { # step, task directory...: every task passed
  local name=$1 dir
  shift
  for dir; do
    if ! grep -qs '^PASS 0 ' "$dir/status"; then echo "FAIL $name: $(cut -d' ' -f1 "$dir/status" 2> /dev/null || echo no result), see $dir/logfile.txt"; failed=1; return; fi
  done
  echo "PASS $name"
}

sby_half() { # step, task directory, basecase or induction: this half of a task in prove mode passed
  if [ -f "$2/status" ] && grep -q "summary: engine_0 .* returned pass for $3\$" "$2/logfile.txt"; then echo "PASS $1"
  else echo "FAIL $1: $(cut -d' ' -f1 "$2/status" 2> /dev/null || echo no result), see $2/logfile.txt"; failed=1; fi
}

netlist() { # step, joints.sh, src directory, output directory, defines...: the core with its RTL and with models gives the same netlist except for the blocks replaced
  local name=$1 script=$2 log=$4.log
  if "$script" "$3" "$4" "${@:5}" > "$log" 2>&1; then echo "PASS $name"; else echo "FAIL $name: see $log"; failed=1; fi
}

netlist_check() { # step, log, directory... -- option of check_netlist.py...: the solver gives nothing in the netlists there another meaning
  local name=$1 log=$2 dirs=() netlists
  shift 2
  while [ $# -gt 0 ] && [ "$1" != -- ]; do dirs+=("$1"); shift; done
  # Every file that a solver reads, and from it the netlist it was made of.  Not those of planted bugs, and not the register file with flip-flops:
  # clk2fflogic gives its registers for the clock start values, and it is not part of the proof
  mapfile -t netlists < <(find "${dirs[@]}" \( -name mutants -o -name sby_unused_regfile \) -prune -o -name '*.smt2' -print |
    sed -E 's#/model/[^/]*\.smt2$#/model/design_prep.il#; s#(\.ufs?)?\.smt2$#.il#' | sort -u)
  if [ ${#netlists[@]} -gt 0 ] && "$(dirname "${BASH_SOURCE[0]}")/joints/check_netlist.py" "${netlists[@]}" -j "${JOBS:-1}" "${@:2}" > "$log" 2>&1; then echo "PASS $name"
  else echo "FAIL $name: see $log"; failed=1; fi
}

free_registers() { # step, log, registers that the configuration sets, then a netlist and its export...: a comparison with Sail begins in any state (free_registers.py)
  local name=$1 log=$2 constant bad=0 netlists=()
  read -ra constant <<< "$3"
  shift 3
  [ $# -gt 0 ] || bad=1
  : > "$log"
  while [ $# -gt 0 ]; do
    "$(dirname "${BASH_SOURCE[0]}")/free_registers.py" "$1" "$2" --constant "${constant[@]}" >> "$log" 2>&1 || bad=1
    netlists+=("$1")
    shift 2
  done
  if [ $bad = 0 ]; then echo "PASS $name"; rm -f "${netlists[@]}"; else echo "FAIL $name: see $log"; failed=1; fi
}
