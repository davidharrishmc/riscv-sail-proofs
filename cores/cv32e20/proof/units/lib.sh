# shellcheck shell=bash
# lib.sh: functions for the unit proofs.  Source it; set here, repo, out and jobs first.
# Solver runs are collected by ladder and covers, and solve runs them.  Every answer is printed as PASS, CHECKED or FAIL; failed=1 is set on a failure.
# Origin: cv32e40p-v1/proof/units/lib.sh, changed to use sby, except for the steps with uninterpreted functions, because sby
# cannot give write_smt2 the template that declares them.
# Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
failed=0
export here out LIMIT=${LIMIT:-1800}

report() { # exit code, name, log
  if [ "$1" = 0 ]; then echo "PASS $2"; else echo "FAIL $2: see $3"; failed=1; fi
}

# build <name> <top> <files...>: elaborate the design into $out/<name>/design.il, with the steps of ../core/core.sby.  DEFS: more options
build() {
  local dir=$out/$1 name=$1 top=$2 rtl=$repo/rtl prim=$repo/vendor/lowrisc_ip/ip/prim/rtl gate="write_rtlil -readable $out/$1/ungated.il"
  local keep=""
  shift 2
  # in md, opt must not merge products, because it exchanges their factors when it does
  [ "$name" != md ] || keep='setattr -set keep 1 t:$mul'
  rm -rf "$dir"
  mkdir -p "$dir"
  [ "$name" != md ] || gate="write_rtlil -readable $dir/gated.il
exec -expect-return 0 -- env -u PYTHONHOME -u PYTHONPATH python3 $here/../core/ungate.py $dir/gated.il $dir/ungated.il"
  cat > "$dir/build.ys" <<EOF
plugin -i slang
read_slang --no-proc --allow-genblk-reference --top $top -DSYNTHESIS ${DEFS:-} -I $prim -I $repo/vendor/lowrisc_ip/dv/sv/dv_utils -I $rtl $*
hierarchy -check -top $top
proc -norom -noopt
json -o $dir/ties.json $top
setundef -undriven -anyseq
setundef -anyseq
flatten
$keep
assertpmux -always
opt_clean
opt_expr
opt_dff -nodffe -nosdff
opt_clean
$gate
design -reset
read_rtlil $dir/ungated.il
setundef -undriven -anyseq
prep -top $top -flatten
memory_map
select -assert-none t:*dlatch*
select -assert-none t:*ff* r:CLK_POLARITY=0 %i
select -assert-none t:\$mem*
async2sync
chformal -lower
setundef -undriven -anyseq
setundef -anyseq
# -noff keeps the next-state logic as written, so that the solver sees the same terms on both sides
opt -full -noff
setundef -undriven -anyseq
setundef -anyseq
opt_clean
check -assert
write_rtlil $dir/design.il
EOF
  if ! yosys -q -l "$dir/build.log" "$dir/build.ys" > "$dir/build.out" 2>&1; then
    echo "FAIL build $name: see $dir/build.out"
    failed=1
    return 1
  fi
  local code=0
  python3 "$here/../common/assumptions.py" "$dir/design.il" "$name" "$here/../assumptions.txt" > "$dir/constraints.txt" 2>&1 || code=1
  report $code "$name: $(tail -1 "$dir/constraints.txt")" "$dir/constraints.txt"
}

# uninterpreted <prefix>: write <prefix>.uf.smt2, in which *, / and % are uninterpreted functions (see uf.v)
uninterpreted() {
  cat > "$1.uf.ys" <<EOF
read_verilog $here/uf_cells.v
read_rtlil $1.il
wreduce t:\$mul
opt_clean
techmap -map $here/uf.v
opt_clean
select -assert-none t:\$mul t:\$div t:\$mod
write_rtlil $1.uf.il
dffunmap
write_smt2 -wires -tpl $here/uf.tpl $1.uf.smt2
EOF
  yosys -q "$1.uf.ys" > "$1.uf.out" 2>&1
}

uf() { # solver, prefix: base case and induction
  local mode log=$2.uf_$1
  for mode in "" -i; do
    timeout "$LIMIT" yosys-smtbmc -s "$1" --presat $mode -t 1 --noprogress "$2.uf.smt2" > "$log$mode.log" 2>&1 && grep -qi "Status: passed" "$log$mode.log" || return 1
  done
}

one() { # design, step, solver: one solver run; the solver "cert" is CaDiCaL with a proof that cake_lpr checks
  local dir=$out/$1 name="$1 $2 ($3)" log code=0 start=$SECONDS
  log=$dir/sby_$2_$3/logfile.txt
  case $3 in
    cert)
      if timeout "$LIMIT" "$here/../common/certify.sh" "$dir/$2.il" 1 "$dir/$2.cert" > "$dir/$2.cert.log" 2>&1; then echo "CHECKED certificate $1 $2, $((SECONDS - start)) s"; else echo "FAIL certificate $1 $2: see $dir/$2.cert.log"; fi
      return ;;
    uf_*) log=$dir/$2.$3.log; uf "${3#uf_}" "$dir/$2" || code=1 ;;
    cover)
      IL=$dir/$2.il MODE=cover DEPTH=$COVER_DEPTH sby -f -d "$dir/sby_$2_$3" "$here/step.sby" > /dev/null 2>&1 || code=1
      name="$1 covers: $(grep -c 'Reached cover' "$log") reached" ;;
    *)
      local solver=$3
      # these two turn bit vectors into integers
      [ "$3" != cvc5int ] || solver="cvc5 --solve-bv-as-int=sum"
      [ "$3" != z3int ] || solver="z3 smt.bv.solver=2 sat.smt=true tactic.default_tactic=smt"
      IL=$dir/$2.il MODE=prove SOLVER=$solver sby -f -d "$dir/sby_$2_$3" "$here/step.sby" > /dev/null 2>&1 || code=1
      grep -qs '^PASS 0 ' "$dir/sby_$2_$3/status" || code=1 ;;
  esac
  if [ $code = 0 ]; then echo "PASS $name, $((SECONDS - start)) s"; else echo "FAIL $name: see $log"; fi
}
export -f one uf

# ladder <name> <step>...: prove the assertions whose names start with each step, assuming those of the steps before it.
# A step is <prefix>:<solvers separated by commas>.  "lemma" in place of the solvers means that another design proves the statement for all
# inputs, so here it is only assumed.  common/solver_files.py checks that for every design that a solver has read.
# The step "all" is every assertion that is left.  Each step is proved by one-step induction.
ladder() {
  local dir=$out/$1 name=$1 before="" step prefix solvers solver pattern
  shift
  for step in "$@"; do
    prefix=${step%%:*} solvers=${step#*:}
    pattern="*/*$prefix*"
    [ "$prefix" != all ] || pattern="*/*"
    if [ "$solvers" != lemma ]; then
      cat > "$dir/$prefix.ys" <<EOF
read_rtlil $dir/design.il
delete t:\$cover
$before
# there must be something to prove
select -assert-min 1 t:\$assert $pattern %i
select -set others t:\$assert $pattern %d
delete @others
setattr -unset keep t:\$mul
opt_clean
write_rtlil $dir/$prefix.il
EOF
      if ! yosys -q "$dir/$prefix.ys" > "$dir/$prefix.out" 2>&1; then report 1 "$name $prefix build" "$dir/$prefix.out"; continue; fi
      if [[ $solvers == *uf_* ]] && ! uninterpreted "$dir/$prefix"; then report 1 "$name $prefix uninterpreted" "$dir/$prefix.uf.out"; continue; fi
      for solver in ${solvers//,/ }; do echo "$name $prefix $solver" >> "$out/jobs.txt"; done
    fi
    before="$before
select -assert-min 1 t:\$assert $pattern %i
chformal -assert2assume $pattern"
  done
}

# covers <name> <cycles> <promises>: every cover statement must be reachable from reset, so that the proof is not empty.  The assertions
# whose names have <promises> are assumed, as in every step of the proof.
covers() {
  yosys -q -p "read_rtlil $out/$1/design.il; chformal -assert2assume */*$3*; chformal -assert -remove; select -assert-min 1 t:\$cover; setattr -unset keep t:\$mul; opt_clean -purge; write_rtlil $out/$1/covers.il" > "$out/$1/covers.out" 2>&1 ||
    { report 1 "$1 covers build" "$out/$1/covers.out"; return; }
  export COVER_DEPTH=$2
  echo "$1 covers cover" >> "$out/jobs.txt"
}

solve() { # run what ladder and covers have collected
  [ -s "$out/jobs.txt" ] || { echo "FAIL no solver runs"; failed=1; return; }
  xargs -P "$jobs" -L1 bash -c 'one "$0" "$1" "$2"' < "$out/jobs.txt" | tee "$out/solved.txt"
  [ "$(wc -l < "$out/solved.txt")" = "$(wc -l < "$out/jobs.txt")" ] && ! grep -qvE '^(PASS|CHECKED) ' "$out/solved.txt" || failed=1
}
