#!/usr/bin/env python3
"""planted-bugs.py: put errors into the RTL and into the specification, one at a time, and see whether the proof notices each.

usage: planted-bugs.py <fpu> <output directory> [--jobs N] [--only REGEX]

In half precision.  A bug counts as caught only if a solver gives a counterexample, not if it runs out of time.
The control is the same search with the unchanged files, and has to pass.  Only the specification can make a lemma wrong,
so the lemmas are searched for its errors and for the control.
"""
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

import argparse
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent
STEPS = "^(core|hfr|top) "
LEMMAS = "^(?!prod )"    # the lemmas too, but not those about products, which read neither the RTL nor the specification


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("fpu")
    parser.add_argument("out")
    parser.add_argument("--jobs", type=int, default=2)
    parser.add_argument("--only", default=".")
    args = parser.parse_args()
    out = Path(args.out).resolve()
    out.mkdir(parents=True, exist_ok=True)
    rtl = [path for path in (HERE / args.fpu / "rtl").rglob("*") if path.is_file() and ".git" not in path.parts] + [HERE / "spec/fma_spec.sv"]
    bugs = [("control", "", "", "")]
    for line in (HERE / args.fpu / "planted-bugs.txt").read_text().splitlines():
        if line and line[0] != "#":
            bugs.append(tuple(line.split("\t")))

    def search(bug):
        name, file, old, new = bug
        swap = []
        if file:
            only = file.split(":")[-1]
            sources = [path for path in rtl if path.name == only and "RISCV" not in path.parts]
            sources = [path for path in sources if path.read_text(encoding="latin-1").count(old) == 1]
            if len(sources) != 1:
                return name, False, f"the text occurs once in {len(sources)} files, not in one"
            changed = out / name / only
            changed.parent.mkdir()
            changed.write_text(sources[0].read_text(encoding="latin-1").replace(old, new), encoding="latin-1")
            swap = ["--swap", f"{file}={changed}", "--first"]
        words = []
        for zone in ("0", "1"):
            steps = LEMMAS if zone == "0" and file in ("", "fma_spec.sv") else STEPS    # the lemmas are the same in every zone
            part = out / f"{name}.{zone}"
            command = [sys.executable, str(HERE / "prove.py"), args.fpu, "h", zone, str(part), "--jobs", "1", "--limit", "600", "--only", steps, *swap]
            done = subprocess.run(command, capture_output=True, text=True, check=False)
            log = (part / "log").read_text() if (part / "log").exists() else ""
            words.append((done.returncode, re.findall(r"^FAIL (\S+ \S+) \S+: counterexample", log, re.MULTILINE), log.count("FAIL") or done.returncode))
            if file and words[-1][1]:
                break
        if not file:
            return name, all(code == 0 for code, _, _ in words), "the unchanged files pass"
        found = [step for _, steps, _ in words for step in steps]
        return name, bool(found), f"counterexample to {', '.join(found)}" if found else "no counterexample" + (", but other failures" if any(word[2] for word in words) else "")

    failed = 0
    with ThreadPoolExecutor(args.jobs) as pool:
        for name, good, text in pool.map(search, [bug for bug in bugs if bug[0] == "control" or re.search(args.only, bug[0])]):
            failed += not good
            print(f"{'CONTROL' if name == 'control' and good else 'CAUGHT' if good else 'FAIL'} {args.fpu} {name}: {text}", flush=True)
    print("ALL PLANTED BUGS CAUGHT" if not failed else f"{failed} NOT CAUGHT OR NOT RUN")
    sys.exit(failed > 0)


if __name__ == "__main__":
    main()
