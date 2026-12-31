# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""What take_instance.py, put_models.py and same_but_models.py share: one flat module of a Yosys netlist (proc; flatten; write_json).  Nothing here is about one design.

A memory is one cell after memory_collect, or separate cells for its reads, writes and contents, which only have its name.  A very large one has to stay separate."""

import json
import sys

CHECKS = ("$check", "$assert", "$assume", "$cover", "$live", "$fair")


class Net:
    def __init__(self, path):
        with open(path, encoding="utf-8") as f:
            self.all = json.load(f)
        if len(self.all["modules"]) != 1:
            sys.exit(f"{path}: {len(self.all['modules'])} modules in place of one flat one")
        self.name, self.module = next(iter(self.all["modules"].items()))
        self.ports, self.cells, self.wires = self.module["ports"], self.module["cells"], self.module["netnames"]
        self.memories = self.module.get("memories", {})
        self.fills = {}  # memory -> the cells that write it or give its contents, for memories that are not collected
        self.driver = {}  # bit -> (cell, pin, index), or None for an input port
        for cell, c in self.cells.items():
            if c["type"].startswith(("$memrd", "$memwr", "$meminit")):
                if self.memory(cell) not in self.memories:
                    sys.exit(f"{path}: {cell} has no memory {self.memory(cell)}")
                if not c["type"].startswith("$memrd"):
                    self.fills.setdefault(self.memory(cell), []).append(cell)
            if not c["type"].startswith("$"):
                sys.exit(f"{path}: {cell} is an instance of {c['type']}: flatten first")
            for pin, bits in c["connections"].items():
                if c["port_directions"][pin] == "output":
                    for i, bit in enumerate(bits):
                        if not isinstance(bit, int) or bit in self.driver:
                            sys.exit(f"{path}: {cell}.{pin} drives a constant or a bit that has another driver")
                        self.driver[bit] = (cell, pin, i)
                elif c["port_directions"][pin] != "input":
                    sys.exit(f"{path}: {cell}.{pin} is neither input nor output")
        for port, p in self.ports.items():
            if p["direction"] == "inout":
                sys.exit(f"{path}: port {port} is an inout")
            if p["direction"] == "input":
                for bit in p["bits"]:
                    if bit in self.driver:
                        sys.exit(f"{path}: input {port} is driven inside too")
                    self.driver[bit] = None

    def memory(self, cell):
        """the name of the memory of a cell $memrd, $memwr or $meminit, or None"""
        c = self.cells[cell]
        return c["parameters"]["MEMID"].removeprefix("\\") if c["type"].startswith(("$memrd", "$memwr", "$meminit")) else None

    def bits(self, wire):
        if wire not in self.wires:
            sys.exit(f"no wire {wire}")
        return self.wires[wire]["bits"]

    def pins(self, cell, direction):
        c = self.cells[cell]
        return [b for pin, bits in c["connections"].items() if c["port_directions"][pin] == direction for b in bits]

    def cone(self, cells, cut=frozenset()):
        """the cells that these cells depend on, now or earlier, themselves included, and the bits in between; it stops at the bits of cut"""
        seen, bits, todo = set(cells), set(), list(cells)
        while todo:
            cell = todo.pop()
            for other in self.fills.get(self.memory(cell), []):
                if other not in seen:
                    seen.add(other)
                    todo.append(other)
            for bit in self.pins(cell, "input"):
                if isinstance(bit, int) and bit not in bits:
                    bits.add(bit)
                    drive = self.driver.get(bit)
                    if bit not in cut and drive and drive[0] not in seen:
                        seen.add(drive[0])
                        todo.append(drive[0])
        return seen, bits

    def checks(self):
        return [n for n, c in self.cells.items() if c["type"] in CHECKS]

    def write(self, path, name=None):
        used = {self.memory(c) for c in self.module["cells"]}
        if "memories" in self.module:
            self.module["memories"] = {n: m for n, m in self.memories.items() if n in used}
        with open(path, "w", encoding="utf-8") as f:
            json.dump({"creator": self.all["creator"], "modules": {name or self.name: self.module}}, f)


def flavor(cell):
    text = cell["parameters"].get("FLAVOR", "")
    if text and set(text) <= {"0", "1"}:
        text = bytes(int(text[i : i + 8], 2) for i in range(0, len(text), 8)).decode()
    return text.strip() or cell["type"].strip("$")
