#!/usr/bin/env python3
"""count-lines.py: count the lines of Verilog or SystemVerilog files, without comments and blank lines
usage: count-lines.py <file>...

The table of cores uses it for the files that a proof reads."""
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
import re
import sys

STRING_OR_COMMENT = re.compile(r'"(?:\\.|[^"\\])*"|//[^\n]*|/\*.*?\*/', re.S)


def count(path):
    with open(path, encoding="utf-8", errors="replace") as file:
        text = file.read()
    # a comment leaves its line ends, and a string stays, because it can contain //
    text = STRING_OR_COMMENT.sub(lambda m: m[0] if m[0][0] == '"' else "\n" * m[0].count("\n"), text)
    return sum(1 for line in text.split("\n") if line.strip())


if len(sys.argv) < 2:
    sys.exit(__doc__)
total = 0
for name in sys.argv[1:]:
    lines = count(name)
    total += lines
    print(f"{lines:7} {name}")
print(f"{total:7} total")
