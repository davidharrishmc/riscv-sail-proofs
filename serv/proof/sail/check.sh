#!/usr/bin/env bash
# check.sh: prove serv_priv and serv_spec equal to the official Sail model
# usage: check.sh <sail-riscv 0.17.1 model directory> <output directory> [jobs]
# ONLY="decode enabled jump arith muldiv reset step access fetch chain access_flat fetch_flat map"   run only these parts
# CERT=0       no certificates
# REUSE=1      do not run Sail again if the output directory already holds what it wrote
# MUTANTS=1    also check that changes to the specification are caught; or name some of those in mutants.sh
# Exits 0 only if every step that ran passes.  README.md lists the tools, and what is assumed and trusted.
# Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
export PYTHONDONTWRITEBYTECODE=1
here=$(cd "$(dirname "$0")" && pwd)
model=$(cd "$1" && pwd)
mkdir -p "$2"
out=$(cd "$2" && pwd)
jobs=${3:-4}
failed=0
. "$here/lib.sh"
core=$here/../core units=$(realpath "$here/../../../cv32e40p-v1/proof/units")      # serv_expand is in serv_spec.sv, and the results of M are those of that proof

# sources <part>: the design files of each proof, with the specification from $core
sources() {
  case ${1%_flat} in
    step) echo "$core/serv_spec.sv $core/serv_priv.sv" ;;
    muldiv) echo "$core/serv_spec.sv $units/mul_product.sv $units/mdu_result.sv" ;;
    enabled) ;;
    chain) echo "$core/serv_priv.sv" ;;
    *) echo "$core/serv_spec.sv" ;;
  esac
}
declare -A text=(
  [decode]="which of all 2^32 words are legal, and the M, CSR, load and store classes"
  [enabled]="table.sail, which extensions are enabled"
  [jump]="jumps, branches, LUI and AUIPC from any even PC"
  [arith]="integer instructions and FENCE with all of x1-x31, and that M instructions change no other state"
  [muldiv]="the choice of an M result (compared with ../units, not with Sail)"
  [reset]="the first state, that Sail's reset() gives a state that satisfies the invariant of the next step"
  [step]="CSR access, traps, MRET, and interrupts, also on WFI"
  [access]="loads and stores, aligned and misaligned"
  [fetch]="instruction fetch"
  [chain]="which CSRs exist, by the official function without extract.py's division into a chain"
  [access_flat]="loads and stores with the memory map of config.py flat, in which all addresses but 32 bytes are memory"
  [fetch_flat]="instruction fetch with that map"
  [map]="the other parts have the same export with that map"
)
declare -A top=([enabled]=wally_enabled [chain]=is_CSR_accessible [jump]=wally_jump [arith]=wally_arith [step]=wally_step [access]=wally_access [fetch]=wally_fetch)
declare -A project=([enabled]=enabled [chain]=whole [jump]=jump [arith]=arith [step]=step [access]=memory [fetch]=memory)
all="decode enabled jump arith muldiv reset step access fetch chain access_flat fetch_flat map"
read -r -d '' -a names <<< "${ONLY:-$all}"
[ ${#names[@]} != 0 ] || { echo "FAIL ONLY selects no part"; exit 1; }
for name in "${names[@]}"; do [[ " $all " == *" $name "* ]] || { echo "FAIL ONLY names an unknown part: $name"; exit 1; }; done
only=" ${names[*]} "

"$here/config.py" "$here/sail.json" "$out/sail.json" && "$here/config.py" "$here/sail.json" "$out/sail_flat.json" flat || exit 1
if [ "$(sail_riscv_sim --version)" = 0.17.1 ] && sail_riscv_sim --config "$out/sail_flat.json.stock" --validate-config > "$out/sail_flat.txt" 2>&1; then
  echo "PASS sail_riscv_sim 0.17.1 accepts the flat map"
else
  report 1 "sail_riscv_sim 0.17.1 accepts the flat map" "$out/sail_flat.txt"
fi
run() { # part
  local part=$1 base=${1%_flat} start=$SECONDS exported
  if [ $part != $base ]; then config=$out/sail_flat.json keep=mhartid DEFINES="-D FLAT=1"; fi
  if [ $part = reset ]; then
    timeout "$limit" python3 "$here/reset.py" "$model" "$out/project/reset" "$out/sail.json" > "$out/reset.log" 2>&1
    report $? "sail reset" "$out/reset.log"
    return
  fi
  if [ $part = decode ]; then
    export_decode "$out/project/decode"
  elif [ $part = muldiv ]; then
    mkdir -p "$out/muldiv" && : > "$out/muldiv/spec.sv" && : > "$out/muldiv/tops"
  else
    python3 "$here/extract.py" "$model" "$out/project/$part" "${project[$base]}" "$config" > "$out/$part.extract.txt" &&
      export_sv $part "$out/project/$part" "${top[$base]}"
  fi || { report 1 "sail $part" "$out/$part/sail.log"; return; }
  exported=$((SECONDS - start))
  # shellcheck disable=SC2046
  build $part ${base}_equiv $(sources $part) "$here/${base}_equiv.sv" || { report 1 "sail $part" "$out/$part/build.out"; return; }
  prove $part
  [ $part = muldiv ] || "$here/../common/complete.sh" "sail $part" "$out/$part" ${base}_equiv $part || failed=1      # muldiv has no export of Sail
  [ "${CERT:-1}" = 0 ] || (flock 9; certificate $part; exit $failed) 9> "$out/certificate.lock" || failed=1      # one at a time: step needs 8.4 GB
  echo "     $part: Sail export $exported s, everything $((SECONDS - start)) s"
}
# same_map <part>: Sail writes the same SystemVerilog for this part with the flat map, so its proof holds for that map too
same_map() {
  local part=$1
  config=$out/sail_flat.json
  mkdir -p "$out/map"
  if [ $part = reset ]; then
    timeout "$limit" python3 "$here/reset.py" "$model" "$out/map/project/reset" "$config" > "$out/map/reset.log" 2>&1
    report $? "sail map reset with the flat map" "$out/map/reset.log"
    return
  elif [ $part = decode ]; then
    (out=$out/map; export_decode "$out/project/decode")
  else
    python3 "$here/extract.py" "$model" "$out/map/project/$part" "${project[$part]}" "$config" > "$out/map/$part.extract.txt" &&
      (out=$out/map; export_sv $part "$out/project/$part" "${top[$part]}")
  fi || { report 1 "sail map $part" "$out/map/$part/sail.log"; return; }
  python3 "$here/same.py" "$out/$part/spec.sv" "$out/map/$part/spec.sv" > "$out/map/$part.txt" 2>&1
  report $? "sail map $part has the same export with the flat map" "$out/map/$part.txt"
}
# in_parallel <command> <part...>: for the parts that are to run.  Each part that passes writes its name to a file, and a part that is not there has
# failed.  Bash's wait is not enough: in a run of some hours it forgets processes that ended long ago.
# Each part starts with failed=0, so that it does not fail because of an earlier one.  The failure of that one stays in failed of this shell.
# in_parallel also fails if that file cannot be made new, because an old one could name parts that did not pass now, or if no part is to run.
in_parallel() {
  local command=$1 part started=() passed; shift
  passed=$out/passed.$command
  { rm -f "$passed" && : > "$passed"; } 2> /dev/null || { echo "FAIL $command: cannot empty $passed"; failed=1; return; }
  for part in "$@"; do
    [[ "$only" == *" $part "* ]] || continue
    while [ "$(jobs -rp | wc -l)" -ge "$jobs" ]; do sleep 1; done
    if [ $command = run ]; then echo "== $part, ${text[$part]}"; fi
    (failed=0; ($command $part || failed=1; exit $failed) && echo "$part" >> "$passed") &
    started+=("$part")
  done
  [ ${#started[@]} != 0 ] || { echo "FAIL $command: no part is to run"; failed=1; return; }
  wait
  for part in "${started[@]}"; do grep -qx "$part" "$passed" || { echo "FAIL part $part"; failed=1; }; done
}
# step takes longest, so it starts first
in_parallel run step access access_flat arith decode fetch fetch_flat chain reset enabled jump muldiv
if [[ "$only" == *" map "* ]]; then      # it needs the exports of the others
  echo "== map, ${text[map]}"
  in_parallel same_map step arith jump chain enabled decode reset
fi

if [ "${MUTANTS:-0}" != 0 ]; then . "$here/mutants.sh"; fi

exit $failed
