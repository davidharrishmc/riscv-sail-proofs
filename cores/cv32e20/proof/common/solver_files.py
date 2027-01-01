#!/usr/bin/env python3
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
# Origin: cv32e40p-v1/proof/common/solver_files.py, rewritten for the directories of sby and for the promises of core/md_protocol.sv.
"""Check what every design that a solver has read assumes, and that nothing is assumed that is not listed or proved.

Usage: solver_files.py <output directory of check.sh>

The constraints of a design are those of its lines in assumptions.txt.  A step of a ladder in units/ may also assume
  - an assertion that another step of the same design proves,
  - a lemma, which another design proves by itself for all its inputs.  What the steps of the lemma assume has to be listed or proved where it is used,
  - a statement of md_protocol.sv, which the induction of core proves for the signals of the core.
determined.il, of determined.py, may assume only what is listed for its comparison and what the design.il beside it proves.
In units_sail/, design.il holds every assertion, but the solver reads it only for the covers, so it proves nothing.
No step may need itself, directly or through others.  Each solver file needs the design that it was written from.
Planted bugs and their controls are not proofs; they are left out and counted.
"""

import collections
import pathlib
import re
import sys

sys.path.insert(0, str(pathlib.Path(__file__).parent))
from assumptions import constraints, label, text  # noqa: E402

LIST = pathlib.Path(__file__).resolve().parents[1] / "assumptions.txt"
FORBIDDEN = ("$check", "$fair", "$live", "$equiv")  # chformal -lower leaves none
PROTOCOL = "md_protocol.sv"
Step = tuple[str, str]  # design in assumptions.txt, step
out = pathlib.Path(sys.argv[1]).resolve()
problems: list[str] = []


def listing(design: str) -> str:
    """Return the name in assumptions.txt of a design.  The classes of units_sail/ share two lists."""
    return design if not design.startswith("unit_sail_") else "units_sail_single" if design in ("unit_sail_mul", "unit_sail_div") else "units_sail_pair"


listed: dict[str, collections.Counter] = collections.defaultdict(collections.Counter)
for line in LIST.read_text().splitlines():
    if line and not line.startswith("#"):
        part = line.split(" ||| ")
        listed[part[0]][" ||| ".join(part[1:4])] += 1


def assertions(path: pathlib.Path) -> set[str]:
    """Return the assertions of a design in the form of constraints()."""
    found, src = set(), ""
    with path.open() as design:
        for line in design:
            word = line.split(maxsplit=2)
            if word[:2] == ["attribute", "\\src"]:
                src = line.split('"', 1)[1].rsplit('"', 1)[0]
            elif word[:1] == ["cell"]:
                if word[1] in FORBIDDEN:
                    problems.append(f"{path.relative_to(out)} has a {word[1]} cell")
                if word[1] == "$assert":
                    file, source = text(src)
                    found.add(" ||| ".join((file, label(line, word[2].strip()), source)))
                src = ""
            elif word[:1] in (["wire"], ["module"]):
                src = ""
    return found


def bare(item: str) -> str:
    """Return a constraint or assertion without the instances that it is in and without the kind of statement."""
    file, name, source = item.split(" ||| ")
    return f"{file} ||| {name.split('.')[-1]} ||| {re.sub('assert|assume', '', source, count=1)}"


def step_of(path: pathlib.Path) -> Step:
    """Return the design and step of a file that a solver has read."""
    parts = path.relative_to(out).parts
    if parts[0] == "sail":
        return "sail_" + parts[1], "all"
    if parts[0] == "units_sail":
        return "unit_" + parts[1], parts[2].split(".")[0]
    if parts[0] != "units":
        return "core", parts[0].removeprefix("sby_")
    if parts[2].startswith("sby_"):
        return parts[1], parts[2].removeprefix("sby_").rsplit("_", 1)[0] if parts[1] != "gate" else parts[2].removeprefix("sby_")
    return parts[1], parts[2].split(".")[0]


files: dict[Step, list[pathlib.Path]] = collections.defaultdict(list)
complete: list[pathlib.Path] = []
skipped = 0
for smt2 in sorted(out.rglob("*.smt2")):
    parts = smt2.relative_to(out).parts
    design = smt2.with_name("design_prep.il") if smt2.name == "design_smt2.smt2" else smt2.with_suffix(".il")
    if "engine_0" in parts:  # written by the solver run, not read
        continue
    if any("mutants" in p or p == "planted" for p in parts) or (parts[0] == "sail" and parts[1].startswith("m_")):
        skipped += 1
    elif not design.is_file():
        problems.append(f"{smt2.relative_to(out)} has no .il file")
    elif design.stat().st_mtime > smt2.stat().st_mtime:
        problems.append(f"{smt2.relative_to(out)} is older than its .il file")
    elif smt2.name == "determined.smt2":
        complete.append(design)
    else:
        files[step_of(smt2)].append(design)
for certificate in sorted([*(out / "units").rglob("*.cert.ys"), *(out / "units_sail").rglob("*.cert.ys")]):
    files[step_of(certificate)].append(certificate.with_name(certificate.name.replace(".cert.ys", ".il")))

proves: dict[Step, set[str]] = {}
extra: dict[Step, set[str]] = {}
for step, paths in files.items():
    seen = {(frozenset(assertions(path)), frozenset((constraints(str(path)) - listed[listing(step[0])]).elements())) for path in paths}
    if len(seen) != 1:
        problems.append(f"{' '.join(step)}: the designs of its solvers differ")
    proves[step], extra[step] = (set(part) for part in next(iter(seen)))
    if step[0].startswith("unit_") and step[1] == "design" and any(s[0] == step[0] and s != step for s in files):
        proves[step] = set()

needs: dict[Step, set[Step]] = {}
conditions: dict[Step, set[str]] = {}  # what the caller of a lemma has to prove for it
lemmas: list[tuple[Step, Step]] = []
used, promises = 0, set()
for step in files:
    needs[step], conditions[step] = set(), {bare(item) for item in listed[listing(step[0])]}
    for item in extra[step]:
        name = item.split(" ||| ")[1]
        if step[0] == "core" and name.startswith("guide_") and not proves[step]:
            continue  # a cover that is reached in a narrower environment is reached
        matches = [(s, a.split(" ||| ")[1]) for s in files for a in proves[s] if bare(a) == bare(item)]
        if item.startswith(PROTOCOL):
            provers = [s for s, _ in matches if s == ("core", "core")]
            promises.add(bare(item))
        else:
            same = [s for s, n in matches if s[0] == step[0] and n == name]
            lemma = [s for s, n in matches if s[0] != step[0] and "." in name and "." not in n]
            caller = [s for s, n in matches if s[0] != step[0] and "." not in name and "." in n]
            provers = same or lemma or caller
            if not same and lemma:
                lemmas.append((step, lemma[0]))
            elif not same and caller:
                conditions[step].add(bare(item))
        if not provers:
            problems.append(f"{' '.join(step)} assumes what no step proves: {item}")
            continue
        used += 1
        needs[step].add(provers[0])


def conditions_of(step: Step, seen: set[Step]) -> set[str]:
    """Return the conditions of a step and of the steps of its design that it needs."""
    seen.add(step)
    found = set(conditions[step])
    for need in needs[step]:
        if need[0] == step[0] and need not in seen:
            found |= conditions_of(need, seen)
    return found


for step, lemma_step in lemmas:
    here = {bare(i) for i in listed[listing(step[0])]} | {bare(a) for s in files if s[0] == step[0] for a in proves[s]} | conditions[step]
    for condition in conditions_of(lemma_step, set()) - here:
        problems.append(f"{' '.join(step)} uses {' '.join(lemma_step)}, which assumes: {condition}")


for path in complete:
    step = step_of(path)
    allowed = {bare(item) for item in listed[listing(step[0])]} | {bare(item) for item in proves.get(step, set())}
    for item in constraints(str(path)):
        # values that are the same in both steps, and the register that tells the first step from the second
        same_value = item == "- ||| - ||| ?" or re.fullmatch(r"box\.v \|\|\| (- \|\|\| c_in_\w+|\S*started \|\|\| initial value 1'0)", item)
        if bare(item) not in allowed and not same_value:
            problems.append(f"{path.relative_to(out)} assumes what its comparison does not prove: {item}")


def visit(step: Step, above: tuple[Step, ...]) -> None:
    if step in above:
        problems.append("a step needs itself: " + " needs ".join(" ".join(s) for s in (*above[above.index(step) :], step)))
    elif step not in done:
        for need in needs[step]:
            visit(need, (*above, step))
        done.add(step)


done: set[Step] = set()
for step in files:
    visit(step, ())
# every promise that core proves is used by a step, or it need not be one
unused = {bare(a) for a in proves.get(("core", "core"), ()) if a.startswith(PROTOCOL)} - promises
problems += [f"no step of units needs: {item}" for item in unused]
for problem in dict.fromkeys(problems):
    print(f"solver_files.py: {problem}")
if not files:
    sys.exit("solver_files.py: no designs")
print(f"{len(files)} steps with {sum(map(len, files.values()))} designs, {len(complete)} completeness checks, {used} assumptions that another step proves, {len(promises)} promises of the core, {skipped} files of planted bugs left out")
sys.exit(1 if problems else 0)
