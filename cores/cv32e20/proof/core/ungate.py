#!/usr/bin/env python3
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Turn every flop behind the clock gate into a flop on the free clock with the gate's enable.

Origin: cv32e40p-v1/proof/core/ungate.py; the cell name and the allowed names of the clock are those of cve2.

Usage: ungate.py <in.il> <out.il>

The design is flat, with one cell of type \cve2_clock_gate.  Its output may drive nothing but clock inputs of flops.
"""

import re
import sys

FLOPS = {"$dff": "$dffe", "$adff": "$adffe"}


def main() -> None:
    lines = open(sys.argv[1]).read().split("\n")
    undefined = re.compile(r"\s*(connect|parameter|assign|switch|case).*[1-9][0-9]*'[01m-]*x")
    if any(undefined.match(line) for line in lines):
        sys.exit("ungate.py: undefined bits are left before opt")
    gates = [i for i, line in enumerate(lines) if re.match(r"\s*cell \\cve2_clock_gate ", line)]
    if len(gates) != 1:
        sys.exit(f"ungate.py: {len(gates)} clock gates, expected 1")
    ports = {}
    end = gates[0]
    while lines[end].strip() != "end":
        match = re.match(r"\s*connect \\(\w+) (.*)$", lines[end])
        if match:
            ports[match[1]] = match[2].strip()
        end += 1
    if not re.match(r"^\\\S+$", ports["clk_o"]):
        sys.exit("ungate.py: the gated clock is not a plain wire")
    gated = ports["clk_o"]
    pattern = re.compile(re.escape(gated) + r"(?![\w.$\[])")
    out, i, flops, aliases = [], 0, 0, []
    while i < len(lines):
        if i == gates[0]:  # leave only its enable
            out += ["  cell $or $ungate$enable", "    parameter \\A_SIGNED 0", "    parameter \\A_WIDTH 1", "    parameter \\B_SIGNED 0",
                    "    parameter \\B_WIDTH 1", "    parameter \\Y_WIDTH 1", "    connect \\A " + ports["en_i"], "    connect \\B " + ports["scan_cg_en_i"],
                    "    connect \\Y \\gate_enable", "  end"]
            i = end + 1
            continue
        if re.match(r"\s*cell ", lines[i]):
            stop = i
            while lines[stop].strip() != "end":
                stop += 1
            block = lines[i : stop + 1]
            i = stop + 1
            uses = [line for line in block if line.lstrip().startswith("connect") and pattern.search(line)]
            if uses:
                kind = block[0].split()[1]
                if kind not in FLOPS or len(uses) != 1 or uses[0].split()[1] != "\\CLK" or uses[0].split()[2] != gated:
                    sys.exit(f"ungate.py: the gated clock is used by {block[0].strip()}: {uses}")
                if not any(re.search(r"parameter \\CLK_POLARITY 1'1", line) or re.search(r"parameter \\CLK_POLARITY 1$", line) for line in block):
                    sys.exit(f"ungate.py: {block[0].strip()} is not clocked by the rising edge")
                block[0] = block[0].replace(kind + " ", FLOPS[kind] + " ", 1)
                block = [line.replace(gated, ports["clk_i"]) if line in uses else line for line in block]
                block[1:1] = ["    parameter \\EN_POLARITY 1'1"]
                block[-1:-1] = ["    connect \\EN \\gate_enable"]
                flops += 1
            out += block
            continue
        if lines[i].lstrip().startswith("connect") and pattern.search(lines[i]):
            _, alias, source = lines[i].split()  # another name for the gated clock, which no cell may use
            if source != gated or not alias.endswith("clk") and not alias.endswith("clk_i"):
                sys.exit(f"ungate.py: the gated clock is connected elsewhere: {lines[i]}")
            aliases.append(alias)
            i += 1
            continue
        out.append(lines[i])
        i += 1
    for alias in aliases:
        name = re.compile(re.escape(alias) + r"(?![\w.$\[])")
        users = [line for line in out if name.search(line) and not line.lstrip().startswith("wire ")]
        if users:
            sys.exit(f"ungate.py: {alias}, another name for the gated clock, is used: {users}")
    top = next(i for i, line in enumerate(out) if line.startswith("module "))
    out[top + 1 : top + 1] = ["  wire \\gate_enable"]
    open(sys.argv[2], "w").write("\n".join(out))
    print(f"ungate.py: {flops} flops behind the gate, enable {ports['en_i']} | {ports['scan_cg_en_i']}")


main()
