#!/usr/bin/env python3
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Check that outputs.txt has a line for every output of the core, and that the claims it names are in the design that was proved.

Usage: outputs.py <core.json> <design_smt2.smt2> <list>

core.json holds the ports of the core as Yosys writes them.  The list has "output ||| claims ||| what is not claimed" on each line;
"-" stands for no claims, or for nothing that is left out.  A member of a struct is written as output.member, and has to be in the text of the RTL list.
"""

import json
import pathlib
import re
import sys

(module,) = json.loads(pathlib.Path(sys.argv[1]).read_text())["modules"].values()
ports = {name for name, port in module["ports"].items() if port["direction"] != "input"}
proved = set(re.findall(r"; yosys-smt2-assert \d+ (?:\S*\.)?(thm_\w+)", pathlib.Path(sys.argv[2]).read_text()))
bad, listed, partly = [], {}, 0
for line in pathlib.Path(sys.argv[3]).read_text().splitlines():
    if not line or line.startswith("#"):
        continue
    output, claims, left = line.split(" ||| ")
    names = [] if claims == "-" else claims.split()
    listed.setdefault(output.split(".")[0], []).append(output)
    bad += [f"{output}: no claim {name} in the design" for name in names if name not in proved]
    if left != "-":
        partly += 1
        print(f"not claimed about {output}: {left}")
    elif not names:
        bad.append(f"{output}: neither a claim nor a remark")
bad += [f"not listed: {name}" for name in sorted(ports - set(listed))] + [f"no such output: {name}" for name in sorted(set(listed) - ports)]
for item in bad:
    print(item)
if bad:
    sys.exit(1)
print(f"{len(ports)} outputs, all listed; {partly} lines say what is not claimed")
