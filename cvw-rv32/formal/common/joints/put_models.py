#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Put the models of bound checkers in the place of the RTL, in the same netlist.

Usage: put_models.py <netlist.json> <pairs.txt> <out.json>

A line of pairs.txt is: <instance> <checker> <output of the instance>=<signal of the checker>...
Each reader of the output gets the signal of the checker.  The claims of these checkers go away, because take_instance.py is for them, and so does every
cell that nothing uses after that.  same_but_models.py checks the result without this script.
"""

import sys

from netlist import Net

path, pairs, out = sys.argv[1:]
net = Net(path)
swap, inside = {}, []
with open(pairs, encoding="utf-8") as f:
    lines = [line.split() for line in f if line.strip() and not line.startswith("#")]
for instance, checker, *signals in lines:
    inside.append(f"{instance}.{checker}.")
    for signal in signals:
        port, name = signal.split("=")
        rtl, model = net.bits(f"{instance}.{port}"), net.bits(f"{instance}.{checker}.{name}")
        if len(rtl) != len(model):
            sys.exit(f"{instance} {signal}: {len(rtl)} and {len(model)} bits")
        for a, b in zip(rtl, model):
            if not isinstance(a, int) or swap.setdefault(a, b) != b:
                sys.exit(f"{instance} {signal}: a constant output, or one bit with two models")
if any(b in swap for b in swap.values()):
    sys.exit("a model gives a signal that another one replaces")
for c in net.checks():
    if c.startswith(tuple(inside)):
        del net.cells[c]
for c in net.cells.values():
    for pin, bits in c["connections"].items():
        if c["port_directions"][pin] == "input":
            c["connections"][pin] = [swap.get(b, b) for b in bits]
for p in net.ports.values():
    if p["direction"] == "output":
        p["bits"] = [swap.get(b, b) for b in p["bits"]]
ends = net.checks() + [d[0] for p in net.ports.values() if p["direction"] == "output" for b in p["bits"] if (d := net.driver.get(b))]
cells, _ = net.cone(ends)
gone = len(net.cells) - len(cells)
net.module["cells"] = {n: c for n, c in net.cells.items() if n in cells}
known = {b for n in cells for b in net.pins(n, "output")} | {b for p in net.ports.values() if p["direction"] == "input" for b in p["bits"]}
net.module["netnames"] = {n: w for n, w in net.wires.items() if known.issuperset(b for b in w["bits"] if isinstance(b, int))}
net.write(out)
print(f"PUT {len(inside)} models, {len(swap)} bits; {len(cells)} cells stay, {gone} go")
