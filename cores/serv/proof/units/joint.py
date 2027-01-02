#!/usr/bin/env python3
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
# Adapted from cv32e40p-v1/proof/units/joint.py
"""Check that core and units connect ../core/mdu_rule.sv to the same signals of the MDU, and that core connects the MDU to the core port by port.

Usage: joint.py <output of ../core/check.sh> <output of check.sh>

In these flat designs, signals that are connected have the same bits.  In core the rule has to watch the model of the MDU.  In units it has to
watch the RTL, and the model has to get the same inputs.  Every input of the rule and of the MDU has to be in the table, so that none can be forgotten.
In core, each port of the MDU also has to have the bits of its partner at serv_rf_top.
At the end each connection in turn is made wrong in a copy of the design, and has to be refused.
"""

import json
import pathlib
import subprocess
import sys
import tempfile

PAIRS = {"clk": "i_clk", "rst": "i_rst", "Valid": "i_mdu_valid", "Ready": "o_mdu_ready", "Op": "i_mdu_op", "A": "i_mdu_rs1", "B": "i_mdu_rs2"}
CORE = {"clk": "i_clk", "i_rst": "i_rst", "o_mdu_valid": "i_mdu_valid", "i_ext_ready": "o_mdu_ready", "o_ext_funct3": "i_mdu_op", "o_ext_rs1": "i_mdu_rs1", "o_ext_rs2": "i_mdu_rs2",
        "i_ext_rd": "o_mdu_rd"}
RULE_INPUTS, MDU_INPUTS = set(PAIRS), {p for p in PAIRS.values() if p.startswith("i_")}
Nets = dict[str, list]


def nets(path: str, top: str) -> Nets:
    """Return the bits of each signal of a design that a solver reads."""
    with tempfile.TemporaryDirectory() as tmp:
        subprocess.run(["yosys", "-q", "-p", f"read_rtlil {path}; json -o {tmp}/flat.json"], check=True)
        return {name: net["bits"] for name, net in json.loads(pathlib.Path(f"{tmp}/flat.json").read_text())["modules"][top]["netnames"].items()}


def ports(path: str, direction: str = "input") -> set[str]:
    """Return the inputs or outputs of the only module in a file of ports() in ../common/checks.sh."""
    (module,) = json.loads(pathlib.Path(path).read_text())["modules"].values()
    return {name for name, port in module["ports"].items() if port["direction"] == direction}


def differences(design: Nets, rule: str, units: list[str]) -> list[str]:
    """Return the connections of the rule that are not those of the units, and in core those of the MDU that are not those of the core."""
    found = [f"dut.{a} is not mdu.{b}" for a, b in CORE.items() if design[f"dut.{a}"] != design[f"mdu.{b}"]] if units == ["mdu"] else []
    for unit in units:
        for a, b in PAIRS.items():
            if b.startswith("o_") and unit != units[0]:
                continue  # the answer of the model is compared with that of the RTL by the proof
            if design[f"{rule}.{a}"] != design[f"{unit}.{b}"]:
                found.append(f"{rule}.{a} is not {unit}.{b}")
    return found


core, units = sys.argv[1:3]
problems = []
if ports(f"{units}/mdu/dut.json") | ports(f"{units}/mdu/dut.json", "output") != set(CORE.values()):
    problems.append("the ports of the MDU are not those in joint.py")
for file in ("dut", "model"):
    if ports(f"{units}/mdu/{file}.json") != MDU_INPUTS:
        problems.append(f"the inputs of {file} are not those in joint.py")
if ports(f"{units}/mdu/rule.json") != RULE_INPUTS:
    problems.append("the inputs of mdu_rule are not those in joint.py")
SIDES = [(nets(f"{core}/refine.il", "serv_refine"), "mdurule", ["mdu"]), (nets(f"{units}/mdu/design.il", "mdu_equiv"), "rule", ["dut", "model"])]
for design, rule, parts in SIDES:
    problems += differences(design, rule, parts)
    for net in [f"{rule}.{a}" for a in PAIRS] + [f"dut.{a}" for a in CORE if parts == ["mdu"]]:
        wrong = {**design, net: [*design[net][:-1], "x"]}
        if not any(text.startswith(f"{net} is not ") for text in differences(wrong, rule, parts)):
            problems.append(f"a wrong connection of {net} is not found")
if problems:
    sys.exit("joint.py: " + "; ".join(problems))
print(f"joint.py: {len(PAIRS)} signals are the same in core and in units, and {len(CORE)} ports of the MDU are connected to the core")
