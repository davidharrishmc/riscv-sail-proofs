#!/usr/bin/env python3
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
# Adapted from cv32e40p-v1/proof/units/joint.py
"""Check that core and units connect ../core/mdu_rule.sv to the same signals of the MDU.

Usage: joint.py <output of ../core/check.sh> <output of check.sh>

In these flat designs, signals that are connected have the same bits.  In core the rule has to watch the model of the MDU.  In units it has to
watch the RTL, and the model has to get the same inputs.  Every input of the rule and of the MDU has to be in the table, so that none can be forgotten.
At the end, a copy of each design with one wrong connection has to be refused.
"""

import json
import pathlib
import subprocess
import sys
import tempfile

PAIRS = {"clk": "i_clk", "rst": "i_rst", "Valid": "i_mdu_valid", "Ready": "o_mdu_ready", "Op": "i_mdu_op", "A": "i_mdu_rs1", "B": "i_mdu_rs2"}
RULE_INPUTS, MDU_INPUTS = set(PAIRS), {p for p in PAIRS.values() if p.startswith("i_")}
Nets = dict[str, list]


def nets(path: str, top: str) -> Nets:
    """Return the bits of each signal of a design that a solver reads."""
    with tempfile.TemporaryDirectory() as tmp:
        subprocess.run(["yosys", "-q", "-p", f"read_rtlil {path}; json -o {tmp}/flat.json"], check=True)
        return {name: net["bits"] for name, net in json.loads(pathlib.Path(f"{tmp}/flat.json").read_text())["modules"][top]["netnames"].items()}


def ports(path: str) -> set[str]:
    """Return the inputs of the only module in a file of ports() in ../common/checks.sh."""
    (module,) = json.loads(pathlib.Path(path).read_text())["modules"].values()
    return {name for name, port in module["ports"].items() if port["direction"] == "input"}


def differences(design: Nets, rule: str, units: list[str]) -> list[str]:
    """Return the connections of the rule that are not those of the units."""
    found = []
    for unit in units:
        for a, b in PAIRS.items():
            if b.startswith("o_") and unit != units[0]:
                continue  # the answer of the model is compared with that of the RTL by the proof
            if design[f"{rule}.{a}"] != design[f"{unit}.{b}"]:
                found.append(f"{rule}.{a} is not {unit}.{b}")
    return found


core, units = sys.argv[1:3]
problems = []
for file in ("dut", "model"):
    if ports(f"{units}/mdu/{file}.json") != MDU_INPUTS:
        problems.append(f"the inputs of {file} are not those in joint.py")
if ports(f"{units}/mdu/rule.json") != RULE_INPUTS:
    problems.append("the inputs of mdu_rule are not those in joint.py")
SIDES = [(nets(f"{core}/refine.il", "serv_refine"), "mdurule", ["mdu"]), (nets(f"{units}/mdu/design.il", "mdu_equiv"), "rule", ["dut", "model"])]
for design, rule, parts in SIDES:
    problems += differences(design, rule, parts)
    wrong = {**design, f"{rule}.A": design[f"{rule}.B"]}
    if differences(wrong, rule, parts) != [f"{rule}.A is not {part}.i_mdu_rs1" for part in parts]:
        problems.append(f"a wrong connection of {rule} is not found")
if problems:
    sys.exit("joint.py: " + "; ".join(problems))
print(f"joint.py: {len(PAIRS)} signals are the same in core and in units")
