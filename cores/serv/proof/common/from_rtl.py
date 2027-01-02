#!/usr/bin/env python3
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Check that from_rtl.txt lists every signal inside the RTL that the specification machine takes, instead of computing the value.

Usage: from_rtl.py <serv_refine.sv> <list>

These are the names dut.* of the file outside of its assertions.  An assertion may read any signal: it then says something about it.
The list has "signal ||| what the specification takes ||| what would show that it is wrong" on each line.
"""

import pathlib
import re
import sys

text = re.sub(r"//[^\n]*", "", pathlib.Path(sys.argv[1]).read_text())
while match := re.search(r"\bassert\s*\(", text):              # cut out each assertion, with the brackets that belong to it
    end, depth = match.end(), 1
    while depth:
        depth += {"(": 1, ")": -1}.get(text[end], 0)
        end += 1
    text = text[: match.start()] + text[end:]
found = set(re.findall(r"\bdut\.[A-Za-z_][\w.]*", text))
listed = set()
for line in pathlib.Path(sys.argv[2]).read_text().splitlines():
    if line and not line.startswith("#"):
        fields = line.split(" ||| ")
        if len(fields) != 3 or not all(field.strip() for field in fields) or fields[0] in listed:
            sys.exit(f"from_rtl.py: malformed or double: {line}")
        listed.add(fields[0])
problems = [f"not listed: {name}" for name in sorted(found - listed)] + [f"listed but not used: {name}" for name in sorted(listed - found)]
if problems or not found:
    sys.exit("from_rtl.py: " + "; ".join(problems or ["nothing found"]))
print(f"from_rtl.py: the specification takes {len(found)} signals from the RTL, all listed")
