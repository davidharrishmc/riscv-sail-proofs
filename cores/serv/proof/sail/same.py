#!/usr/bin/env python3
# Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Check that wrap.py made the same text from two exports.

Usage: same.py <spec.sv> <spec.sv>

Modules that give a register or constant the value of the configuration, and that nothing uses, are left out: wrap.py has put the
constants that are used into the text, and the registers are arbitrary.
Sail numbers the names that it makes up (zE1375), and the numbers can differ.  So each text gets the numbers 0, 1, 2... in the order in which the names appear first.
"""

import difflib
import pathlib
import re
import sys


def used(path: str) -> list[str]:
    """Return the lines of the file without the unused sail_setup modules."""
    text = pathlib.Path(path).read_text()
    for name in re.findall(r"(?m)^module (sail_setup_\w+)", text):
        if len(re.findall(rf"\b{name}\b", text)) == 1:
            text = re.sub(rf"(?ms)^module {name}\b.*?^endmodule[^\n]*\n", "", text)
    numbers: dict[str, int] = {}
    text = re.sub(r"(?<=zE)\d+", lambda found: str(numbers.setdefault(found[0], len(numbers))), text)
    return text.splitlines()


first, second = used(sys.argv[1]), used(sys.argv[2])
if len(first) < 100:
    sys.exit("same.py: there is nothing to compare")
if first != second:
    print("\n".join(list(difflib.unified_diff(first, second, lineterm="", n=0))[:40]))
    sys.exit("same.py: the exports differ")
print(f"same.py: {len(first)} lines are the same")
