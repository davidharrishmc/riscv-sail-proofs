#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Check that two netlists of one design are equal except for the listed instances, whose outputs come from the models in the second one.

Usage: same_but_models.py <complete.json> <with models.json> <pairs.txt>

It walks both netlists backwards from the outputs and claims of the design at the same time.  Each pair of cells must have the same type, parameters, name and
widths.  Where the first one arrives at a replaced output, the second one must be at that bit of the model, and the walk goes on in the model on both sides.
So the inputs of the model are the signals of the design that the instance has.  Every output of the design, every claim and every start value is compared.
"""

import sys

from netlist import Net, flavor

one, two = Net(sys.argv[1]), Net(sys.argv[2])
swap, inside, used = {}, [], set()
with open(sys.argv[3], encoding="utf-8") as f:
    lines = [line.split() for line in f if line.strip() and not line.startswith("#")]


def differ(text):
    sys.exit(f"DIFFERENT: {text}")


for number, (instance, checker, *signals) in enumerate(lines):
    inside.append(f"{instance}.{checker}.")
    for signal in signals:
        port, name = signal.split("=")
        old, new = one.bits(f"{instance}.{port}"), one.bits(f"{instance}.{checker}.{name}")
        if len(old) != len(new):
            differ(f"{instance} {signal}: {len(old)} and {len(new)} bits")
        for a, b in zip(old, new):
            swap[a] = (b, number)
partner, back, todo, cells, inputs, compared = {}, {}, [], {}, {}, set()


def pair(a, b, where):
    if a in swap:
        used.add(swap[a][1])
        a = swap[a][0]
    if not isinstance(a, int) or not isinstance(b, int):
        if a != b:
            differ(f"{where}: {a} and {b}")
    elif partner.setdefault(a, b) != b or back.setdefault(b, a) != a:
        differ(f"{where}: one signal in one netlist, two in the other")
    else:
        da, db = one.driver.get(a), two.driver.get(b)
        if da is None or db is None:
            if da is not db or a not in inputs or inputs[a] != b:
                differ(f"{where}: not the same input of the design, or no driver")
        elif da[1:] != db[1:]:
            differ(f"{where}: other drivers {da} and {db}")
        else:
            both(da[0], db[0])


def both(a, b):
    if a in cells:
        if cells[a] != b:
            differ(f"{a} stands for {cells[a]} and {b}")
        return
    cells[a] = b
    todo.append((a, b))


def compare(a, b):
    ca, cb = one.cells[a], two.cells[b]
    if (memory := one.memory(a)) and a == b and memory not in compared:
        compared.add(memory)
        fills = one.fills.get(memory, [])
        if one.memories[memory] != two.memories.get(memory) or sorted(fills) != sorted(two.fills.get(memory, [])):
            differ(f"memory {memory}")
        for c in fills:
            both(c, c)
    if a != b or any(ca[k] != cb[k] for k in ("type", "parameters", "port_directions")) or ca["connections"].keys() != cb["connections"].keys():
        differ(f"cells {a} and {b}")
    for pin, bits in ca["connections"].items():
        other = cb["connections"][pin]
        if len(bits) != len(other):
            differ(f"{a}.{pin}: {len(bits)} and {len(other)} bits")
        if ca["port_directions"][pin] == "input":
            for i, (x, y) in enumerate(zip(bits, other)):
                pair(x, y, f"{a}.{pin}[{i}]")


if one.ports.keys() != two.ports.keys():
    differ("the ports of the design")
for name, p in one.ports.items():
    q = two.ports[name]
    if p["direction"] != q["direction"] or len(p["bits"]) != len(q["bits"]):
        differ(f"port {name}")
    if p["direction"] == "input":
        inputs.update(zip(p["bits"], q["bits"]))
for name, p in one.ports.items():
    if p["direction"] == "output":
        for i, (x, y) in enumerate(zip(p["bits"], two.ports[name]["bits"])):
            pair(x, y, f"output {name}[{i}]")
claims = [c for c in one.checks() if not c.startswith(tuple(inside))]
if sorted(claims) != sorted(two.checks()):
    differ("the claims of the design")
for c in claims:
    both(c, c)
while todo:
    compare(*todo.pop())


def starts(net, chosen):
    """the start value of each bit that a cell of the comparison drives"""
    bits = {b for c in chosen for b in net.pins(c, "output")}
    found = {}
    for w in net.wires.values():
        if "init" in w["attributes"]:
            for b, v in zip(w["bits"], w["attributes"]["init"][::-1]):
                if b in bits and v != "x":
                    found[b] = v
    return found


first, second = starts(one, cells.keys()), starts(two, cells.values())
if {partner[b]: v for b, v in first.items() if b in partner} != {b: v for b, v in second.items() if b in back}:
    differ("a start value")
if extra := set(two.cells) - set(cells.values()):
    differ(f"{len(extra)} cells only in the second netlist, for example {sorted(extra)[0]}")
if len(used) != len(lines):
    differ(f"only {len(used)} of {len(lines)} replaced outputs are used")
kinds = {}
for c in claims:
    kinds[flavor(one.cells[c])] = kinds.get(flavor(one.cells[c]), 0) + 1
print(
    f"SAME: {len(cells)} cells and {len(partner)} signals are equal, {len(lines)} instances replaced, claims of the design {kinds or 'none'}, {len(set(one.cells) - set(cells))} cells only in the first netlist"
)
