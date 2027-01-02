#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Check that a design with the models put in changes only at the rising edge of one clock.
Usage: one_edge.py <with models.json> <complete.json> <pairs.txt> <clock>

phases.py lets the inputs of an instance change only at the rising edge, and its checker compares the outputs only while the clock is low.  That is right if
  every register and memory of the netlist with models has this clock and its rising edge, and there is no latch
  no cell of it reads the clock as data; the clock may only go to an output of the design
  in the complete netlist, each instance has this clock
Then the inputs come from such registers and from inputs of the design, which change once in a cycle, and only the next rising edge reads the outputs.
same_but_models.py shows that the rest of the two netlists is the same.
"""

import sys

from netlist import Net

put, complete, pairs, name = sys.argv[1:]
net, old = Net(put), Net(complete)
clock = net.ports[name]["bits"]
bad, count = [], {}
with open(pairs, encoding="utf-8") as f:
    for instance in [line.split()[0] for line in f if line.strip() and not line.startswith("#")]:
        if old.bits(f"{instance}.clk") != old.ports[name]["bits"]:
            bad.append(f"{instance} has another clock")
for cell, c in net.cells.items():
    kind, par, pins = c["type"], c["parameters"], c["connections"]
    clocks = []
    if kind == "$dff":
        clocks = ["CLK"]
        if pins["CLK"] != clock or int(par["CLK_POLARITY"], 2) != 1:
            bad.append(f"{cell}: another clock, or the falling edge")
    elif kind == "$mem_v2":
        clocks = ["WR_CLK", "RD_CLK"]
        for pin, on, up in ("WR_CLK", "WR_CLK_ENABLE", "WR_CLK_POLARITY"), ("RD_CLK", "RD_CLK_ENABLE", "RD_CLK_POLARITY"):
            for k, bit in enumerate(pins[pin]):
                if par[on][::-1][k] == "1" and ([bit] != clock or par[up][::-1][k] != "1"):
                    bad.append(f"{cell} {pin}[{k}]: another clock, or the falling edge")
        if any(b == "0" for b, _ in zip(par["WR_CLK_ENABLE"][::-1], pins["WR_CLK"])):
            bad.append(f"{cell}: a write without a clock")
    elif "ff" in kind or "latch" in kind or kind.startswith("$mem") or kind == "$sr":
        bad.append(f"{cell}: {kind}")
    if clocks:
        count[kind] = count.get(kind, 0) + 1
    bad += [f"{cell}.{p} reads the clock" for p, bits in pins.items() if p not in clocks and c["port_directions"][p] == "input" and clock[0] in bits]
for b in bad[:10]:
    print(b)
print(f"{'FAIL' if bad else 'ONE EDGE'}: {count}, {len(bad)} faults")
sys.exit(bool(bad))
