#!/usr/bin/env bash
# Put one past bug back into a copy of the RTL and ask the proof in ../proof about it, as ../proof/core/mutant.sh and ../proof/units/mutants.sh do
# for a planted bug: the same searches from reset, then the same induction step.  Nothing in ../proof or ../cve2 is changed.
# usage: run.sh <name> <work directory>             patches/<name>.patch, with the search of the table below
#        run.sh planted:<name> <work directory>     a planted bug of ../proof/core/mutants.txt or ../proof/units/mutants.txt, to test this script
#        run.sh control <search> <work directory>   the unchanged RTL: core:<guide>, core:proof, md:<mask>@<step> or gate
# Results:
#   RESET      a theorem fails in a run from reset
#   INDUCTION  no run from reset was found in the steps searched, but the proof fails.  The state may be one that no program reaches
#   MISSED     the proof passes with the bug
#   UNKNOWN    no answer, or a solver ran out of time or memory
#   ERROR      the patch does not apply or the RTL does not build
# The last line names the control that belongs to the result; run each control once, and count no result without it.
# LIMIT: seconds for each solver run.  TRACE=1: after RESET in the core, the same search again, with a waveform in <work directory>/<name>/trace.
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
export PYTHONDONTWRITEBYTECODE=1
core=$here/../proof/core units=$here/../proof/units tree=$here/../cve2

# The search for each patch, chosen from what the bug needs before any run: guide[@step] of cve2_refine.sv.
# 48: OP-IMM, SYSTEM and FENCE without memory; 4: all instructions with bus errors; 113: interrupts with small programs.
search_of() {
  case $1 in
    mstatus_reset) echo "core:48" ;;
    mcountinhibit_reset) echo "core:48" ;;
    dret_counted) echo "core:48" ;;
    vendor_arch_id) echo "core:48" ;;
    mcounteren_menvcfg_legal) echo "core:48" ;;
    umode_reachable) echo "core:48" ;;
    pmp_csrs_legal) echo "core:48" ;;
    mstatush_mconfigptr_illegal) echo "core:48" ;;
    sleep_before_enable) echo "core:48" ;;
    boot_addr_low_bits) echo "core:48" ;;
    mip_masked_by_mie) echo "core:113" ;;
    fetch_error_mtval) echo "core:4" ;;
    load_error_writes) echo "core:4" ;;
    shift_bits_26_25) echo "core:48" ;;
    gorci_legal) echo "core:48" ;;
    traps_counted) echo "core:48" ;;
    split_mtval_plus4) echo "core:4" ;;
    id_csrs_illegal) echo "core:48" ;;
    fast_irq_highest_first) echo "core:113@15" ;;
    *) return 1 ;;
  esac
}

fails() { grep -aoE 'Assert failed in [^ ]*: [^ ]*' "$1" 2> /dev/null | sed 's/.*: //' | sort -u | head -4 | tr '\n' ' '; }
laststep() { grep -aoE 'Checking assertions in step [0-9]+' "$1" | tail -1 | grep -oE 'step [0-9]+'; }
status() { cut -d' ' -f1 "$1/status" 2> /dev/null || echo none; }
copy() { # directory: a new copy of the RTL
  mkdir -p "$1/tree/vendor/lowrisc_ip/dv/sv" "$1/tree/vendor/lowrisc_ip/ip/prim"
  cp -RL "$tree/rtl" "$1/tree/rtl"
  cp -RL "$tree/vendor/lowrisc_ip/ip/prim/rtl" "$1/tree/vendor/lowrisc_ip/ip/prim/rtl"
  cp -RL "$tree/vendor/lowrisc_ip/dv/sv/dv_utils" "$1/tree/vendor/lowrisc_ip/dv/sv/dv_utils"
}
md_search() { # directory, mask, step: as search() in ../proof/units/mutants.sh; sets result
  DEFS="-D GUIDE=$2" BUILD=1 REPO=$1/tree "$units/check.sh" "$1/guided" 1 > "$1/guided.txt" 2>&1
  yosys -q -p "read_rtlil $1/guided/md/design.il; select -assert-min 1 t:\$assume */*guide_few* %i; chformal -assert2assume */*thm_md*; delete t:\$cover; select -set t t:\$assert */*_thm_* %i; select -assert-count 3 @t; delete t:\$assert @t %d; setattr -unset keep t:\$mul; opt_clean; write_rtlil $1/theorem.il" > "$1/theorem.txt" 2>&1 || { result=ERROR; return; }
  IL=$1/theorem.il MODE=bmc SKIP=$3 DEPTH=$(($3 + 1)) LIMIT=${LIMIT:-14400} sby -f -d "$1/reset" "$units/step.sby" > /dev/null 2>&1
  result=$(status "$1/reset")
}

core_part() { # name, directory, guide[@step]
  local name=$1 dir=$2 guide=${3%@*} steps="8 11 14" searched='' step log
  [ $((guide & 1)) = 0 ] || steps="14 17 11"
  [[ $3 != *@* ]] || steps=${3#*@}
  cd "$core" || exit 1
  export RTL=$dir/tree
  for step in $steps; do
    GUIDE=$guide SKIP=$step DEPTH=$((step + 1)) LIMIT=${LIMIT:-14400} sby -f -d "$dir/reset$step" core.sby theorem > "$dir/reset$step.log" 2>&1
    [ -s "$dir/reset$step/model/design_prep.il" ] || { echo "ERROR     $name: build, see $dir/reset$step.log"; return 1; }
    log=$dir/reset$step/logfile.txt result=$(status "$dir/reset$step")
    if [ "$result" = FAIL ]; then
      echo "RESET     $name: $(fails "$log")at $(laststep "$log"), guide $guide"; echo "needs: control core:$guide"
      if [ "${TRACE:-0}" = 1 ]; then
        sed '/^theorem: vcd off$/d' core.sby > "$dir/trace.sby"
        GUIDE=$guide SKIP=$step DEPTH=$((step + 1)) LIMIT=${LIMIT:-14400} sby -f -d "$dir/trace" "$dir/trace.sby" theorem > "$dir/trace.log" 2>&1
        echo "trace: $(fails "$dir/trace/logfile.txt")$(find "$dir/trace" -name '*.vcd' | head -1)"
      fi
      return 0
    fi
    searched+=" $step:$result"
  done
  LIMIT=${LIMIT:-7200} sby -f -d "$dir/step" core.sby core > "$dir/step.log" 2>&1
  log=$dir/step/logfile.txt
  if [ "$(status "$dir/step")" = PASS ]; then
    echo "MISSED    $name (from reset, step:result$searched, guide $guide)"; echo "needs: control core:proof"; return 2
  elif grep -q 'induction: ##.*Status: failed' "$log"; then
    echo "INDUCTION $name: $(fails "$log")(from reset, step:result$searched, guide $guide)"; echo "needs: control core:proof"; return 0
  fi
  echo "UNKNOWN   $name: no answer (from reset, step:result$searched, guide $guide)"; return 1
}
md_part() { # name, directory, mask@step
  local name=$1 dir=$2 mask=${3%@*} step=${3#*@} log
  md_search "$dir" "$mask" "$step"; log=$dir/reset/logfile.txt
  if [ "$result" = ERROR ]; then echo "ERROR     $name: build, see $dir/guided.txt and $dir/theorem.txt"; return 1; fi
  if [ "$result" = FAIL ]; then echo "RESET     $name: $(fails "$log")at $(laststep "$log"), md:$3"; echo "needs: control md:$3"; return 0; fi
  if MD=1 REPO=$dir/tree "$units/check.sh" "$dir/proof" 1 > "$dir/proof.txt" 2>&1; then echo "MISSED    $name (from reset: $result, md:$3)"; echo "needs: control md:$3"; return 2; fi
  if grep -qa '^FAIL' "$dir/proof.txt"; then
    echo "INDUCTION $name: $(grep -a '^FAIL' "$dir/proof.txt" | head -3 | sed 's/^FAIL //; s/: see.*//' | tr '\n' ';') (from reset: $result, md:$3)"; echo "needs: control md:$3"; return 0
  fi
  echo "UNKNOWN   $name: no answer, see $dir/proof.txt"; return 1
}
gate_part() { # name, directory
  (cd "$units" && REPO=$2/tree sby -f -d "$2/reset" gate.sby gate_theorem) > /dev/null 2>&1
  case $(status "$2/reset") in
    FAIL) echo "RESET     $1: $(fails "$2/reset/logfile.txt")at $(laststep "$2/reset/logfile.txt"), gate"; echo "needs: control gate" ;;
    PASS) echo "MISSED    $1 (gate)"; echo "needs: control gate"; return 2 ;;
    *) echo "UNKNOWN   $1: $(status "$2/reset"), see $2/reset"; return 1 ;;
  esac
}

[ $# -ge 2 ] || { sed -n '4,6s/^# //p' "$0"; exit 1; }
if [ "$1" = control ]; then
  [ $# = 3 ] || { echo "usage: run.sh control <search> <work directory>"; exit 1; }
  spec=$2; mkdir -p "$3"; dir=$(cd "$3" && pwd)/control_${spec//[:@]/_}
  [ ! -e "$dir" ] || { echo "run.sh: $dir exists"; exit 1; }
  copy "$dir"; export RTL=$dir/tree
  case $spec in
    core:proof)
      cd "$core" || exit 1
      LIMIT=${LIMIT:-7200} sby -f -d "$dir/step" core.sby core > "$dir/step.log" 2>&1
      result=$(status "$dir/step") text="the whole proof of the core passes for the unchanged RTL" log=$dir/step/logfile.txt ;;
    core:*)
      cd "$core" || exit 1
      guide=${spec#core:} guide=${guide%@*}
      GUIDE=$guide DEPTH=12 LIMIT=${LIMIT:-14400} sby -f -d "$dir/reset" core.sby controlall > "$dir/reset.log" 2>&1
      result=$(status "$dir/reset") text="guide $guide: the unchanged RTL passes in every step, by induction" log=$dir/reset/logfile.txt ;;
    md:*)
      mask=${spec#md:}; md_search "$dir" "${mask%@*}" "${mask#*@}"
      text="$spec: the unchanged RTL passes" log=$dir/reset/logfile.txt ;;
    gate)
      (cd "$units" && REPO=$dir/tree sby -f -d "$dir/reset" gate.sby gate) > /dev/null 2>&1
      result=$(status "$dir/reset") text="gate: the proof of the unchanged clock gate passes" log=$dir/reset/logfile.txt ;;
    *) echo "run.sh: unknown search $spec"; exit 1 ;;
  esac
  if [ "$result" = PASS ]; then echo "CONTROL   $text"; exit 0; fi
  echo "FAIL      control $spec: $result $(fails "$log")"; exit 1
fi

name=${1#planted:}; mkdir -p "$2"; dir=$(cd "$2" && pwd)/$name
[ ! -e "$dir" ] || { echo "run.sh: $dir exists"; exit 1; }
copy "$dir"
if [[ $1 == planted:* ]]; then
  for part in core units; do
    line=$(grep -E "^$name \|\|\| " "$here/../proof/$part/mutants.txt") || continue
    search=$(awk -F ' \\|\\|\\| ' '{print $3}' <<< "$line"); [ $part = units ] || search=core:$search
    python3 "$core/mutate.py" "$here/../proof/$part/mutants.txt" "$name" "$dir/tree/rtl" || { echo "ERROR     $name: mutate"; exit 1; }
    break
  done
  [ -n "${search:-}" ] || { echo "ERROR     $name: no such planted bug"; exit 1; }
else
  search=$(search_of "$name") || { echo "ERROR     $name: no search in the table"; exit 1; }
  patch -p1 -F0 --no-backup-if-mismatch -d "$dir/tree" < "$here/patches/$name.patch" > "$dir/patch.log" 2>&1 || { echo "ERROR     $name: the patch does not apply"; exit 1; }
fi
changed=$(cd "$dir/tree/rtl" && for file in *; do cmp -s "$file" "$tree/rtl/$file" || echo "$file"; done)
[ -n "$changed" ] || { echo "ERROR     $name: nothing changed"; exit 1; }
# every changed file must be one that the searched part of the proof reads
for file in $changed; do
  n=${file#cve2_} n=${n%.sv}
  case ${search%%:*} in
    core) read=" $(sed -n 's/^names = "\(.*\)"$/\1/p' "$core/core.sby") " ;;
    md) read=" pkg alu multdiv_fast ex_block " ;;
    gate) read=" clock_gate " ;;
  esac
  [[ $read == *" $n "* ]] || { echo "ERROR     $name: $file is not read by the search $search"; exit 1; }
done
echo "changed: ${changed//$'\n'/ }, search $search"
case $search in
  core:*) core_part "$name" "$dir" "${search#core:}" ;;
  md:*) md_part "$name" "$dir" "${search#md:}" ;;
  gate) gate_part "$name" "$dir" ;;
esac
