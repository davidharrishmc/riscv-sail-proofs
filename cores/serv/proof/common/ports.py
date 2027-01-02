#!/usr/bin/env python3
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Check that ports.txt has a line for every input and output of a module, and that the claims and assumptions that it names do read that port.

Usage: ports.py <module.json> <design.il> <top> <instance> <name in the list> <list>

module.json holds the ports of the module as ports() of checks.sh writes them, design.il is the design that the solver reads.  It can also be JSON of Yosys.
The list has "design ||| port ||| in or out ||| claims and assumptions ||| what is not claimed" on each line; "-" stands for none, or for nothing that is left out.
A line without claims is a gap, and the run prints it.  A claim reads a port if its value depends on the bits of the port in the same cycle, or
through one register.  Together the named ones have to read every bit that is not constant.
"""

import json
import pathlib
import subprocess
import sys
import tempfile

ports_file, design, top, instance, name, list_file = sys.argv[1:]
(module,) = json.loads(pathlib.Path(ports_file).read_text())["modules"].values()
ports = {port: "in" if info["direction"] == "input" else "out" for port, info in module["ports"].items()}
with tempfile.TemporaryDirectory() as tmp:
    if not design.endswith(".json"):
        subprocess.run(["yosys", "-q", "-p", f"read_rtlil {design}; json -o {tmp}/flat.json"], check=True)
        design = f"{tmp}/flat.json"
    flat = json.loads(pathlib.Path(design).read_text())["modules"][top]
nets = {net: info["bits"] for net, info in flat["netnames"].items()}
driver, checks = {}, {}                                      # bit: the cell that drives it, as its inputs and whether it is a register.  name of a check: its cells
for label, cell in flat["cells"].items():
    if cell["type"] in ("$assert", "$assume"):
        checks.setdefault(label.split(".")[-1], []).append(cell)
    directions = cell["port_directions"]
    inputs = [bit for port, bits in cell["connections"].items() if directions[port] == "input" for bit in bits if isinstance(bit, int)]
    source = (label, inputs, "ff" in cell["type"])
    driver.update((bit, source) for port, bits in cell["connections"].items() if directions[port] == "output" for bit in bits if isinstance(bit, int))


def cone(check: str) -> set[int]:
    """Return the bits that a check depends on in the same cycle or through one register."""
    now = {bit for cell in checks[check] for bits in cell["connections"].values() for bit in bits if isinstance(bit, int)}
    seen: set[int] = set()
    for last in (False, True):                               # first back to the registers, then from their inputs
        todo, before, cells = list(now - seen), set(), set()
        seen |= now
        while todo:
            source = driver.get(todo.pop())
            if source is None or source[0] in cells:
                continue
            label, inputs, register = source
            cells.add(label)                                 # a cell counts as a whole: each output bit with every input bit
            if register:
                before.update(inputs if not last else ())
                continue
            todo += [bit for bit in inputs if bit not in seen]
            seen.update(inputs)
        now = before
    return seen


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
    names = [] if claims == "-" else claims.split()
    unknown = [check for check in names if check not in checks]
    bad += [f"{port}: no claim or assumption {check} in the design" for check in unknown]
    if unknown:
        continue
    bits = {bit for bit in nets[f"{instance}.{port}"] if isinstance(bit, int)}
    read = set()
    for check in names:
        found = cone(check) & bits
        if bits and not found:
            bad.append(f"{port}: {check} does not read it")
        read |= found
    if names and bits - read:
        bad.append(f"{port}: nothing named here reads {len(bits - read)} of its bits")
    if left != "-":
        print(f"{'GAP' if not names else 'not claimed about'} {port}: {left}")
        gaps += not names
    elif not names:
        bad.append(f"{port}: neither a claim nor a remark")
bad += [f"not listed: {port}" for port in sorted(set(ports) - listed)]
if bad:
    sys.exit("ports.py: " + "; ".join(bad))
print(f"{name}: {len(ports)} ports, all listed; {gaps} without a claim or an assumption")
