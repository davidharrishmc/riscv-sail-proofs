#!/usr/bin/env python3
# Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Write a proof that the claims of a comparison with Sail fix every register of Sail after the step, so that none is left out.

Usage: determined.py <directory of build> <top module> <part> <uncompared.txt>

Sail itself is not in this proof.  Its module becomes a box whose results are arbitrary in each of two steps, while everything before the step, and every
other free value, is the same in both.  The claims of the property file are assumed.  Then the results must be equal: each register in out_*, the
return value and the exception flag.  A register that no claim compares gives a counterexample.
Where the property file has an input Reg, it makes the claim about the x and f registers for any one register Reg, so only that one is compared here.
uncompared.txt lists the exceptions: part, register, when, reason.  The first two are regular expressions; a second call of Sail has the names second.*.
"when" is a signal of the property file that is 1 in the cases about which there is no claim, or "always", or "given" for a result that the claims take
from elsewhere, so that it is the same in both steps.  A cover shows for each signal that it can be 0.
Writes determined.smt2, and prints the names of the results.
"""

import json
import pathlib
import re
import subprocess
import sys

out, top, part = pathlib.Path(sys.argv[1]), sys.argv[2], sys.argv[3]
# the lines for this part: each name is a regular expression
lines = [line.split(None, 3) for line in pathlib.Path(sys.argv[4]).read_text().splitlines() if line.strip() and not line.startswith("#")]
if any(len(line) < 4 for line in lines):
    sys.exit("determined.py: a line of uncompared.txt has no reason")
exceptions = [(name, when) for where, name, when, _ in lines if re.fullmatch(where, part)]


def yosys(script: str) -> None:
    """Run a Yosys script."""
    (out / "determined.ys").write_text(script)
    subprocess.run(["yosys", "-q", "-l", str(out / "determined.log"), str(out / "determined.ys")], check=True, stdin=subprocess.DEVNULL)


yosys(f"""read_rtlil {out}/modules.il
blackbox sail_toplevel*
hierarchy -check -top {top}
write_json {out}/box.json
write_rtlil {out}/box.il
""")
modules = json.loads((out / "box.json").read_text())["modules"]
boxes = {name: module for name, module in modules.items() if name.startswith("sail_toplevel")}
wires = {name: len(net["bits"]) for name, net in modules[top]["netnames"].items()}
instances = {name: cell["type"] for name, cell in modules[top]["cells"].items() if cell["type"] in boxes}
if not instances or len(set(instances.values())) != len(instances):
    sys.exit(f"determined.py: unexpected calls of Sail: {instances}")
text, connect, names, used = [], [], [], set()
for instance, kind in instances.items():
    ports = boxes[kind]["ports"]
    prefix = "second." if instance == "sail_second" else ""
    head, body, signals = [], ["reg started = 1'b0;", "always @($global_clock) started <= 1'b1;", "wire [4:0] any;"], set()
    for name, port in ports.items():
        width = len(port["bits"])
        head.append(f"{port['direction']} [{width - 1}:0] {name}")
        if port["direction"] == "input":
            continue
        if name.startswith("in_"):
            body.append(f"(* anyconst *) wire [{width - 1}:0] c_{name}; assign {name} = c_{name};")
            continue
        listed = [e for e in exceptions if re.fullmatch(e[0], prefix + name[4 if name.startswith("out_") else 0 :])]
        used.update(listed)
        whens = {when for _, when in listed}
        body.append(f"(* {'anyconst' if 'given' in whens else 'anyseq'} *) wire [{width - 1}:0] s_{name}; assign {name} = s_{name};")
        if whens & {"always", "given"}:
            continue
        if absent := whens - set(wires):
            sys.exit(f"determined.py: {top} has no signal {', '.join(sorted(absent))}")
        signals |= whens
        number = re.fullmatch(r"out_[xf](\d+)", name)
        case = "".join(f" | was_{when}" for when in sorted(whens)) + (f" | any != 5'd{number[1]}" if number and "Reg" in wires else "")
        body.append(f"reg [{width - 1}:0] p_{name}; always @($global_clock) p_{name} <= {name};")
        body.append(f"always @* if (started) determined_{name}: assert ({name} == p_{name}{case});")
        names.append(f"{instance}.{name}")
    for when in sorted(signals):
        body.insert(0, f"wire {when}; reg was_{when}; always @($global_clock) was_{when} <= {when}; always @* counts_{when}: cover (~{when});")
        connect.append(f"connect -set {instance}.{when} {when}")
    text.append(f"module \\{kind} ({', '.join(head)});\n  " + "\n  ".join(body) + "\nendmodule\n")
    connect.append(f"connect -set {instance}.any {'Reg' if 'Reg' in wires else '5' + chr(39) + 'b0'}")
if unused := set(exceptions) - used:
    sys.exit(f"determined.py: {part} has no register {', '.join(sorted(name for name, _ in unused))}")
(out / "box.v").write_text("\n".join(text))
yosys(f"""read_rtlil {out}/box.il
delete =sail_toplevel*
read_verilog -sv -formal {out}/box.v
hierarchy -check -top {top}
proc
delete -input {top}/w:*
flatten
cd {top}
{chr(10).join(connect)}
cd
# the same value in both steps
setundef -undriven -anyconst
setundef -anyconst
memory_map
chformal -lower
select -set cover t:$cover */*counts_* %d
delete @cover
select -set result t:$assert */*determined_* %i
select -assert-count {len(names)} @result
chformal -assert2assume t:$assert @result %d
opt -full
setundef -undriven -anyconst
setundef -anyconst
opt_clean
check -assert
write_rtlil {out}/determined.il
dffunmap
write_smt2 -wires {out}/determined.smt2
""")
print("\n".join(names))
print(f"{len(names)} results, {len(exceptions)} exceptions", file=sys.stderr)
