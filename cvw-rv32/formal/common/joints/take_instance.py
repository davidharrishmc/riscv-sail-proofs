#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Take one instance with its bound checker out of the netlist of a complete design.

Usage: take_instance.py <netlist.json> <instance> <checker> <out.json> <input port>...

The checker is an instance inside the instance (bind).  The result has the claims and assumptions of the checker and every cell that they depend on, now or
earlier.  It ends at the input ports of the instance, which become ports with any value in every cycle.  Everything has the parameters, widths and constants
that the design gave it.  An input that is not named only brings more of the design with it, and to cut is always safe for a claim.
What the RTL has as a value at the start (an initial value, the contents of a memory) is taken away and listed.  The checker keeps its own.
"""

import sys

from netlist import Net, flavor

path, instance, checker, out, *inputs = sys.argv[1:]
net = Net(path)
inside = f"{instance}.{checker}."
claims = [c for c in net.checks() if c.startswith(inside)]
count = {}
for c in claims:
    count[flavor(net.cells[c])] = count.get(flavor(net.cells[c]), 0) + 1
if not count.get("assert"):
    sys.exit(f"{instance}: no claim in {checker}")
ports, taken = {}, set()
for name in inputs:
    bits = net.bits(f"{instance}.{name}")
    if fixed := "".join(b if isinstance(b, str) else "-" for b in reversed(bits)).strip("-"):
        print(f"CONSTANT {instance}.{name}: {fixed}")
    new = [b for b in dict.fromkeys(bits) if isinstance(b, int) and b not in taken]
    taken |= set(new)
    if new:
        ports[name] = {"direction": "input", "bits": new}
cells, used = net.cone(claims, taken)
for name, p in net.ports.items():
    if p["direction"] == "input" and (bits := [b for b in p["bits"] if b in used and b not in taken]):
        ports[f"top_{name}"] = {"direction": "input", "bits": bits}
        taken |= set(bits)
        print(f"ALSO an input of the whole design: {name}")
driven = {b for c in cells for b in net.pins(c, "output")}
if taken & driven:
    sys.exit(f"{instance}: an input comes out of the cone of the claims")
if loose := {b for c in cells for b in net.pins(c, "input") if isinstance(b, int)} - driven - taken:
    sys.exit(f"{instance}: {len(loose)} bits without a driver")
known, wires, dropped = driven | taken, {}, []
for name, w in net.wires.items():
    if known.issuperset(b for b in w["bits"] if isinstance(b, int)):
        w = {**w, "attributes": dict(w["attributes"])}
        if "init" in w["attributes"] and not name.startswith(inside):
            dropped.append(f"{name} = {w['attributes'].pop('init')[:20]}")
        wires[name] = w
    elif "init" in w["attributes"] and driven & set(w["bits"]):
        sys.exit(f"{name}: only a part of this register is in the cone")
kept, kinds, memories = {}, {}, []
for c in net.cells:
    if c in cells:
        cell = net.cells[c]
        kinds[cell["type"]] = kinds.get(cell["type"], 0) + 1
        if cell["type"].startswith("$meminit"):
            dropped.append(f"memory {net.memory(c)}, contents of {c}")
            continue
        if cell["type"] in ("$mem", "$mem_v2"):
            memories.append(f"{int(cell['parameters']['SIZE'], 2)} x {int(cell['parameters']['WIDTH'], 2)}")
            if set(cell["parameters"].get("INIT", "x")) != {"x"}:
                dropped.append(f"memory {c}, {len(cell['parameters']['INIT'])} bits")
                cell = {**cell, "parameters": {**cell["parameters"], "INIT": "x"}}
        kept[c] = cell
for name in sorted({net.memory(c) for c in kept} - {None}):
    memories.append(f"{net.memories[name]['size']} x {net.memories[name]['width']}")
net.module["ports"], net.module["cells"], net.module["netnames"] = ports, kept, wires
net.write(out, "taken")
for d in dropped:
    print(f"START VALUE taken away: {d}")
print(f"TAKEN {instance}: {len(kept)} cells, memories {memories or 'none'}, {count}, {sum(len(p['bits']) for p in ports.values())} free input bits")
