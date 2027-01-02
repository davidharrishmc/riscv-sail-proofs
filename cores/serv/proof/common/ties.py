#!/usr/bin/env python3
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""List every input of an instance that a property file ties to a constant or leaves open, and check the result against a list.

Usage: ties.py <design.json> <top> <name> <list> [<instance>=<module.json>]... [--print]

design.json holds the property file as "json -o design.json <top>" writes it before flatten and before undriven bits become free.
slang inlines the instances that the property file looks into.  For those, module.json is the module elaborated by itself, which
gives the ports.  Only instances in the top module are looked at: a tie inside the RTL belongs to the RTL.  An open input is
arbitrary in the proofs, because every build runs setundef -anyseq, but it is listed too.
The list has "design ||| instance.port ||| value ||| reason" on each line.
"""

import json
import pathlib
import sys


def load(path: str) -> dict:
    return json.loads(pathlib.Path(path).read_text())["modules"]


def main() -> None:
    pairs = dict(word.split("=", 1) for word in sys.argv[5:] if "=" in word)
    top, name = load(sys.argv[1])[sys.argv[2]], sys.argv[3]
    through = {}                                             # Yosys can put a $buf between a constant or an input and the port
    driven = {bit for port in top["ports"].values() if port["direction"] != "output" for bit in port["bits"]}
    inputs = {}
    for label, cell in top["cells"].items():
        for port, bits in cell["connections"].items():
            if cell["type"] == "$buf":
                if port == "Y":
                    through.update(zip(bits, cell["connections"]["A"], strict=True))
            elif cell["port_directions"][port] != "input":
                driven.update(bits)
            elif not cell["type"].startswith("$"):
                inputs[f"{label}.{port}"] = bits
    count = len({port.split(".")[0] for port in inputs}) + len(pairs)
    for label, path in pairs.items():
        modules = load(path)
        if len(modules) != 1:
            sys.exit(f"ties.py: {path} does not hold one module")
        for port, info in next(iter(modules.values()))["ports"].items():
            if info["direction"] == "input":
                inputs[f"{label}.{port}"] = top["netnames"][f"{label}.{port}"]["bits"]
    found = set() if inputs else {f"{name} ||| - ||| no instance"}
    for port, behind in inputs.items():
        bits = list(behind)
        for i, bit in enumerate(bits):
            while bit in through:
                bit = through[bit]
            bits[i] = bit
        if not bits or any(bit in ("x", "z") or (isinstance(bit, int) and bit not in driven) for bit in bits):
            found.add(f"{name} ||| {port} ||| open")
        fixed = "".join(bit if bit in ("0", "1") else "." for bit in reversed(bits))
        if fixed.strip("."):
            found.add(f"{name} ||| {port} ||| " + (f"all {fixed[0]}" if len(set(fixed)) == 1 else fixed))
    if "--print" in sys.argv:
        print("\n".join([f"# {name}: {len(inputs)} inputs of {count} instances", *sorted(found)]))
        return
    want = set()
    for line in pathlib.Path(sys.argv[4]).read_text().splitlines():
        part = line.split(" ||| ")
        if line and not line.startswith("#") and part[0] == name:
            if len(part) != 4 or not part[3].strip():
                sys.exit(f"ties.py: no reason in: {line}")
            want.add(" ||| ".join(part[:3]))
    for item in sorted(found - want):
        print(f"not listed: {item}")
    for item in sorted(want - found):
        print(f"listed but absent: {item}")
    if found != want:
        sys.exit(1)
    print(f"{name}: {len(inputs)} inputs of {count} instances, {len(found)} tied or open, all listed")


if __name__ == "__main__":
    main()
