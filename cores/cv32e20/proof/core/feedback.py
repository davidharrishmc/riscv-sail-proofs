#!/usr/bin/env python3
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Check that in the core no output of the multiplier and divider reaches one of its inputs within a cycle.

Usage: feedback.py <core.json>     (gated.il of core.sby, written by write_json)

The inputs are those of the unit and the other signals that md_protocol.sv talks about.  If none depends on an output of the unit in the same cycle,
then what the core promises in a cycle follows from what the unit did in earlier ones.  So the proof of the core with the model and the proof of
the unit under these promises can be joined cycle by cycle; README.md has the argument.
Every cell but a flop passes each of its input bits on to each of its output bits, so the check can only find too much.
"""

import collections
import json
import sys

UNIT = "dut.u_cve2_core.ex_block_i.gen_multdiv_fast.multdiv_i."
OUTPUTS = ("valid_o", "multdiv_result_o", "alu_operand_a_o", "alu_operand_b_o", "imd_val_d_o", "imd_val_we_o")
INPUTS = [UNIT + n for n in ("mult_en_i", "div_en_i", "mult_sel_i", "div_sel_i", "operator_i", "signed_mode_i", "op_a_i", "op_b_i")]
INPUTS += ["md." + n for n in ("mult_en", "div_en", "mult_sel", "div_sel", "operator", "signed_mode", "alu_operator", "F", "A", "B", "Tick", "Live")]
FLOPS = ("$dff", "$adff", "$sdff", "$dffe", "$adffe", "$sdffe", "$sdffce")
REACHED = ("dut.u_cve2_core.result_ex", UNIT + "count.Valid", UNIT + "equal_to_zero_i")  # the search has to find these, or it finds nothing

top = json.load(open(sys.argv[1]))["modules"]["cve2_refine"]
nets = {name: net["bits"] for name, net in top["netnames"].items()}
follow = collections.defaultdict(set)
for cell in top["cells"].values():
    if cell["type"] in FLOPS or cell["type"] in ("$check", "$assert", "$assume", "$cover"):
        continue
    ends = {"input": set(), "output": set()}
    for port, bits in cell["connections"].items():
        for direction in ends:
            if cell["port_directions"][port] in (direction, "inout"):
                ends[direction].update(bit for bit in bits if isinstance(bit, int))
    for bit in ends["input"]:
        follow[bit] |= ends["output"]


def bits_of(name: str) -> set[int]:
    found = [bits for net, bits in nets.items() if net == name or net.startswith(name + "[")]
    if not found:
        sys.exit(f"feedback.py: no signal {name}")
    return {bit for bits in found for bit in bits if isinstance(bit, int)}


todo = [bit for name in OUTPUTS for bit in bits_of(UNIT + name)]
reach = set(todo)
while todo:
    for bit in follow[todo.pop()] - reach:
        reach.add(bit)
        todo.append(bit)
lost = [name for name in REACHED if not bits_of(name) & reach]
found = [name for name in INPUTS if bits_of(name) & reach]
for name in lost:
    print(f"the search does not reach {name}")
for name in found:
    print(f"an output of the unit reaches {name} in the same cycle")
if lost or found:
    sys.exit(1)
print(f"no output of the unit reaches one of {len(INPUTS)} signals within a cycle; {len(reach)} bits searched")
