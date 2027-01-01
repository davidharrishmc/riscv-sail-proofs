#!/usr/bin/env python3
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
# Origin: cv32e40p-v1/proof/common; label() is new.
"""Check that an elaborated design has exactly the listed constraints, wherever they come from, the RTL included.

Usage: assumptions.py <design.il> <name> <list> [--print]

A constraint is a cell that restricts the runs ($assume, $check with that flavor, $fair, $anyconst and $allconst), or a register
with an initial value.  It is identified by its file, its name and its source text.  The list has one line for each, with the design,
"file ||| name ||| text" and a reason, separated by " ||| ".  The condition of an enclosing "if" is not part of the text.
--print writes the lines of the design instead, without a reason, for a person to check.
"""

import collections
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
CELLS = ("$assume", "$fair", "$live", "$anyconst", "$allconst", "$allseq", "$initstate")


def text(src: str) -> tuple[str, str]:
    """Return the file name and the source text of the first location in a src attribute."""
    match = re.match(r"(.*?):(\d+)\.(\d+)-(\d+)\.(\d+)", src.split("|")[0])
    if not match:
        return pathlib.Path(re.sub(r":[\d.-]+$", "", src.split("|")[0])).name or "-", "?"
    path, first, start, last, end = match[1], *(int(x) for x in match.groups()[1:])
    file = pathlib.Path(path)
    if not file.is_file():
        found = [f for f in ROOT.rglob(file.name) if f.is_file()]
        if len(found) != 1:
            return file.name, "?"
        file = found[0]
    lines = file.read_text().splitlines()[first - 1 : last]
    lines[-1] = lines[-1][: end - 1]
    lines[0] = lines[0][start - 1 :]
    return file.name, " ".join(" ".join(re.sub(r"//.*", "", line) for line in lines).split())


def label(line: str, word: str) -> str:
    """Return the name of a cell from its line; "-" if it has none.  sby changes the names that assertpmux gives, so take only their number."""
    name = re.search(r"# (\S+)$", line)
    name = (name[1] if name else word).lstrip("\\")
    number = re.search(r"assertpmux\W?_?cc\D\d+\Drun\D(\d+)$", name)
    return f"assertpmux_{number[1]}" if number else name if not name.startswith("$") else "-"


def constraints(path: str) -> collections.Counter:
    found, src, init, cell = collections.Counter(), "", None, None
    with open(path) as design:
        for line in design:
            word = line.split()
            if not word:
                continue
            if word[0] == "attribute":
                if word[1] == "\\src":
                    src = line.split('"', 1)[1].rsplit('"', 1)[0]
                elif word[1] == "\\init":
                    init = word[2]
                continue
            if word[0] == "wire" and init is not None:
                name = word[-1].lstrip("\\")
                name = re.sub(r"\d+", "N", name) if name.startswith("$") else name
                found[f"{text(src)[0]} ||| {name} ||| initial value {init}"] += 1
            if word[0] == "cell":
                cell = None
                name = label(line, word[2])
                if word[1] in CELLS:
                    found[" ||| ".join((text(src)[0], name, text(src)[1]))] += 1
                elif word[1] == "$check":
                    cell = " ||| ".join((text(src)[0], name, text(src)[1]))
            if cell and word[0] == "parameter" and word[1] == "\\FLAVOR" and "assert" not in line and "cover" not in line:
                found[cell] += 1
            if word[0] in ("wire", "cell", "module"):
                src, init = "", None
    return found


def main() -> None:
    found = constraints(sys.argv[1])
    design = sys.argv[2]
    if "--print" in sys.argv:
        for item, count in sorted(found.items()):
            print("\n".join([f"{design} ||| {item} ||| "] * count))
        return
    want = collections.Counter()
    for line in pathlib.Path(sys.argv[3]).read_text().splitlines():
        part = line.split(" ||| ")
        if line and not line.startswith("#") and part[0] == design:
            if len(part) != 5 or not part[4].strip():
                sys.exit(f"assumptions.py: no reason in: {line}")
            want[" ||| ".join(part[1:4])] += 1
    for item in (found - want).elements():
        print(f"not listed: {item}")
    for item in (want - found).elements():
        print(f"listed but absent: {item}")
    if found != want:
        sys.exit(1)
    print(f"{design}: {sum(found.values())} constraints, all listed")


if __name__ == "__main__":
    main()
