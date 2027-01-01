#!/usr/bin/env python3
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Check the constraints of every design that a solver read, not only of those that assumptions.py was called for.

Usage: solver_files.py <output directory of ../../check.sh>

Every *.smt2 file needs the *.il file that it was written from.  The constraints of a design are those of its line in
assumptions.txt.  A design that proves some assertions and assumes others (lib.sh of units/ makes one for each step) may also assume
an assertion that another step proves.  That step may be in another directory, for a lemma that is proved by itself.  What the
lemma assumes then has to hold where it is used: each is listed there too, or is proved there.  No step may need itself.
determined.il, of determined.py, may assume only what is listed for its comparison and what the design.il beside it proves.
Mutants and their controls are not proofs; they are skipped and counted.
"""

import collections
import pathlib
import re
import sys

sys.path.insert(0, str(pathlib.Path(__file__).parent))
from assumptions import constraints, text  # noqa: E402

LIST = pathlib.Path(__file__).resolve().parents[1] / "assumptions.txt"
FORBIDDEN = ("$check", "$fair", "$live", "$equiv")  # chformal -lower leaves none
out = pathlib.Path(sys.argv[1]).resolve()
problems: list[str] = []
listed: dict[str, collections.Counter] = collections.defaultdict(collections.Counter)
for line in LIST.read_text().splitlines():
    if line and not line.startswith("#"):
        part = line.split(" ||| ")
        listed[part[0]][" ||| ".join(part[1:4])] += 1


def name_of(path: pathlib.Path) -> str:
    """Return the name in assumptions.txt of the design that this file is or comes from."""
    parts = path.relative_to(out).parts
    if parts[0] == "unit-sail":
        return parts[1] if not parts[1].startswith("sail_") else "units_sail_single" if parts[1] in ("sail_mul", "sail_div") else "units_sail_pair"
    if parts[0] == "sail":
        return "sail_" + parts[1]
    return parts[1] if parts[0] == "units" else parts[0]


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
                    name = re.search(r"# (\S+)$", line)
                    leaf = (name[1] if name else word[2].strip()).lstrip("\\")
                    file, source = text(src)
                    found.add(" ||| ".join((file, "-" if leaf.startswith("$") else leaf, source)))
                src = ""
            elif word[:1] in (["wire"], ["module"]):
                src = ""
    return found


def leaf(item: str) -> str:
    """Return a constraint or assertion without the instances that it is in and without the kind of statement."""
    file, name, source = item.split(" ||| ")
    return f"{file} ||| {name.split('.')[-1]} ||| {re.sub('assert|assume', '', source, count=1)}"


designs, complete = [], []
skipped = 0
for smt2 in sorted(out.rglob("*.smt2")):
    if any("mut" in part for part in smt2.relative_to(out).parts):
        skipped += 1
    elif not smt2.with_suffix(".il").is_file():
        problems.append(f"{smt2.relative_to(out)} has no .il file")
    elif smt2.with_suffix(".il").stat().st_mtime > smt2.stat().st_mtime:
        problems.append(f"{smt2.relative_to(out)} is older than its .il file")
    elif smt2.name == "determined.smt2":
        complete.append(smt2.with_suffix(".il"))
    else:
        designs.append(smt2.with_suffix(".il"))

proves = {path: assertions(path) for path in designs}
extra: dict[pathlib.Path, list[str]] = {}
for path in designs:
    found = constraints(str(path))
    extra[path] = sorted((found - listed[name_of(path)]).elements())
    whole = path.name in ("design.il", "refine.il", "gate.il")
    if whole:
        problems += [f"{path.relative_to(out)} lacks: {item}" for item in (listed[name_of(path)] - found).elements()]
        problems += [f"{path.relative_to(out)} has, not listed: {item}" for item in extra[path]]

# design.il of a ladder holds every assertion, but a solver reads it only for the covers, so it proves nothing
steps = [path for path in designs if not (path.name == "design.il" and any(p.parent == path.parent and p != path for p in designs))]
needs: dict[pathlib.Path, set[pathlib.Path]] = {}
conditions: dict[pathlib.Path, set[str]] = {}  # what the caller of a lemma has to prove for it
lemmas: list[tuple[pathlib.Path, pathlib.Path]] = []
used = 0
for path in designs:
    needs[path], conditions[path] = set(), {leaf(item) for item in listed[name_of(path)]}
    for item in extra[path]:
        name = item.split(" ||| ")[1]
        inside = "." in name
        matches = [(p, a.split(" ||| ")[1]) for p in steps for a in proves[p] if leaf(a) == leaf(item)]
        same = [p for p, n in matches if p.parent == path.parent and n == name]
        lemma = [p for p, n in matches if p.parent != path.parent and inside and "." not in n]
        caller = [p for p, n in matches if p.parent != path.parent and not inside and "." in n]
        provers = same or lemma or caller
        if not provers:
            problems.append(f"{path.relative_to(out)} assumes what no step proves: {item}")
            continue
        used += 1
        needs[path].add(provers[0])
        if not same and lemma:
            lemmas.append((path, provers[0]))
        elif not same:
            conditions[path].add(leaf(item))


def conditions_of(path: pathlib.Path, seen: set[pathlib.Path]) -> set[str]:
    """Return the conditions of a step and of the steps of its directory that it needs."""
    seen.add(path)
    found = set(conditions[path])
    for need in needs[path]:
        if need.parent == path.parent and need not in seen:
            found |= conditions_of(need, seen)
    return found


for path, lemma_step in lemmas:
    here = {leaf(i) for i in listed[name_of(path)]} | {leaf(a) for p in steps if p.parent == path.parent for a in proves[p]} | conditions[path]
    for condition in conditions_of(lemma_step, set()) - here:
        problems.append(f"{path.relative_to(out)} uses {lemma_step.relative_to(out)}, which assumes: {condition}")


for path in complete:
    design = path.with_name("design.il")
    allowed = {leaf(item) for item in listed[name_of(path)]} | {leaf(item) for item in proves.get(design, set())}
    for item in constraints(str(path)):
        # values that are the same in both steps, and the register that tells the first step from the second
        same_value = item == "- ||| - ||| ?" or re.fullmatch(r"box\.v \|\|\| (- \|\|\| c_in_\w+|\S*started \|\|\| initial value 1'0)", item)
        if leaf(item) not in allowed and not same_value:
            problems.append(f"{path.relative_to(out)} assumes what its comparison does not prove: {item}")


def visit(path: pathlib.Path, above: tuple[pathlib.Path, ...]) -> None:
    if path in above:
        problems.append("a step needs itself: " + " needs ".join(str(p.relative_to(out)) for p in (*above[above.index(path) :], path)))
    elif path not in done:
        for need in needs[path]:
            visit(need, (*above, path))
        done.add(path)


done: set[pathlib.Path] = set()
for path in designs:
    visit(path, ())
for problem in dict.fromkeys(problems):
    print(f"solver_files.py: {problem}")
if not designs:
    sys.exit("solver_files.py: no designs")
print(f"solver_files.py: {len(designs)} designs, {len(complete)} completeness checks, {used} assumptions that another step proves, {skipped} files of mutants skipped")
sys.exit(1 if problems else 0)
