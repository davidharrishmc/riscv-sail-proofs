#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Write the Verilog around an instance that uses both edges of the clock or latches, so that one step of the solver is half a cycle.

Usage: phases.py <netlist of take_instance.py>

clk starts high and changes in every step.  Every other input changes only when clk rises: one_edge.py shows that this is so in the design.
"""

import json
import sys

with open(sys.argv[1], encoding="utf-8") as f:
    module = next(iter(json.load(f)["modules"].values()))
ports = {name: len(port["bits"]) for name, port in module["ports"].items()}
if any(port["direction"] != "input" for port in module["ports"].values()) or ports.pop("clk", 0) != 1:
    sys.exit("the ports are not inputs with a clk")
free = ", ".join(f"input [{width - 1}:0] any_{name}" for name, width in ports.items())
print(f"module phases({free});\n  reg clk = 1; always @($global_clock) clk <= !clk;")
for name, width in ports.items():
    print(f"  reg [{width - 1}:0] last_{name}; wire [{width - 1}:0] {name} = clk ? any_{name} : last_{name}; always @($global_clock) last_{name} <= {name};")
print("  taken taken(.clk(clk), " + ", ".join(f".{name}({name})" for name in ports) + ");\nendmodule")
