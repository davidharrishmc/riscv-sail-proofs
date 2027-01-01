#!/usr/bin/env python3
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
# Origin of the idea: the proof of PicoRV32, units/joint.py
"""Check that core and units connect the rules of ../core/mdu_rule.sv to the same signals of the multiplier and the divider.

Usage: joint.py <core.json> <muljoint.json> <divjoint.json> <directory>

The first three are flat designs, in which signals that are connected have the same bits.  The directory has mul_rule.json and div_rule.json, the
modules by themselves: their ports have to be the ones listed here, so that no port can be forgotten.
In the core, State is that of the model.  In the units it is that of the same model beside the RTL, and step1_state proves the RTL equal to it.
"""

import json
import pathlib
import sys

MUL, ALU = "dut.ex_stage_i.mult_i", "dut.ex_stage_i.alu_i"
SAME = {
    "mul_rule": "clk rst_n enable_i multicycle_o operator_i short_signed_i op_a_i op_b_i op_c_i result_o".split(),
    "div_rule": "clk rst_n enable_i operator_i vector_mode_i operand_a_i operand_b_i".split(),
}
FREE = {"Valid", "F3", "A", "B", "Rule", "Done"}  # what the instruction is: free in units, and that of EX in the core; the outputs
# design, rule, instance of the unit, where State comes from, other pairs
SIDES = [
    ("core", "mul_rule", "mulrule", MUL, f"{MUL}.State", [(f"{MUL}.AnyResult", f"{MUL}.result_o")]),
    ("core", "div_rule", "divrule", ALU, f"{ALU}.alu_div_i.State", []),
    ("muljoint", "mul_rule", "rule", "equiv.dut", "equiv.model.State", [("result.A", "rule.A"), ("result.B", "rule.B"), ("result.F", "rule.F3")]),
    ("divjoint", "div_rule", "rule", "equiv.dut", "equiv.model.alu_div_i.State", [("result.A", "rule.A"), ("result.B", "rule.B"), ("result.F", "rule.F3")]),
    ("divjoint", "div_rule", "rule", "equiv.model", "equiv.model.alu_div_i.State", []),
]


def nets(path: str) -> dict:
    (module,) = json.loads(pathlib.Path(path).read_text())["modules"].values()
    return module


designs = {name: nets(path)["netnames"] for name, path in zip(("core", "muljoint", "divjoint"), sys.argv[1:4])}
problems, count = [], 0
for rule, same in SAME.items():
    ports = set(nets(f"{sys.argv[4]}/{rule}.json")["ports"])
    if ports != set(same) | FREE | {"State"}:
        problems.append(f"{rule}: not the listed ports: {sorted(ports ^ (set(same) | FREE | {'State'}))}")
for design, rule, instance, unit, state, others in SIDES:
    for one, other in [(f"{instance}.{port}", f"{unit}.{port}") for port in SAME[rule]] + [(f"{instance}.State", state)] + others:
        missing = [name for name in (one, other) if name not in designs[design]]
        if missing:
            problems.append(f"{design}: no signal {missing[0]}")
        elif designs[design][one]["bits"] != designs[design][other]["bits"]:
            problems.append(f"{design}: {one} is not {other}")
        count += 1
if problems:
    sys.exit("\n".join(problems))
print(f"{count} connections of the rules, as listed")
