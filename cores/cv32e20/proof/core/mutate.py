#!/usr/bin/env python3
# Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Break one place in a copy of the RTL.  Origin: cv32e40p-v1/proof/core/mutate.py, unchanged.

Usage: mutate.py <mutants.txt> <name> <rtl copy>     or     mutate.py <mutants.txt> --list

A line of mutants.txt is  name ||| file ||| guide ||| occurrence/of ||| old text ||| new text.
The old text must occur exactly "of" times in the file; the given occurrence is replaced.
"""

import os
import sys


def main() -> None:
    rows = [[f.strip() for f in line.rstrip("\n").split("|||")] for line in open(sys.argv[1]) if line.strip() and not line.startswith("#")]
    if sys.argv[2] == "--list":
        for row in rows:
            print(row[0], row[2])
        return
    row = next(r for r in rows if r[0] == sys.argv[2])
    path = os.path.join(sys.argv[3], row[1])
    if os.path.islink(path) or os.path.islink(sys.argv[3]):
        sys.exit("mutate.py: the RTL copy is a link")
    text = open(path).read()
    which, total = (int(x) for x in row[3].split("/"))
    if text.count(row[4]) != total:
        sys.exit(f"mutate.py: {row[0]}: the text occurs {text.count(row[4])} times, not {total}")
    parts = text.split(row[4])
    text = row[4].join(parts[:which]) + row[5] + row[4].join(parts[which:])
    open(path, "w").write(text)


main()
