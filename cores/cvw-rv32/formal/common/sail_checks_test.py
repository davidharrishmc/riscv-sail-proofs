#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Planted test of sail_versions.py: give each output of a good export, one after the other, an earlier version, and expect a fault each time.

Usage: sail_checks_test.py <repaired spec.sv> [number of outputs]
       sail_checks_test.py <repaired spec.sv> <planted.sv>      only write the first one that is no exception, to test the repair with that name, last
This is a test of the check and no part of a proof.
"""

import re
import sys

import sail_versions

with open(sys.argv[1], encoding="utf-8") as f:
    good = f.read()
write = sys.argv[2] if len(sys.argv) > 2 and not sys.argv[2].isdigit() else ""
limit = int(sys.argv[2]) if len(sys.argv) > 2 and not write else 40
found, _ = sail_versions.faults(good)
if [line for line in found if not line.startswith("KIND")]:
    sys.exit(f"sail_checks_test.py: the export has faults: {found[0]}")
modules, planted, missed = sail_versions.read(good), 0, 0
used, todo = set(), ["sail_toplevel"]
while todo:
    name = todo.pop()
    if name not in used:
        used.add(name)
        modules[name].parse(modules)
        todo += [callee for callee, _ in modules[name].calls]
for name in sorted(used - {"sail_toplevel"}):
    m = modules[name]
    for output in (p for p, out in m.ports if out and sail_versions.VERSION.match(p) and not p.startswith(sail_versions.KIND)):
        base = sail_versions.VERSION.match(output)[1]
        older = [v for left, right in m.assigns if left == output for v in re.findall(rf"\b{base}_\d+\b", right) if v not in (output, f"{base}_0")]
        if not older or planted >= limit:
            continue
        head = re.search(rf"(?s)\nmodule {name}\s*(?:#\s*\([^()]*\)\s*)?\((.*?)\n?\);(.*?)\nendmodule", good)
        # the caller gets the earlier version: the two names change places in the list of ports and in the declarations
        ports = re.sub(rf"\b{output}\b", older[0], head[1])
        body = re.sub(rf"(?m)^(\s*[^=;()]*?)\b{older[0]}\b(\s*(?:\[[^\]]*\])*;)", rf"\g<1>{output}\g<2>", head[2], count=1)
        text = good[: head.start(1)] + ports + good[head.end(1) : head.start(2)] + body + good[head.end(2) :]
        if write and not output.startswith(sail_versions.EXCEPTION):
            with open(write, "w", encoding="utf-8") as f:
                f.write(text)
            sys.exit(print(f"{name}: {older[0]} in place of {output}"))
        planted += 1
        if not any(line.startswith(("EARLY", "LOST")) and f" {name}:" in line for line in sail_versions.faults(text)[0]):
            missed += 1
            print(f"MISSED {name}: {older[0]} in place of {output}")
print(f"{planted} planted, {planted - missed} found")
sys.exit(1 if missed or not planted else 0)
