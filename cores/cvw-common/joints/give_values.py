#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Connect the free values of a model to the signals that a checker names for them, so that the checker needs no assumption.

Usage: give_values.py <netlist.json> <pairs.txt> <out.json>
A line of pairs.txt is: <instance> <checker> ...

A model may answer any value in some places, and its registers may start with any value.  To show that the model can do what the RTL does, one choice of these
values is enough.  The checker holds the model as the instance model, and names the choice: a signal give_X of the checker is the value for model.X.
  X comes from an anyseq cell     it has the value of give_X in every cycle
  X is a register                 it has the value of give_X in the first cycle, and after that what the model puts into it
Everything else stops the script: a register with a value at the start, a constant, logic.  So it can only choose where the model is free.
"""

import sys
from collections import defaultdict

from netlist import Net

path, pairs, out = sys.argv[1:]
net = Net(path)
new = max(max(b for w in net.wires.values() for b in w["bits"] if isinstance(b, int)), max(net.driver)) + 1
named = defaultdict(list)
for name, w in net.wires.items():
    for b in w["bits"]:
        named[b].append(name)
clocked = ("$dff", "$dffe", "$sdff", "$sdffe", "$adff", "$adffe")
# a register whose bits have no value at the start
started = {b: v for w in net.wires.values() if "init" in w["attributes"] for b, v in zip(w["bits"], reversed(w["attributes"]["init"])) if v != "x"}


def cell(kind, parameters, inputs, outputs):
    return {
        "hide_name": 0,
        "type": kind,
        "parameters": parameters,
        "attributes": {},
        "port_directions": dict.fromkeys(inputs, "input") | dict.fromkeys(outputs, "output"),
        "connections": {**inputs, **outputs},
    }


count = {"anyseq": 0, "start": 0}
for line in open(pairs, encoding="utf-8"):
    instance, checker = line.split()[:2]
    inside = f"{instance}.{checker}."
    found = [w for w in net.wires if w.startswith(inside + "give_") and "." not in w[len(inside) :]]
    if not found:
        sys.exit(f"{instance}: {checker} has no signal give_...")
    for wire in found:
        target = f"{inside}model.{wire[len(inside) + 5 :]}"
        if len(net.bits(target)) != len(net.bits(wire)):
            sys.exit(f"{wire} and {target} have different widths")
        for i, (bit, value) in enumerate(zip(net.bits(target), net.bits(wire))):
            drive = net.driver.get(bit) if isinstance(bit, int) else None
            if not drive:
                sys.exit(f"{target}[{i}] is not free: {'a constant' if isinstance(bit, str) else 'an input'}")
            c = net.cells[drive[0]]
            if others := [w for w in named[bit] if not w.startswith(inside)]:
                sys.exit(f"{target}[{i}] is also {others[0]}, which is not of the checker")
            if c["type"] == "$anyseq":
                c["connections"][drive[1]][drive[2]] = new
                net.cells[f"{target}.given{i}"] = cell("$pos", {"A_SIGNED": "0", "A_WIDTH": f"{1:032b}", "Y_WIDTH": f"{1:032b}"}, {"A": [value]}, {"Y": [bit]})
                count["anyseq"] += 1
                new += 1
            elif c["type"] in clocked and drive[1] == "Q" and bit not in started:
                q, first, clock = new, new + 1, c["connections"]["CLK"]
                new += 2
                c["connections"]["Q"][drive[2]] = q
                polarity = c["parameters"]["CLK_POLARITY"]
                net.cells[f"{target}.first{i}"] = cell("$dff", {"CLK_POLARITY": polarity, "WIDTH": f"{1:032b}"}, {"CLK": clock, "D": ["0"]}, {"Q": [first]})
                net.wires[f"{target}.isfirst{i}"] = {"hide_name": 0, "bits": [first], "attributes": {"init": "1"}}
                net.cells[f"{target}.given{i}"] = cell("$mux", {"WIDTH": f"{1:032b}"}, {"A": [q], "B": [value], "S": [first]}, {"Y": [bit]})
                count["start"] += 1
            else:
                sys.exit(f"{target}[{i}] is not free: {drive[0]} is {c['type']}{', with a value at the start' if bit in started else ''}")
net.write(out)
print(f"GIVEN {count['anyseq']} bits of free signals and {count['start']} bits of start values")
