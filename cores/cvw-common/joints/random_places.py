#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Help ../random_mutants.sh: let Yosys choose places for planted bugs in the RTL that is in the netlist of a core proof.

Usage: random_places.py mark <net.json> <src directory> <marked.json> [claims]
       random_places.py pick <net.json> <src directory> <mutate list> <number> <places.txt>
       random_places.py name <net.json> <src directory> <changed.json> <named.json>

mark gives the attribute "rtl" to each cell of the core: its source line is in the src directory, and a signal of the instance dut depends on it.  The second
condition leaves out the copies of RTL modules in the specification.  The cells of models, checkers, specification and harness have no such source line.
With "claims", for a design that is no core, the second condition is that a claim, an assumption or a cover depends on the cell.
pick takes the first places of the list that are not at the clock pin of a register: the proof has one clock edge, so the solver could not see a change there.
name gives the cells and signals that mutate added names of their own.  A later run of Yosys can want one of
the names that mutate gives for a cell of its own, and then it stops with an error.
"""

import os
import re
import sys

from netlist import Net

mode, path, src = sys.argv[1:4]
net = Net(path)
src = os.path.realpath(src) + "/"


def lines(cell):
    """the source lines of a cell in the src directory, without the directory"""
    places = [os.path.realpath(p.rsplit(":", 1)[0]) + ":" + p.rsplit(":", 1)[1] for p in cell["attributes"].get("src", "").split("|") if ":" in p]
    return [p.removeprefix(src) for p in places if p.startswith(src)]


if mode == "mark":
    ends = (
        net.checks()
        if sys.argv[5:] == ["claims"]
        else [net.driver[b][0] for n, w in net.wires.items() if n.startswith("dut.") for b in w["bits"] if isinstance(b, int) and net.driver.get(b)]
    )
    inside, _ = net.cone(sorted(set(ends)))
    count = other = bare = 0
    for name, cell in net.cells.items():
        if cell["type"] in ("$check", "$assert", "$assume", "$cover", "$print", "$scopeinfo", "$anyseq", "$anyconst"):
            continue
        if not cell["attributes"].get("src"):
            bare += name in inside
        elif lines(cell):
            if name in inside:
                cell["attributes"]["rtl"] = "1"
                count += 1
            else:
                other += 1
    net.write(sys.argv[4])
    print(f"RTL: {count} cells of the core; left out: {other} cells of RTL modules outside of it, {bare} cells without a source line")
elif mode == "name":
    changed = Net(sys.argv[4])
    for now, old, kind in ((changed.cells, net.cells, "cell"), (changed.wires, net.wires, "signal")):
        for i, name in enumerate([n for n in now if n not in old]):
            now[f"planted_{kind}_{i}"] = now.pop(name)
    changed.write(sys.argv[5])
else:
    names, readers = {}, {}
    core = any(name.startswith("dut.") for name in net.wires)
    for name, wire in net.wires.items():
        if name.startswith("dut.") or not (core or name.startswith("$")):
            for i, bit in enumerate(wire["bits"]):
                if isinstance(bit, int) and (bit not in names or len(name) < len(names[bit][0])):
                    names[bit] = (name, f"[{i}]" if len(wire["bits"]) > 1 else "")
    for name, cell in net.cells.items():
        for bit in net.pins(name, "input"):
            readers.setdefault(bit, []).append(name)

    def signal(cell, port, index):
        """the signal of the core at this pin, or else the first one that the cell has an effect on"""
        bit = net.cells[cell]["connections"][port][index]
        if not isinstance(bit, int):
            return f"constant {bit}"
        if bit in names:
            return "`" + "".join(names[bit]) + "`"
        bits, seen = net.pins(cell, "output") if net.cells[cell]["port_directions"][port] == "input" else [bit], set()
        while bits:
            for b in bits:
                if b in names:
                    return f"on the way to `{names[b][0]}`"
            seen.update(bits)
            bits = [b for c in dict.fromkeys(c for b in bits for c in readers.get(b, [])) for b in net.pins(c, "output") if b not in seen]
        return "no named signal"

    number, chosen, clocks = int(sys.argv[5]), [], 0
    with open(sys.argv[4], encoding="utf-8") as f:
        drawn = f.readlines()
    for line in drawn:
        if not line.startswith("mutate "):
            continue
        got = dict(re.findall(r"-(\w+) (\S+)", line))
        name = got["cell"].removeprefix("\\")
        cell = net.cells[name]
        port = got["port"].removeprefix("\\")
        if port in ("CLK", "RD_CLK", "WR_CLK"):
            clocks += 1
            continue
        arguments = " ".join(f"-{k} {got[k]}" for k in ("mode", "module", "cell", "port", "portbit", "ctrlbit") if k in got)
        control = f" by bit {got['ctrlbit']}" if "ctrlbit" in got else ""
        place = f"`{lines(cell)[0]}`, {cell['type']} {port}[{got['portbit']}], {signal(name, port, int(got['portbit']))}"
        chosen.append(f"{len(chosen) + 1}\t{arguments}\t{place}\t{got['mode']}{control}\n")
        if len(chosen) == number:
            break
    if len(chosen) != number:
        sys.exit(f"only {len(chosen)} places")
    with open(sys.argv[6], "w", encoding="utf-8") as f:
        f.writelines(chosen)
    print(f"PLACES: {number}, after leaving out {clocks} at clock pins")
