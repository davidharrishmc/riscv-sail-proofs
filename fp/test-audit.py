#!/usr/bin/env python3
"""test-audit.py: does prove.py notice a proof that does not hold together?

usage: test-audit.py <fpu> <new output directory> [--jobs N] [--only REGEX]

Each case changes a copy of fp/ so that the steps no longer prove the theorem, and pretends that every step passed.  The audit has to object, for the stated reason.
The control is the unchanged copy, for every zone, and has to be accepted.  In half precision.  Needs fetch-rtl.sh, and runs no step of a proof.
"""
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

import argparse
import importlib.util
import re
import shutil
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from types import SimpleNamespace

HERE = Path(__file__).resolve().parent
FAR = "range(f.pr + 2, {53: 161, 24: 74, 11: 35}[f.pr])"
# what it is: the message that the audit has to give, and the changes (file, text, new text)
BOTH = {
    "a claim that uses itself": ("rests on itself", [("steps", "\ncore certificate u_\n", "\ncore certificate u_ z_num\n")]),
    "a lemma whose assumption rests on the lemma": ("rests on itself", [("steps", "\ncore@0 certificate ob_m ", "\ncore@0 certificate ob_m far_res ")]),
    "a claim without a step": ("no step proves core s_zero|no step proves core x_sign", [("steps", "\ncore certificate {claim} ", "\n# ")]),
    "one solver without a certificate": ("neither a certificate nor two solvers", [("lemmas/lemmas.steps", "prod bitwuzla,yices m_zero", "prod bitwuzla m_zero")]),
    "the theorem about the flags is missing": ("does not have the claim thm_flags", [("steps", "\ntop free_certificate thm_flags ", "\n# "), ("top", "if (Zone) thm_flags:", "//")]),
    "a stronger assumption": ("top assumes top_mode: Frm <= 3", [("top", "assume (Frm <= 4)", "assume (Frm <= 3)")]),
    "another assumption": ("top assumes top_more", [("top", "    top_mode: assume (Frm <= 4);\n", "    top_mode: assume (Frm <= 4);\n    top_more: assume (~np);\n")]),
    "an assumption of the core that is not proved": ("core assumes in_mode, which nothing proves", [("core", "pr_mode: assert", "pr_none: assert"), ("steps", "certificate pr_mode", "certificate pr_none")]),
    "a zone is missing": ("core zones: not all", [("design", "\nZONES = ", "\nZONES = -1 + ")]),
    "a step that did not pass": ("not passed: core u_", []),
    "a claim that no operands reach": ("no operands reach core z_num", []),
}
CASES = {
    "cvfpu": {
        "a lemma with other parameters": ("fma_link is used with another LO", [("design", "3 - 2 ** (f.ew - 1)", "0")]),
        "the first distance is missing": ("far distances: not all", [("design", FAR, FAR.replace("+ 2", "+ 3"))]),
        "the last distance is missing": ("far distances: not all", [("design", FAR, FAR.replace("35", "34"))]),
    },
    "hardfloat": {
        "a lemma with other parameters": ("fma_link is used with another LO", [("design", "5 - 2 ** (f.ew - 1) - 2 * f.pr", "0")]),
        "a lemma for other distances": ("far_same is used with another NEAR", [("design", "- 2 * f.pr, 1, swap", "- 2 * f.pr, 0, swap")]),
        "the first distance is missing": ("far distances: not all", [("design", "range(3,", "range(4,")]),
    },
}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("fpu", choices=CASES)
    parser.add_argument("out")
    parser.add_argument("--jobs", type=int, default=2)
    parser.add_argument("--only", default=".")
    args = parser.parse_args()
    out = Path(args.out).resolve()
    out.mkdir(parents=True)
    zones = int(re.search(r"^ZONES = (\d+)$", (HERE / args.fpu / "design.py").read_text(), re.MULTILINE)[1])
    files = {"steps": f"{args.fpu}/{args.fpu}.steps", "core": f"{args.fpu}/{args.fpu}_core.sv", "top": f"{args.fpu}/{args.fpu}_top.sv", "design": f"{args.fpu}/design.py"}
    unused = {"cvfpu": "s_zero", "hardfloat": "x_sign"}[args.fpu]

    def audit(name, number, changes, zone):
        """What the audit says of a changed copy"""
        copy = out / str(number) / "fp"
        shutil.copytree(HERE, copy, ignore=shutil.ignore_patterns("rtl", "acl2", "__pycache__"))
        (copy / args.fpu / "rtl").symlink_to(HERE / args.fpu / "rtl")
        for file, old, new in changes:
            path = copy / files.get(file, file)
            text, old = path.read_text(), old.replace("{claim}", unused)
            if text.count(old) != 1:
                return [f"test-audit.py: '{old.strip()}' occurs {text.count(old)} times in {path.name}"]
            path.write_text(text.replace(old, new))
        spec = importlib.util.spec_from_file_location(f"prove{number}", copy / "prove.py")
        prove = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(prove)
        part = prove.Part(SimpleNamespace(fpu=args.fpu, format="h", zone=zone, out=str(out / str(number) / "out"), jobs=1, limit=600, only=None, reuse=[], swap=[], first=False))
        said = []
        part.say = said.append
        for design, build in part.builds.items():
            part.build(design, *build)
        part.complete("far", "d", part.far, "en", "distances")
        part.complete("core", "zone", range(part.zones), "spec.fin", "zones")
        part.passed = {(design, label) for design, _, claim, _ in part.steps for label in ([f"{claim}.{distance}" for distance in part.far] if claim == "far_g" else [claim])}
        if name == "a step that did not pass":
            part.passed.discard(("core", "u_"))
        if name == "a claim that no operands reach":
            part.empty.add(("core", "z_num"))
        part.audit()
        part.log.close()
        return [line for line in said if line.startswith("FAIL")] or ([] if any(line.startswith("PASS audit") for line in said) else ["no audit"])

    sys.path.insert(0, str(HERE))  # design.py needs designs.py
    work = [(f"control, zone {zone}", "", [], zone) for zone in range(zones)]
    work += [(name, want, changes, 0) for name, (want, changes) in {**BOTH, **CASES[args.fpu]}.items()]
    work = [case for case in work if re.search(args.only, case[0])]
    failed = 0 if work else 1
    with ThreadPoolExecutor(args.jobs) as pool:
        said = [pool.submit(audit, name, number, changes, zone) for number, (name, _, changes, zone) in enumerate(work)]
        for (name, want, _, _), answer in zip(work, said):
            lines = answer.result()
            good = any(re.search(want, line) for line in lines) if want else not lines
            failed += not good
            lines.sort(key=lambda line: not (want and re.search(want, line)))  # the expected objection first
            print(("CONTROL" if not want else "NOTICED") if good else "FAIL", f"{args.fpu} audit, {name}" + (f": {lines[0] if lines else 'nothing was noticed'}" if want or not good else ": accepted"), flush=True)
    print("THE AUDIT NOTICED EVERYTHING" if not failed else f"{failed} NOT NOTICED OR NOT RUN")
    sys.exit(failed > 0)


if __name__ == "__main__":
    main()
