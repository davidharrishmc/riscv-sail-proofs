#!/usr/bin/env bash
# job.sh: one step of run.sh.  It writes to <work>/jobs/<name>/ and prints one line, PASS or FAIL
# usage: job.sh <work directory> <kind> <arguments>, see the end of this file
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
# shellcheck disable=SC2086 # the lists of files and options are split on purpose
set -Eeuo pipefail
here=$(cd "$(dirname "$0")" && pwd); work=$(cd "$1" && pwd); shift
name="$*"; out=${name//=/-}; out=$work/jobs/${out// /-}; rm -rf "$out"; mkdir -p "$out"
exec 3>&1 > "$out/log" 2>&1
trap '[ "$BASH_SUBSHELL" != 0 ] || echo "FAIL $name: stopped at line $LINENO of job.sh, see $out/log" >&3' ERR
pass() { echo "PASS $name: $*" >&3; }
fail() { trap - ERR; echo "FAIL $name: $*, see $out/log" >&3; exit 1; }
cvw=${CVW:-$work/fetched/cvw}; rtl=$work/rtl; oc=$work/fetched/uart16550/rtl/verilog; src=$here
known_spi="-DKNOWN_INTERXFR -DKNOWN_SHORT -DKNOWN_HELD -DKNOWN_OTHERPIN -DKNOWN_RELEASED"     # the differences of SiFive's SPI, see README.md
known_oc="-DNO_CLEAR -DNO_RI -DNO_LATE -DNO_LOOP -DK_LSR7 -DK_MCR -DK_BREAKFE -DNO_IER -DNO_TRIGGER -DNO_PAIR -DNO_DLABREAD"     # those of uart16550
known_obi="-GDIVMIN=2 -DNO_BREAK -DNO_LOOP -DNO_CLEAR -DNO_OVERRUN -DEXCLUDE_A -DEXCLUDE_B -DNO_FRAMING -DK_SCR -DK_NODELAY -DNO_STOP2 -DRDA_ONLY -DK_THRE -DK_LINEPE -DK_TRIGGER -DK_EARLY -DNO_DLABREAD -DK_RESTART -DK_STALEPE"

# the files, the top modules and the options of a comparison: block, design
select_block() {
  local b=$1 d=$2 flops
  flops=$(echo "$cvw"/src/generic/flop/*.sv); files=""; def=""; inc="-I$src/common -I$src/${b%%-*}"; k=2; base=12; rules=m_
  case $b in spi|gpio|pwm|plic)
    if [ "$d" = wally ]; then
      files="$cvw/src/cvw.sv $flops $cvw/src/uncore/${b}_apb.sv $src/$b/${b}_wally.sv"; inc="$inc -I$cvw/config/rv64gc -I$cvw/config/shared"
      [ "$b" = spi ] && files="$files $cvw/src/uncore/spi_controller.sv $cvw/src/uncore/spi_fifo.sv"
    else files="$rtl/$b/${b^}Top.sv $src/$b/${b}_sifive.sv"; def=-DSIFIVE; fi ;;
  esac
  case $b in
    spi)            top=spi_search; sim=spi_random; files="$files $src/spi/spi_manual.sv"; k=4; base=20; [ "$d" = wally ] || def="$def $known_spi" ;;
    gpio|plic|pwm)  top=${b}_compare; sim=${b}_sim; files="$files $src/$b/${b}_rules.sv $src/$b/$top.sv"; [ "$b" != plic ] || base=44; [ "$b$d" != pwmsifive ] || def="$def -DKNOWN" ;;
    uart-registers) top=uart_oc_compare; sim=uart_oc_compare_sim; k=10; base=20; rules=thm_; inc="$inc -I$oc"
                    files="$oc/uart_regs.v $oc/uart_receiver.v $oc/uart_transmitter.v $oc/uart_rfifo.v $oc/uart_tfifo.v $oc/raminfr.v $oc/uart_sync_flops.v $src/uart/uart_rules.sv $src/uart/$top.sv" ;;
    uart-send|uart-receive) base=40; sim=uart_line_sim; line=uart_line_rules.sv; [ $b = uart-send ] || line=uart_receiver_rules.sv
                    if [ "$d" = wally ]; then # without the $write of each character that is sent
                      # shellcheck disable=SC2016
                      sed 's/\$write("%c", Din);//' "$cvw/src/uncore/uartPC16550D.sv" > "$out/uartPC16550D.sv"; top=uart_wally_send; def=-DWALLY; files="$flops $out/uartPC16550D.sv"
                    else top=uart_oc_${b#uart-}; files="$oc/uart_receiver.v $oc/uart_transmitter.v $oc/uart_rfifo.v $oc/uart_tfifo.v $oc/raminfr.v"; inc="$inc -I$oc"; [ $b = uart-send ] || def=-DRECEIVE; fi
                    files="$files $src/uart/$line $src/uart/$top.sv" ;;
  esac
}

# Verilator: top module, directory, options and files
build_sim() {
  local top=$1 dir=$2; shift 2; mkdir -p "$dir"
  cat > "$dir/main.cpp" <<CPP
#include "V$top.h"
#include "verilated.h"
int main(int argc, char** argv) {
  VerilatedContext c; c.commandArgs(argc, argv); V$top t{&c};
  while (!c.gotFinish()) { t.clk = 0; t.eval(); c.timeInc(1); t.clk = 1; t.eval(); c.timeInc(1); }
  t.final(); return 0;
}
CPP
  verilator --cc --exe --build -j 2 --assert --x-initial unique -Wno-fatal -Wno-lint -Wno-style -Wno-TIMESCALEMOD --top-module "$top" --Mdir "$dir/obj" "$@" "$dir/main.cpp"
}

# simulate <directory> <seed>...: the comparison chosen by select_block, with $defs.  A failed rule is an "Assertion failed" in <directory>/run
simulate() {
  local dir=$1 seed; shift
  build_sim $sim "$dir" -DSIMULATION $inc $def ${defs:-} $files "$src/${block%%-*}/$sim.sv"
  : > "$dir/run"
  for seed; do "$dir/obj/V$sim" +verilator+seed+"$seed" +verilator+rand+reset+2 ${limit:-} >> "$dir/run" 2>&1 || [ -z "${limit:-}" ]; done
  rm -rf "$dir/obj"
}
# uart_oc_compare_sim stops when random software breaks a condition, req_*.  That is the end of a run and not a failure
failures() { { grep -aoE 'Assertion failed in [^:]*' "$1/run" || true; } | sed 's/.*[.]//' | { grep -v '^req_' || true; } | sort | uniq -c | sort -rn | awk '{printf "%s %s ", $1, $2}'; }

# solver <directory>: the same comparison as SMT-LIB and RTLIL
solver() {
  local dir=$1 clock=""; mkdir -p "$dir"
  [ "$block" != spi ] || clock="delete =clkgen
read_verilog -formal $src/common/clkgen.v"
  {
    echo "plugin -i slang"
    # shellcheck disable=SC2046
    echo "read_slang --allow-genblk-reference --allow-use-before-declare -Wno-unconnected-port --top $top" $inc $def ${defs:-} $files $([ "$block" != spi ] || echo "$src/spi/spi_search.sv")
    [ -z "$clock" ] || echo "$clock"
    echo "hierarchy -check -top $top"
    [ "$block" = spi ] || echo "setundef -undriven -anyseq"
    echo "prep -top $top -flatten
memory_map
delete t:\$print
async2sync
select -assert-none t:*dlatch*"
    if [ "$block" = spi ]; then echo "dffunmap
techmap -map $src/common/toggle.v t:\\\$dff
select -assert-none t:*dff*"; else echo "select -assert-none t:*ff* r:CLK_POLARITY=0 %i"; fi
    echo "chformal -lower
setundef -undriven -anyseq
setundef -anyseq
opt -full
setundef -undriven -anyseq
setundef -anyseq
opt_clean
check -assert
write_rtlil $dir/design.il
dffunmap
write_smt2 -wires $dir/design.smt2"
  } > "$dir/build.ys"
  yosys -l "$dir/build.log" -q "$dir/build.ys"
}
smtbmc() { yosys-smtbmc -s bitwuzla --presat "$@"; }

# the steps
covers() { # every cover of the simulation is reached: directory
  if grep -aq '^cover ' "$1/run"; then grep -a '^cover ' "$1/run" | cut -d' ' -f2 | sort -u > "$1/all"
  else # these two benches do not print their covers, so they are taken from the source
    grep -ohE '^ *`COV\((cov_[a-z0-9_]+)' "$src/${block%%-*}"/*covers.svh | sed 's/.*(//' | sort -u > "$1/all"
    if [ "$block $design" = "spi sifive" ]; then sed -i -E '/^cov_(div|pol)_in_hold$|^cov_div_in_off$/d' "$1/all"; fi     # the conditions KNOWN_HELD and KNOWN_RELEASED exclude them
  fi
  grep -a '^reached ' "$1/run" | cut -d' ' -f2 | sort -u > "$1/got"
  missing=$(comm -23 "$1/all" "$1/got" | tr '\n' ' ')
  [ -s "$1/all" ] && [ -z "$missing" ] || fail "covers not reached: $missing"
}
job_simulate() { # block design
  block=$1 design=$2; select_block "$@"; local seeds=7
  defs=-DCOVERS; limit=+verilator+error+limit+1000000
  case $block in uart-registers) seeds="1 2 3 4 5 6 7 8"; limit="";; uart-send) seeds="7 8";; esac
  simulate "$out" $seeds
  [ -z "$(failures "$out")" ] || fail "failures: $(failures "$out")"
  covers "$out"
  pass "no failure, all $(wc -l < "$out/all") covers reached; $(if [ "$block" = uart-registers ]; then echo "8 runs, each until software breaks a condition"; else grep -aE '^(frames|cycles|[0-9]+ cycles)' "$out/run" | head -1; fi)"
}
job_prove() { # block design
  block=$1 design=$2; select_block "$@"; solver "$out"
  grep -a yosys-smt2-assert "$out/design.smt2" | awk '{print $4}' | sed 's/.*[.]//' > "$out/asserts"
  smtbmc -t $base "$out/design.smt2"; smtbmc -i -t $k "$out/design.smt2"
  bash "$here/common/certify.sh" "$out/design.il" $k "$out/cert" | tee "$out/certificate"
  [ "$(grep -c '^CHECKED' "$out/certificate")" = 2 ]
  pass "induction k=$k, first $base steps, certificate checked; $(grep -c "^$rules" "$out/asserts") rules ($(grep "^$rules" "$out/asserts" | sort -u | tr '\n' ' ')), $(grep -vc "^$rules" "$out/asserts") helper invariants; conditions: $(grep -a yosys-smt2-assume "$out/design.smt2" | awk '{print $4}' | sed 's/.*[.]//' | sort -u | paste -s -d ' ')"
}
planted_copy() { # list name: a copy of the sources with one error
  src=$out/src; mkdir -p "$src"; cp -r "$here"/{common,spi,gpio,pwm,plic,uart} "$src/"
  python3 "$here/plant.py" "$src" "$1" "$2"
}
job_adapter() { # block-design-name [missed]
  block=${1%%-*}; design=${1#*-}; design=${design%%-*}; planted_copy adapters "$1"; select_block "$block" "$design"; simulate "$out" 7
  found=$(failures "$out")
  if [ "${2:-}" = missed ]; then [ -z "$found" ] || fail "was expected to stay unseen, but $found"; pass "not seen, as expected: ${block}_apb ignores PSTRB"
  else [ -n "$found" ] || fail "not seen"; pass "seen: $found"; fi
}
job_planted() { # list design name [options]
  block=$1 design=$2; local name=$3 options=" ${*:4} "; planted_copy "$1" "$name"; select_block "$1" "$2"
  for o in $options; do case $o in env=*) defs=${o#env=};; esac; done
  [ "$block" != uart-registers ] || defs=-DNO_INV
  simulate "$out" 7; found=$(failures "$out")
  if [ -z "$found" ] && [ "$block" = uart-registers ]; then simulate "$out" 1 2 3 4 5 6; found=$(failures "$out"); fi
  defs=""
  if [ -z "$found" ] && [ "$block" = uart-registers ]; then found=$(random_diffs overrun "$known_oc -GEPISODES=150" | grep 'LSR1 overrun' || true); found=${found:+random software with overruns: $found}; fi
  [ -n "$found" ] || fail "not seen in simulation"
  case $options in *" noproof "*) pass "simulation: $found| the proof does not cover it"; return;; esac
  solver "$out"
  if smtbmc -i -t $k "$out/design.smt2" > "$out/induction"; then
    [ "$block" = uart-registers ] || fail "the proof still passes"
    pass "simulation: $found| the proof still passes"
  else grep -q 'Status: FAILED' "$out/induction" || fail "no answer of the solver"; pass "simulation: $found| the proof fails: $(grep -o 'Assert failed in .*' "$out/induction" | sed 's/.*: //' | sort -u | head -3 | tr '\n' ' ')"; fi
}

# random_diffs <directory> <options>: uart_random.sv.  Prints the names of the differences with their numbers
random_diffs() {
  local dir=$out/$1 u=$work/fetched/obi_peripherals/obi_uart/rtl c=$work/fetched/common_cells/src dut; shift
  case " $* " in
    *" -DOBI "*) dut="-I$work/fetched/common_cells/include -I$work/fetched/obi/include $work/fetched/obi/src/obi_pkg.sv $c/cf_math_pkg.sv $c/delta_counter.sv $c/counter.sv $c/sync.sv $c/fifo_v3.sv $u/obi_uart_pkg.sv
                      $u/obi_uart_baudgen.sv $u/obi_uart_interrupts.sv $u/obi_uart_modem.sv $u/obi_uart_rx.sv $u/obi_uart_tx.sv $u/obi_uart_register.sv $u/obi_uart.sv" ;;
    *) dut="-I$oc $oc/uart_regs.v $oc/uart_receiver.v $oc/uart_transmitter.v $oc/uart_rfifo.v $oc/uart_tfifo.v $oc/raminfr.v $oc/uart_sync_flops.v" ;;
  esac
  # shellcheck disable=SC2048
  build_sim uart_random "$dir" $* $dut "$src/uart/uart_rules.sv" "$src/uart/uart_random.sv" > "$dir.build" 2>&1
  "$dir/obj/Vuart_random" +verilator+seed+7 > "$dir/run" 2>&1; rm -rf "$dir/obj"
  grep -a '^DIFF' "$dir/run" | sed 's/^DIFF //; s/: .*//' | sort | uniq -c | awk '{$1=$1; print}' || true
}
count() { grep -a '^characters' "$out/$1/run"; }
job_random() { # opencores | cases | overrun | obi | obi-planted
  case $1 in
    opencores) # a read in the cycle in which a character arrives breaks this core; nothing else may differ
      found=$(random_diffs a "$known_oc -DNO_OVERRUN -DEXCLUDE_A -DEXCLUDE_B -GEPISODES=1200"); other=$(echo "$found" | grep -v 'after a read in the cycle of a character' | grep . || true)
      [ -z "$other" ] || fail "differences: $other"
      pass "$(count a).  Differences: $(echo "${found:-none}" | paste -s -d ';')" ;;
    cases) # the two excluded cases happen, and the designs differ there
      a=$(random_diffs a "$known_oc -DNO_OVERRUN -DEXCLUDE_B -GEPISODES=1200" | grep '^[0-9]* IIR$'); b=$(random_diffs b "$known_oc -DNO_OVERRUN -DEXCLUDE_A -GEPISODES=1200" | grep '^[0-9]* IIR$')
      pass "differences in case A: $a, in case B: $b" ;;
    overrun)
      found=$(random_diffs a "$known_oc -DEXCLUDE_A -DEXCLUDE_B -GEPISODES=150"); echo "$found" | grep -q 'LSR1 overrun' && fail "differences: $found"
      pass "the overrun bit agrees.  Differences after an overrun: $(echo "$found" | paste -s -d ';')" ;;
    obi)
      found=$(random_diffs a "-DOBI $known_obi -GEPISODES=1200"); [ -z "$found" ] || fail "differences: $found"
      pass "$(count a).  No difference, with the departures of obi_uart.md switched off" ;;
    obi-planted)
      seen=""
      for n in $(python3 "$here/plant.py" "$here" uart-registers | cut -d' ' -f1); do
        rm -rf "$out/src"; planted_copy uart-registers "$n"; [ -z "$(random_diffs "$n" "-DOBI $known_obi -GEPISODES=200")" ] || seen="$seen$n "
      done
      [ "$seen" = "timeout3 toread msrread dlab " ] || fail "planted misreadings that are seen: $seen"
      pass "4 of 13 planted misreadings are seen: $seen" ;;
  esac
}
job_trace() { # spi | release | pwm | plic: directed runs of the departures, compared with expected/
  local b=$1 c d
  {
    case $b in
      spi|pwm) for d in sifive wally; do for c in 0 1 2 3 $([ "$b" = pwm ] || echo 4); do
          block=$b; select_block "$b" $d; files=${files/ $src\/$b\/${b}_compare.sv/}; files=${files/ $src\/$b\/${b}_rules.sv/}; files=${files/ $src\/$b\/${b}_manual.sv/}; def=${def%% -DKNOWN*}
                  build_sim ${b}_departures "$out/$d$c" $inc $def -GCASE=$c $files "$src/$b/${b}_departures.sv" >&2
          echo "== $d, case $c"; "$out/$d$c/obj/V${b}_departures" | grep -v finish | if [ "$b" = spi ]; then awk -F: '$1 >= 400'; else cat; fi
        done; done ;;
      release) for d in sifive wally; do for c in 0 1 2; do
          block=spi; select_block spi $d; files=${files/ $src\/spi\/spi_manual.sv/}; def=${def%% -DKNOWN*}
                  build_sim spi_release "$out/$d$c" $inc $def -GKIND=$c $files "$src/spi/spi_release.sv" >&2
          echo "== $d, a hold is ended by a write of $(echo csmode csid csdef | cut -d' ' -f$((c + 1)))"; "$out/$d$c/obj/Vspi_release" | grep '^pol'
        done; done ;;
      plic) # both designs at once
        # shellcheck disable=SC2046
        verilator --binary --timing -j 2 --x-initial unique -Wno-fatal -Wno-lint -Wno-style -I"$cvw/config/rv64gc" -I"$cvw/config/shared" --top-module plic_trace --Mdir "$out/obj" "$cvw/src/cvw.sv" $(echo "$cvw"/src/generic/flop/*.sv) \
          "$cvw/src/uncore/plic_apb.sv" "$rtl/plic/PlicTop.sv" "$src/plic/plic_wally.sv" "$src/plic/plic_sifive.sv" "$src/plic/plic_departures.sv" >&2
        "$out/obj/Vplic_trace" +verilator+seed+7 +verilator+rand+reset+2 | grep -vE '^- |  (priority|enable, context .|threshold .)$' ;;
    esac
  } > "$out/trace"
  if [ -n "${UPDATE:-}" ]; then cp "$out/trace" "$here/expected/$b.txt"; fi
  diff "$here/expected/$b.txt" "$out/trace" || fail "the trace is not expected/$b.txt"
  rm -rf "$out"/*/obj "$out/obj"
  pass "the same as expected/$b.txt, $(wc -l < "$out/trace") lines"
}
job_frame() { # design registers options: writes of settings at other times than at rest, in simulation.  Prints the episodes with a failure
  block=spi design=${1%2272}; [ "$1" != wally2272 ] || cvw=$work/pr2272; select_block spi "$design"; defs="${*:4}"; limit=+verilator+error+limit+100000000
  simulate "$out" 7
  bad=$(awk '/^episode/ {f = 0} /Assertion failed/ {if (!f) {n++; f = 1}} END {print n + 0}' "$out/run")
  if [ "$3" = none ]; then [ "$bad" = 0 ] || fail "$bad episodes with a failure: $(failures "$out")"; else [ "$bad" != 0 ] || fail "no failure, but some were expected"; fi
  pass "$bad of 2000 episodes with a failure $(failures "$out")"
}
job_pr2272() { # the RTL of pull request 2272 merged with 2237: the rules at rest, in simulation and proved
  cvw=$work/pr2272; block=spi design=wally; select_block spi wally
  defs=-DCOVERS; limit=+verilator+error+limit+1000000; simulate "$out" 7; [ -z "$(failures "$out")" ] || fail "failures: $(failures "$out")"; covers "$out"
  defs=-DHELD; solver "$out"; smtbmc -t $base "$out/design.smt2"; smtbmc -i -t $k "$out/design.smt2"
  bash "$here/common/certify.sh" "$out/design.il" $k "$out/cert" | tee "$out/certificate"; [ "$(grep -c '^CHECKED' "$out/certificate")" = 2 ]
  pass "no failure, all covers reached; induction k=$k, first $base steps, certificate checked"
}
job_wishbone() { bash "$here/uart/wb_check.sh" "$oc" "$out" | tee "$out/result"; pass "$(grep -c '^PASS' "$out/result") checks: $(sed 's/^PASS //' "$out/result" | paste -s -d ';')"; }

kind=$1; shift
"job_$kind" "$@"
find "$out" -name '*.smt2' -delete; find "$out" -name '*.cnf' -delete; rm -rf "$out/src"
