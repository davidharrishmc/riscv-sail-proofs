#!/usr/bin/env bash
# run.sh: compare the peripherals of CORE-V Wally and third-party designs with the same rules.  Runs everything and ends with ALL STEPS PASSED
# usage: run.sh <work directory> [pattern]
#   <work directory> is empty or that of an earlier run.  With a pattern, only the jobs whose line matches it run, and the last line says so
#   JOBS=<n> jobs at a time, 3 without it; each needs up to 3 GB
# Needs the tools of ../../install-tools.sh on PATH, Java 11 to 21, a C++20 compiler, and the network for the first run
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
[ $# -ge 1 ] || { sed -n '3,6s/^# //p' "$0" >&2; exit 1; }
mkdir -p "$1/jobs"; work=$(cd "$1" && pwd); pattern=${2:-}
fail() { echo "FAIL $*"; echo "A STEP FAILED"; exit 1; }
"$here/../../identify.sh" proof
"$here/../../identify.sh" tools verilator yosys yosys-smtbmc bitwuzla cadical cake_lpr || fail "tools"
echo "TOOL java: $(java -version 2>&1 | head -1)"
bash "$here/fetch.sh" "$work/fetched" || fail "fetch.sh"
if (cd "$work/rtl" 2> /dev/null && sha256sum --check --quiet "$here/generator/rtl.sha256" 2> /dev/null); then echo "PASS generate: the SystemVerilog of the SiFive blocks is there and has the expected checksums"
else bash "$here/generator/generate.sh" "$work/fetched" "$work/generator" "$work/rtl" > "$work/generate.log" 2>&1 || fail "generate.sh, see $work/generate.log"; echo "PASS generate: SystemVerilog of four blocks, with the expected checksums"; fi
# the RTL of pull request 2272 merged with 2237: one file differs in both
rm -rf "$work/pr2272"; mkdir "$work/pr2272"; cp -R "$work/fetched/cvw-2272/src" "$work/fetched/cvw-2272/config" "$work/pr2272/"
git merge-file "$work/pr2272/src/uncore/spi_controller.sv" "$work/fetched/cvw-base/src/uncore/spi_controller.sv" "$work/fetched/cvw/src/uncore/spi_controller.sv" || fail "merge of pull request 2272"

pairs="spi:sifive spi:wally gpio:sifive gpio:wally pwm:sifive pwm:wally plic:sifive plic:wally uart-registers:opencores uart-send:opencores uart-send:wally uart-receive:opencores"
{
  echo "wishbone"
  python3 "$here/plant.py" "$here" adapters | sed 's/^/adapter /'
  for p in $pairs; do echo "simulate ${p/:/ }"; echo "prove ${p/:/ }"; done
  for r in opencores cases overrun obi obi-planted; do echo "random $r"; done
  for t in spi release pwm plic; do echo "trace $t"; done
  # settings of the SPI that are written during a frame (csid, csdef, csmode) or at the end of a hold
  echo "frame sifive hold none -DENV_HOLD"; echo "frame sifive all none -DENV_FRAME"
  for r in csid:16 csdef:20 csmode:24; do echo "frame wally ${r%:*} some -DENV_FRAME -DONLY=${r#*:}"; echo "frame wally2272 ${r%:*} none -DENV_FRAME -DONLY=${r#*:}"; done
  echo "frame wally sckmode some -DENV_FRAME -DONLY=4 -DAUTO"; echo "frame wally2272 sckmode none -DENV_FRAME -DONLY=4 -DAUTO"
  echo "frame wally2272 sckdiv none -DENV_FRAME -DONLY=0 -DBEFORE=2"
  # the same at any time that is not at rest, so also between two frames that follow without a pause
  for r in csid:16 csdef:20 csmode:24 delay1:44; do echo "frame wally2272 ${r%:*}-gap none -DENV_FRAME -DGAP -DTIGHT -DONLY=${r#*:}"; done
  echo "frame wally delay1-gap some -DENV_FRAME -DGAP -DTIGHT -DONLY=44"
  echo "pr2272"
  # not interlock on Wally: there this rule fails without a planted error, see the frame jobs
  for p in $pairs; do python3 "$here/plant.py" "$here" "${p%:*}" | sed "s/^/planted ${p/:/ } /"; done | grep -v '^planted spi wally interlock'
} | { grep -E -- "$pattern" || true; } > "$work/list"
total=$(wc -l < "$work/list"); [ "$total" != 0 ] || fail "no job matches $pattern"
echo "RUN $total jobs"
xargs -P "${JOBS:-3}" -I{} bash -c "bash '$here/job.sh' '$work' {} || true" < "$work/list" | tee "$work/results"
passed=$(grep -c '^PASS' "$work/results" || true)
echo "$passed of $total jobs passed"
if [ "$passed" != "$total" ]; then grep '^FAIL' "$work/results" || echo "FAIL: a job ended without a result"; echo "A STEP FAILED"; exit 1; fi
if [ -n "$pattern" ]; then echo "THE CHOSEN STEPS PASSED, which is not the whole run"; else echo "ALL STEPS PASSED"; fi
