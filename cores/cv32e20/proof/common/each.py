#!/usr/bin/env python3
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""One-step induction with one query for each assertion.  A tool for work on invariants; check.sh does not rely on it.

Usage: each.py <design_smt2.smt2> <directory> <jobs> <seconds for each> [-a regex of assertions] [-p] [-s regex of signals]...

Prints the assertions that fail or get no answer.  -p: also prints the time of those that hold.
For each failure, <directory>/<number>_<label>.txt has the named signals before and after the step; those of -s are printed.
"""

import argparse
import concurrent.futures
import pathlib
import re
import subprocess
import time

parser = argparse.ArgumentParser()
parser.add_argument("smt2")
parser.add_argument("out", type=pathlib.Path)
parser.add_argument("jobs", type=int)
parser.add_argument("limit", type=int)
parser.add_argument("-a", default="")
parser.add_argument("-p", action="store_true")
parser.add_argument("-s", action="append", default=[])
args = parser.parse_args()
text = pathlib.Path(args.smt2).read_text()
top = re.search(r"; yosys-smt2-topmod (\S+)", text)[1]
asserts = re.findall(r"; yosys-smt2-assert (\d+) (\S+)", text)
signals = re.findall(rf"\(define-fun \|{top}_n ([^|]+)\|", text)
args.out.mkdir(parents=True, exist_ok=True)
prelude = "(set-logic QF_BV)\n" + text + f"""
(declare-const s0 |{top}_s|)
(declare-const s1 |{top}_s|)
(assert (|{top}_h| s0))
(assert (|{top}_u| s0))
(assert (|{top}_a| s0))
(assert (|{top}_t| s0 s1))
(assert (|{top}_h| s1))
(assert (|{top}_u| s1))
"""


def number(value: str) -> str:
    value = value.strip()
    if value in ("true", "false"):
        return str(int(value == "true"))
    return format(int(value[2:], 2), "x") if value.startswith("#b") else value


def prove(item: tuple[str, str]) -> tuple[str, str, float]:
    index, label = item
    name = f"{index}_{re.sub('[^A-Za-z0-9_]', '_', label)[-40:]}"
    path = args.out / f"{name}.smt2"
    query = [f"(assert (not (|{top}_a {index}| s1)))", "(check-sat)", *(f"(get-value ((|{top}_n {s}| {t})))" for s in signals for t in ("s0", "s1"))]
    path.write_text(prelude + "\n".join(query) + "\n")
    start = time.time()
    try:
        run = subprocess.run(["bitwuzla", "--produce-models", str(path)], capture_output=True, text=True, timeout=args.limit)
        lines = run.stdout.splitlines()
        result = lines[0] if lines else "error " + run.stderr[:200]
    except subprocess.TimeoutExpired:
        lines, result = [], "timeout"
    path.unlink()
    trace = args.out / f"{name}.txt"
    trace.unlink(missing_ok=True)
    if result == "sat":
        values = [number(m[1]) for m in re.finditer(r"\|\s+s[01]\)\s+([^()\s]+)\s*\)\)", "\n".join(lines[1:]))]
        trace.write_text("".join(f"{s} {values[2 * i]} {values[2 * i + 1]}\n" for i, s in enumerate(signals)))
    if result != "unsat":
        print(f"{result} {name} {time.time() - start:.0f} s", flush=True)
    return name, result, time.time() - start


wanted = [a for a in asserts if re.search(args.a, a[1])]
with concurrent.futures.ThreadPoolExecutor(args.jobs) as pool:
    results = list(pool.map(prove, wanted))
print(f"{sum(r == 'unsat' for _, r, _ in results)} of {len(wanted)} hold, longest {max(t for _, _, t in results):.0f} s")
for name, result, seconds in results:
    if result != "unsat" or args.p:
        print(f"{result} {name} {seconds:.0f} s")
    if result == "sat" and args.s:
        for line in (args.out / f"{name}.txt").read_text().splitlines():
            if any(re.search(s, line.split()[0]) for s in args.s):
                print("    " + line)
