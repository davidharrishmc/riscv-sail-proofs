#!/usr/bin/env python3
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Check that ports.txt has a line for every input and output of a module, and that each claim and assumption that it names reads every bit of that port.

Usage: ports.py <module.json> <ties.json> <top> <instance> <name in the list> <list>

module.json holds the ports of the module as ports() of checks.sh writes them.  ties.json is the design before any optimisation, as build.sh writes it: there an
output that the RTL ties to a constant is still a wire, and so is each bit that a claim compares with a constant.
The list has "design ||| port ||| in or out ||| claims and assumptions ||| what is not claimed" on each line; "-" stands for none, or for nothing that is left out.
A line without claims is a gap, and the run prints it.  A claim reads a bit if its value depends on it in the same cycle, or through one register.
This follows single bits through wires, registers, multiplexers and bitwise logic, and through sums and differences, where a bit depends on those below it too.
Any other cell, such as a shift, counts as a whole.
"name[7:0]" in the list means that the claim reads only these bits.  Together the named ones have to read every bit.
"""

import functools
import json
import pathlib
import re
import sys

ports_file, design, top, instance, name, list_file = sys.argv[1:]
(module,) = json.loads(pathlib.Path(ports_file).read_text())["modules"].values()
ports = {port: "in" if info["direction"] == "input" else "out" for port, info in module["ports"].items()}
flat = json.loads(pathlib.Path(design).read_text())["modules"][top]
nets = {net: info["bits"] for net, info in flat["netnames"].items()}
BITWISE = {"$buf": "A", "$not": "A", "$and": "AB", "$or": "AB", "$xor": "AB", "$mux": "AB", "$bwmux": "ABS", "$dff": "D"}
driver, checks = {}, {}                                      # bit: the bits that it depends on, and whether through a register.  name of a check: its inputs
for label, cell in flat["cells"].items():
    wires, directions = cell["connections"], cell["port_directions"]
    inputs = [bit for port, bits in wires.items() if directions[port] == "input" for bit in bits]
    if cell["type"] == "$check":
        checks.setdefault(label.split(".")[-1], []).extend(inputs)
        continue
    register = "ff" in cell["type"]
    for port, bits in wires.items():
        for position, bit in enumerate(bits if directions[port] == "output" else ()):
            sources = inputs
            if cell["type"] in BITWISE:
                sources = [wires[side][min(position, len(wires[side]) - 1)] for side in BITWISE[cell["type"]]] + (wires["S"] if cell["type"] == "$mux" else [])
            elif cell["type"] == "$pmux":                     # B holds one choice after the other, each as wide as A
                sources = [wires["A"][position], *wires["B"][position :: len(bits)], *wires["S"]]
            elif cell["type"] in ("$add", "$sub"):
                sources = wires["A"][: position + 1] + wires["B"][: position + 1]
            driver[bit] = (sources, register, cell["type"])
outputs = {bit for port, direction in ports.items() if direction == "out" for bit in nets[f"{instance}.{port}"]}


def source(bit: int) -> int:
    """Return where the wire of a bit comes from."""
    while bit not in outputs and bit in driver and driver[bit][2] == "$buf" and isinstance(driver[bit][0][0], int):
        (bit,) = driver[bit][0]
    return bit


@functools.cache
def cone(check: str) -> set[int]:
    """Return the bits that a check depends on in the same cycle or through one register.  It ends at the outputs of the module."""
    seen: dict[int, int] = {}                                # bit: how many registers may still come
    todo = [(bit, 1) for bit in checks[check]]
    while todo:
        bit, left = todo.pop()
        if isinstance(bit, str) or seen.get(bit, -1) >= left:
            continue
        seen[bit] = left
        sources, register, _ = driver.get(bit, ([], False, ""))
        if bit not in outputs and left >= register:
            todo += [(other, left - register) for other in sources]
    return set(seen)


bad, listed, gaps = [], set(), 0
for line in pathlib.Path(list_file).read_text().splitlines():
    if not line or line.startswith("#") or line.split(" ||| ")[0] != name:
        continue
    _, port, direction, claims, left = line.split(" ||| ")
    listed.add(port)
    if port not in ports:
        bad.append(f"no such port: {port}")
        continue
    if direction != ports[port]:
        bad.append(f"{port} is not an {direction}put")
    bits = [source(bit) if direction == "in" else bit for bit in nets[f"{instance}.{port}"]]
    unread = set(range(len(bits)))
    for claim in [] if claims == "-" else claims.split():
        check, high, low = re.fullmatch(r"(\w+)(?:\[(\d+):(\d+)\])?", claim).groups()
        if check not in checks:
            bad.append(f"{port}: no claim or assumption {check} in the design")
            continue
        found = cone(check)
        read = {position for position, bit in enumerate(bits) if bit in found}
        wanted = set(range(int(low), int(high) + 1)) if high else set(range(len(bits)))
        if missing := sorted(wanted - read):
            bad.append(f"{port}: {check} does not read " + ("it" if len(missing) == len(bits) else f"its bits {', '.join(map(str, missing))}"))
        unread -= wanted & read
    if claims != "-" and unread:
        bad.append(f"{port}: nothing named here reads its bits {', '.join(map(str, sorted(unread)))}")
    if left != "-":
        print(f"{'GAP' if claims == '-' else 'not claimed about'} {port}: {left}")
        gaps += claims == "-"
    elif claims == "-":
        bad.append(f"{port}: neither a claim nor a remark")
bad += [f"not listed: {port}" for port in sorted(set(ports) - listed)]
if bad:
    sys.exit("ports.py: " + "; ".join(bad))
print(f"{name}: {len(ports)} ports, all listed; {gaps} without a claim or an assumption")
