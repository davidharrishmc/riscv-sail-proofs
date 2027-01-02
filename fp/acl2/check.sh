#!/usr/bin/env bash
# check.sh: prove in ACL2 that ../spec/fma_spec.sv gives the result and the flags of rv-fma, rv-add and rv-mul, the IEEE 754 and RISC-V rules in rvfp.lisp
# usage: check.sh <prefix of install.sh> <new output directory> [jobs]
# SAT_TIMEOUT=86400  seconds for each run of the SAT solver
# Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
[ $# -ge 2 ] || { echo "usage: check.sh <prefix of install.sh> <new output directory> [jobs]"; exit 1; }
prefix=$(cd "$1" && pwd -P) jobs=${3:-2}
mkdir -p "$2"
out=$(cd "$2" && pwd -P)
[ -z "$(ls -A "$out")" ] || { echo "check.sh: $out is not empty, and an old result could be used by mistake"; exit 1; }
acl2=$prefix/acl2-8.7 commit=bc6f4f49e81a0711214a8d91f0d06e0e084d2204
for tool in cadical python3 cc; do command -v $tool > /dev/null || { echo "check.sh: $tool is not on PATH"; exit 1; }; done
[ -x "$acl2/saved_acl2" ] || { echo "check.sh: there is no ACL2 in $acl2; run install.sh first"; exit 1; }
export SBCL_HOME=$prefix/sbcl-2.5.11/lib/sbcl PATH=$out/bin:$prefix/sbcl-2.5.11/bin:$PATH SAT_TIMEOUT=${SAT_TIMEOUT:-86400} TMPDIR=$out/tmp
work=$out/books failed=0
mkdir "$work" "$out/bin" "$out/tmp"
if [ "$(git -C "$acl2" rev-parse HEAD)" != $commit ] || ! git -C "$acl2" diff --quiet HEAD; then echo "FAIL ACL2 is not commit $commit, unchanged"; failed=1; fi
echo "SOURCE specification: fp/spec/fma_spec.sv of this repository, sha256 $(sha256sum "$here/../spec/fma_spec.sv" | cut -d ' ' -f 1)"
echo "SOURCE IEEE 754 and RISC-V rules: fp/acl2/rvfp.lisp of this repository, sha256 $(sha256sum "$here/rvfp.lisp" | cut -d ' ' -f 1)"
echo "SOURCE their floating-point library: books/rtl/rel11 of ACL2, tag 8.7, commit $commit, $(TZ=UTC git -C "$acl2" show -s --format=%cd --date=format-local:%Y-%m-%d HEAD)"
"$here/../../identify.sh" proof
"$here/../../identify.sh" tools cadical || failed=1
echo "TOOL ACL2: $(echo '(good-bye)' | "$acl2/saved_acl2" | sed -n 's/.*\(ACL2 Version [0-9.]*\).*/\1/p' | sort -u), on $(sbcl --version)"
cp "$here"/*.lisp "$here"/*.acl2 "$here/fma_spec_sh.sv" "$here/../spec/fma_spec.sv" "$work"
cp "$here/cadical-lrat.sh" "$out/bin"
cc -O2 -o "$out/bin/lrat-trim" "$here/lrat-trim.c" || exit 1
maths="rvfp iround-base iround isum order arith karith product kfma9 kfma9-rv addmul"    # the other books read SystemVerilog or use a SAT solver
for book in "$work"/*.lisp; do
  name=$(basename "$book" .lisp)
  [[ " $maths " == *" $name "* ]] || cp "$here/cert-hw.acl2" "$work/$name.acl2"
done
if grep -nE 'skip-proofs|defaxiom|set-ld-skip-proofsp|:lrat-check nil' "$work"/*.lisp; then echo "FAIL a book skips a proof or assumes something"; failed=1
else echo "PASS no book skips a proof or assumes something"; fi
cd "$work" || exit 1
python3 -I -c '
import resource, subprocess, sys, time
start = time.time()
with open(sys.argv[1], "w") as log:
    subprocess.run(sys.argv[2:], stdout=log, stderr=log)
usage = resource.getrusage(resource.RUSAGE_CHILDREN)
unit = 1e9 if sys.platform == "darwin" else 1e6
print(f"TIME {time.time() - start:.0f} s, {usage.ru_utime + usage.ru_stime:.0f} s of CPU time, largest process {usage.ru_maxrss / unit:.1f} GB")
' "$out/cert.log" "$acl2/books/build/cert.pl" --acl2 "$acl2/saved_acl2" -j "$jobs" addmul-link-h addmul-link-s addmul-link-d
for book in *.lisp; do
  name=${book%.lisp}
  if [ -f "$name.cert" ]; then echo "PASS $name: $(sed -n 's/^; Purpose: //p' "$book")"; else echo "FAIL $name, see $work/$name.cert.out"; failed=1; fi
done
same=1
for file in "$here"/*.lisp "$here/fma_spec_sh.sv" "$here/../spec/fma_spec.sv"; do cmp -s "$file" "$(basename "$file")" || same=0; done
if [ $same = 1 ]; then echo "PASS inputs did not change during the run"; else echo "FAIL inputs did not change during the run: they did"; failed=1; fi
if [ $failed = 0 ]; then echo "ALL STEPS PASSED"; else echo "SOME STEPS FAILED"; fi
exit $failed
