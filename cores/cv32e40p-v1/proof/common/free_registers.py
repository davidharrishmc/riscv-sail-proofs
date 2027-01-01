#!/usr/bin/env python3
# Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Check that a comparison with Sail begins in any state: nothing gives a register of Sail a value before the step.

Usage: free_registers.py <netlist.json> <wallyspec.sv> [--constant <register>...]

The Sail export declares the register X before the step as in_X in sail_toplevel, and has modules that give some of them their initial values.  If one of
these stays, the claims hold only for this value, and the netlist shows it as a constant, not as a start value.  The netlist is the one just after
setundef, before any optimization.  Each bit of each in_X that wallyspec.sv declares must come from an $anyseq cell there, and no two bits from the same one.
The netlist is sail_toplevel, or has instances of it, which are always called sail_globals; then this is checked in each one.  A register after --constant
has to be a constant or the output of its own module sail_setup_reg_X, which has no input.
"""

import argparse
import json
import re
import sys

ap = argparse.ArgumentParser()
ap.add_argument("netlist")
ap.add_argument("export")
ap.add_argument("--constant", nargs="*", default=[])
args = ap.parse_args()

with open(args.export, encoding="utf-8") as f:
    text = f.read()
start = text.index("\nmodule sail_toplevel(")
top = text[start : text.index("\nendmodule", start)]
names = re.findall(r"(?m)^ +\S[^;()=]* in_(\w+)(?: \[[\d:]+\])?;$", top)
if missed := set(re.findall(r"\bin_(\w+)", top)) - set(names):
    sys.exit(f"{args.export}: no declaration found for {', '.join(sorted(missed))}")
with open(args.netlist, encoding="utf-8") as f:
    modules = json.load(f)["modules"]
if len(modules) != 1:
    sys.exit(f"{args.netlist}: {len(modules)} modules in place of one")
module = next(iter(modules.values()))
free = {bit for cell in module["cells"].values() if cell["type"] == "$anyseq" for bit in cell["connections"]["Y"]}
instances = [(c["type"], b) for c in module["cells"].values() for pin, bits in c["connections"].items() if c["port_directions"][pin] == "output" for b in bits]
copy = {y: a for cell in module["cells"].values() if cell["type"] == "$buf" for y, a in zip(cell["connections"]["Y"], cell["connections"]["A"])}


def source(bit):
    while bit in copy:
        bit = copy[bit]
    return bit


copies = {}  # scope -> register -> bits.  An array can have one signal for each element
for name, net in module["netnames"].items():
    if match := re.match(r"((?:.*\.)?sail_globals\.|)in_(\w+)(\[|$)", name):
        copies.setdefault(match[1], {}).setdefault(match[2], []).extend(map(source, net["bits"]))
if len(copies) > 1:
    copies.pop("", None)  # the signals of a wrapper
bad, constant = [], 0
for scope, signals in (copies or {"": {}}).items():
    bad += [f"{scope}{name} is not in the export" for name in sorted(set(signals) - set(names))]
    owner = {}
    for name in names:
        bits = signals.get(name)
        if not bits:
            bad.append(f"{scope}{name} is not in the netlist")
        elif name in args.constant:
            constant += 1
            setup = {bit for kind, bit in instances if re.fullmatch(rf"sail_setup_reg_{name}(\$.*)?", kind)}
            if any(isinstance(bit, int) and bit not in setup for bit in bits):
                bad.append(f"{scope}{name} does not come from its setup")
        elif fixed := [bit for bit in bits if not isinstance(bit, int)]:
            bad.append(f"{scope}{name} has {len(fixed)} constant bits of {len(bits)}")
        elif driven := [bit for bit in bits if bit not in free]:
            bad.append(f"{scope}{name}: {len(driven)} bits come from other logic")
        elif shared := {owner[bit] for bit in bits if bit in owner} | ({name} if len(set(bits)) < len(bits) else set()):
            bad.append(f"{scope}{name} shares bits with {', '.join(sorted(shared))}")
        for bit in bits or []:
            if isinstance(bit, int):
                owner[bit] = name
print("\n".join(f"{args.netlist}: {line}" for line in bad), end="\n" if bad else "")
count = max(len(copies), 1)
print(f"{args.netlist}: {len(names)} registers in {count} copies of Sail, {count * len(names) - constant} must be arbitrary, {len(bad)} faults")
sys.exit(bool(bad))
