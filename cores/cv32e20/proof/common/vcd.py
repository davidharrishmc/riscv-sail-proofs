#!/usr/bin/env python3
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
# Origin: cv32e40p-v1/proof/tools, unchanged except this line.
"""Print signals of a yosys-smtbmc trace, one line for each signal and one column for each step.

Usage: vcd.py <file.vcd> <regex>...     names are matched without the top module
"""

import re
import sys


def main() -> None:
    names, values, scope, time, steps = {}, {}, [], 0, []
    current = {}
    with open(sys.argv[1]) as file:
        for line in file:
            word = line.split()
            if not word:
                continue
            if word[0] == "$scope":
                scope.append(word[2])
            elif word[0] == "$upscope":
                scope.pop()
            elif word[0] == "$var":
                names.setdefault(word[3], []).append(".".join(scope[1:] + [word[4]]))
            elif word[0][0] == "#":
                if current is not None:
                    steps.append((time, dict(current)))
                time = int(word[0][1:])
            elif word[0][0] == "b":
                current[word[1]] = word[0][1:]
            elif word[0][0] in "01xz" and len(word) == 1:
                current[word[0][1:]] = word[0][0]
    steps.append((time, dict(current)))
    steps = [state for t, state in steps if t % 10 == 0][1:-1]
    values = {name: code for code, all_names in names.items() for name in all_names}
    fields = [("Load", 1), ("Store", 1), ("Csr", 1), ("Branch", 1), ("Taken", 1), ("MulDiv", 1), ("RdWrite", 1), ("Cross", 1), ("CsrWrite", 1), ("Status", 1), ("Rd", 5), ("F3", 3),
              ("CsrAdr", 12), ("Val", 32), ("Adr", 32), ("W0", 32), ("W1", 32), ("Rs1", 32), ("Rs2", 32), ("CsrNew", 32), ("Strb", 8), ("Data", 64)]
    for record in "EW":  # the fields of the records of cv_refine.sv
        if record in values:
            position = 0
            for field, width in fields:
                for state in steps:
                    whole = state.get(values[record], "x").rjust(sum(w for _, w in fields), "0")
                    state[record + "." + field] = whole[position : position + width]
                values[record + "." + field] = record + "." + field
                position += width
    for pattern in sys.argv[2:]:
        for name in sorted(values):
            if re.search(pattern, name) and not name.startswith("$"):
                row = []
                for state in steps:
                    bits = state.get(values[name], "x")
                    row.append(bits if len(bits) == 1 or "x" in bits else format(int(bits, 2), "x"))
                if any(x != "0" for x in row):
                    print(f"{name:60s} " + " ".join(f"{x:>8s}" for x in row))


main()
