#!/usr/bin/env python3
# check-fpu.py: prove in ACL2 that the RTL of an FPU gives what IEEE 754 and RISC-V say (rvfp.lisp), for the operations of one book
# usage: check-fpu.py <fpu> <book> <prefix of install.sh> <new output directory> [jobs]
# BUGS=1  afterwards prove the book again with each planted bug of <fpu>/acl2/<book>-bugs.txt, which has to fail, and without a change, which has to pass
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
import filecmp
import hashlib
import os
import re
import resource
import shutil
import subprocess
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
COMMIT = "bc6f4f49e81a0711214a8d91f0d06e0e084d2204"
SHARED = ["rvfp", "iround-base", "iround", "order", "sat"]  # the books of this directory that the books of an FPU use
MORE = {"conv": ["isum", "arith", "karith"]}  # and more of them for some books
AFTER = {"conv": ["conv-more"], "div": ["div-example"], "sqrt": ["sqrt-example"]}  # more books, which the planted bugs do not need
# A long proof has many books: those about numbers only, and those over the RTL, which every planted bug needs again.  The last one has the theorems.
NUMBERS = {"div": ["rvdiv", "r16", "table16", "digit16", "quot16"]}
NUMBERS["sqrt"] = [*NUMBERS["div"], "sq16", "sqdigit16", "sqlater16", "sqquot16"]
STEPS = {
    "div": [
        *("div-rtl", "div-run", "round-rtl", "run-base", "rounds-base", "rounds-a", "rounds-b", "start", "special", "expo"),
        *("post-base", "post-h", "post-s", "post-d-a", "post-d-b", "join16", "finish16", "close16", "chain", "div"),
    ],
    "sqrt": [
        *("div-rtl", "div-run", "round-rtl", "run-base", "post-base", "join16", "finish16", "close16", "sqmodel16", "sqjoin16", "sqend16"),
        *("sqrounds-base", "sqrounds-a", "sqrounds-b", "sqpost-base", "sqstart", "sqspecial", "sqpost-h", "sqpost-s", "sqpost-d-a", "sqpost-d-b"),
        *("sqclose16", "sqchain", "sqrt"),
    ],
}
MORE["div"] = MORE["sqrt"] = MORE["conv"]
UNIT = {"sqrt": "div"}  # this proof is about the unit of another one, and uses its RTL and some of its books
THEOREMS = {"noncomp": 27, "conv": 102, "div": 3, "sqrt": 3}  # so many theorems there have to be
RTL = {"cvfpu": ["cvfpu/src", "cvfpu/vendor/openc910/C910_RTL_FACTORY/gen_rtl", "common_cells/src", "common_cells/include"]}
OFF = re.compile(r"^[ \t]*// pragma translate_off\n.*?^[ \t]*// pragma translate_on\n", re.MULTILINE | re.DOTALL)
failed = False


def say(ok, text):
    global failed
    failed |= not ok
    print("PASS" if ok else "FAIL", text, flush=True)


def run(*command, **options):
    return subprocess.run([str(c) for c in command], check=False, **options)


def write(work, name, text):
    (work / f"{name}.lisp").write_text(text)
    shutil.copy(HERE / ("cert-hw.acl2" if name == "sat" or not (HERE / f"{name}.lisp").exists() else "cert.acl2"), work / f"{name}.acl2")


def own_books(book):
    """The books of the directory of the FPU, without repetition"""
    return [*NUMBERS.get(book, []), *STEPS.get(book, [f"{book}-rtl", book]), *AFTER.get(book, [])]


def own_file(fpu, book, name):
    """A long proof has a directory of its own, and may use files from the directory of another one"""
    own = HERE.parent / fpu / "acl2"
    return next((path for path in (own / book / name, own / UNIT.get(book, book) / name) if path.exists()), own / name)


def sources(work, fpu, book):
    """The books and the RTL of a proof, in a directory of their own"""
    work.mkdir(parents=True)
    for name in SHARED:
        write(work, name, (HERE / f"{name}.lisp").read_text())
    for name in own_books(book):
        write(work, name, own_file(fpu, book, f"{name}.lisp").read_text())
    return rtl(work, fpu, book)


def rtl(work, fpu, book):
    for part in RTL[fpu]:
        shutil.copytree(HERE.parent / fpu / "rtl" / part, work / part)
    unit = UNIT.get(book, book)
    shutil.copy(own_file(fpu, book, f"{unit}_top.sv"), work)
    # ACL2 does not know $fatal.  It is only in regions that the source marks as not for synthesis, which become empty lines
    empty = {}
    read = own_file(fpu, book, f"{unit}-rtl.lisp").read_text()
    for path in [work / name for name in re.findall(r'"([^"]+\.s?v)"', read)]:
        text, count = OFF.subn(lambda region: "\n" * region[0].count("\n"), path.read_text())
        if count:
            path.write_text(text)
            empty[path.relative_to(work)] = count
    return empty


def change(path, old, new):
    text = path.read_text()
    if text.count(old) != 1:
        sys.exit(f"check-fpu.py: the text of a planted bug does not occur once in {path}: {old}")
    path.write_text(text.replace(old, new))


def certify(acl2, work, jobs, log, *books, go_on=True):
    with log.open("w") as out:
        run(acl2 / "books/build/cert.pl", "--acl2", acl2 / "saved_acl2", *(["-k"] if go_on else []), "-j", jobs, *books, cwd=work, stdout=out, stderr=out)


def planted(acl2, work, fpu, book, jobs, log):
    """A bug in the RTL gets its own copy of the RTL and of the two books beside the others.  A bug in the rules gets a directory with all books."""
    lines = own_file(fpu, book, f"{book}-bugs.txt").read_text().splitlines()
    bugs = [["control", "", "", ""]] + [line.split("\t") for line in lines if line and not line.startswith("#")]
    where = {}
    for name, file, old, new in bugs:
        if file == "rvfp.lisp":
            where[name] = work / "rules" / name
            sources(where[name], fpu, book)
            change(where[name] / file, old, new)
        else:
            copy = work / "bugs" / name
            rtl(copy, fpu, book)
            if file:
                change(copy / file, old, new)
            read = (work / f"{book}-rtl.lisp").read_text()
            for start in ("cvfpu/", "common_cells/", f"{book}_top.sv"):
                read = read.replace(f'"{start}', f'"bugs/{name}/{start}')
            write(work, f"{name}-rtl", read)
            write(work, name, (work / f"{book}.lisp").read_text().replace(f'"{book}-rtl"', f'"{name}-rtl"'))
            where[name] = work
    certify(acl2, work, jobs, log, *[n if d == work else f"rules/{n}/{book}" for n, d in where.items()])
    missed = []
    for name, directory in where.items():
        last = name if directory == work else book
        before = [f"{last}-rtl", *SHARED]
        passed = (directory / f"{last}.cert").exists()
        out = directory / f"{last}.cert.out"
        found = found_by(out)
        if name == "control":
            say(passed, "the control, a copy without a change, passes")
        elif all((directory / f"{b}.cert").exists() for b in before) and not passed and found:
            print(f"CAUGHT {name}: {found} is false for the values that ACL2 found", flush=True)
        else:
            missed.append(name)
    say(not missed, f"all {len(bugs) - 1} planted bugs are caught" if not missed else f"planted bugs that are not caught by a theorem: {' '.join(missed)}")


def found_by(out):
    """The theorem that fails with values for which ACL2 has run the RTL and found that the theorem is false"""
    found = re.search(r"Counterexample verified!.*?\[Failure\] in \( *DEFTHM\s+(\S+)", out.read_text(), re.DOTALL) if out.exists() else None
    return found and found[1].lower()


def planted_long(acl2, work, fpu, book, jobs, log):
    """As planted, for a proof with many books.  Each bug has a directory with the RTL and the books over it, which use the other books of the first run."""
    lines = own_file(fpu, book, f"{book}-bugs.txt").read_text().splitlines()
    bugs = [line.split("\t") for line in lines if line and not line.startswith("#")]
    missed = []
    for name, file, old, new in [["control", "", "", ""], *bugs]:
        copy = work / "bugs" / name
        rtl(copy, fpu, book)
        if file:
            change(copy / file, old, new)
        for step in STEPS[book]:
            text = (work / f"{step}.lisp").read_text()
            write(copy, step, re.sub(r'\(include-book "([^"/]+)"\)', lambda m: m[0] if m[1] in STEPS[book] else f'(include-book "../../{m[1]}")', text))
        certify(acl2, copy, jobs, log.with_name(f"bug-{name}.log"), book, go_on=file == "")
        passed = (copy / f"{book}.cert").exists()
        found = [t for t in (found_by(copy / f"{step}.cert.out") for step in STEPS[book]) if t]
        if name == "control":
            say(passed, "the control, a copy without a change, passes")
        elif (copy / f"{STEPS[book][0]}.cert").exists() and not passed and found:
            print(f"CAUGHT {name}: {found[0]} is false for the values that ACL2 found", flush=True)
        else:
            missed.append(name)
    say(not missed, f"all {len(bugs)} planted bugs are caught" if not missed else f"planted bugs that are not caught by a theorem: {' '.join(missed)}")


def main():
    if len(sys.argv) not in (5, 6) or sys.argv[1] not in RTL:
        sys.exit(f"usage: check-fpu.py {' | '.join(RTL)} <book> <prefix of install.sh> <new output directory> [jobs]")
    fpu, book = sys.argv[1:3]
    SHARED.extend(MORE.get(book, []))
    prefix, out = (Path(p).resolve() for p in sys.argv[3:5])
    jobs = sys.argv[5] if len(sys.argv) == 6 else "2"
    acl2, work = prefix / "acl2-8.7", out / "books"
    for tool in ("cadical", "cc", "git"):
        if not shutil.which(tool):
            sys.exit(f"check-fpu.py: {tool} is not on PATH")
    if not (acl2 / "saved_acl2").exists():
        sys.exit(f"check-fpu.py: there is no ACL2 in {acl2}; run install.sh first")
    if out.exists() and any(out.iterdir()):
        sys.exit(f"check-fpu.py: {out} is not empty, and an old result could be used by mistake")
    start = time.time()
    for name in ("bin", "tmp"):
        (out / name).mkdir(parents=True)
    os.environ.update(SBCL_HOME=f"{prefix}/sbcl-2.5.11/lib/sbcl", PATH=f"{out}/bin:{prefix}/sbcl-2.5.11/bin:{os.environ['PATH']}", TMPDIR=f"{out}/tmp")
    os.environ.setdefault("SAT_TIMEOUT", "86400")
    shutil.copy(HERE / "cadical-lrat.sh", out / "bin")
    subprocess.run(["cc", "-O2", "-o", out / "bin/lrat-trim", HERE / "lrat-trim.c"], check=True)
    head = run("git", "-C", acl2, "rev-parse", "HEAD", capture_output=True, text=True).stdout.strip()
    say(head == COMMIT and run("git", "-C", acl2, "diff", "--quiet", "HEAD").returncode == 0, f"ACL2 is commit {COMMIT}, unchanged")
    if run(HERE.parent / "identify.sh", fpu).returncode:
        say(False, "the RTL is the stated version, unchanged")
    rules = hashlib.sha256((HERE / "rvfp.lisp").read_bytes()).hexdigest()
    print(f"SOURCE IEEE 754 and RISC-V rules: fp/acl2/rvfp.lisp of this repository, sha256 {rules}", flush=True)
    print(f"SOURCE their floating-point library: books/rtl/rel11 of ACL2, tag 8.7, commit {COMMIT}, 2026-03-23", flush=True)
    run(HERE.parent.parent / "identify.sh", "tools", "cadical")
    for path, count in sources(work, fpu, book).items():
        print(f"NOTE {path}: {count} region between translate_off and translate_on, which is not for synthesis, is left out", flush=True)
    text = "".join(p.read_text() for p in work.glob("*.lisp"))
    say(not re.search(r"skip-proofs|defaxiom|set-ld-skip-proofsp|:lrat-check nil", text), "no book skips a proof or assumes something")
    own = "".join(p.read_text() for p in work.glob("*.lisp") if p.name != "sat.lisp")
    say(not re.search(r"defttag|defattach|progn!", own), "no book but sat.lisp, which connects the SAT solver, changes what ACL2 trusts")
    after = AFTER.get(book, [])
    certify(acl2, work, jobs, out / "cert.log", book, *after)
    for name in [*SHARED, *own_books(book)]:
        purpose = re.search(r"^; Purpose: (.*)", (work / f"{name}.lisp").read_text(), re.MULTILINE)[1]
        say((work / f"{name}.cert").exists(), f"{name}: {purpose}")
    logs = [work / f"{name}.cert.out" for name in (book, *after)]
    theorems = [t for log in logs if log.exists() for t in re.findall(rf"Form:  \( DEFTHM ({fpu.upper()}-\S+)", log.read_text())]
    print(f"THEOREMS {len(theorems)}: {' '.join(t.lower() for t in theorems)}", flush=True)
    say(len(theorems) == len(set(theorems)) == THEOREMS[book], f"there are {THEOREMS[book]} different theorems")
    if os.environ.get("BUGS") == "1" and not failed:
        (planted_long if book in STEPS else planted)(acl2, work, fpu, book, jobs, out / "bugs.log")
    same = all(filecmp.cmp(HERE / f"{n}.lisp", work / f"{n}.lisp", False) for n in SHARED)
    same &= all(filecmp.cmp(own_file(fpu, book, n), work / n, False) for n in (f"{UNIT.get(book, book)}_top.sv", *(f"{n}.lisp" for n in own_books(book))))
    say(same, "inputs did not change during the run")
    used = resource.getrusage(resource.RUSAGE_CHILDREN)
    print(f"TIME {time.time() - start:.0f} s, {used.ru_utime + used.ru_stime:.0f} s of CPU time, largest process {used.ru_maxrss / (1e9 if sys.platform == 'darwin' else 1e6):.1f} GB")
    print("SOME STEPS FAILED" if failed else "ALL STEPS PASSED")
    sys.exit(failed)


main()
