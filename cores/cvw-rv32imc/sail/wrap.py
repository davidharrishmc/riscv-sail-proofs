#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Make the SystemVerilog that Sail generates readable by yosys-slang.

Usage: wrap.py <generated wallyspec.sv> <directory> <Sail SystemVerilog library> [plain]

plain leaves out the claims of ../../cvw-common/sail_laws.py, for a proof that has them in a step of its own.  Then there is no laws.ys, and
sail.sby here, which needs it, stops.

Makes the repairs that ../../cvw-common/sail_sv.py explains, and then more changes:
  - every register starts with an arbitrary value instead of Sail's initial one, which reset code overwrites later, except
    the few that only the configuration sets
  - a function that returns an undefined value of an enumeration has no driver, so the value is arbitrary
  - messages are not printed
  - modules use the values of the global constants instead of references into sail_toplevel, so that Yosys can read each module
    once.  Yosys computes the values here from the setup modules, which it also does if they stay in sail_toplevel.
  - every module is read once, and build in lib.sh then connects the instances
  - the registers before and after the step are ports of sail_toplevel; sail_state.svh declares signals for them, and
    sail_same, which is 1 if no register but x1-x31 and nextPC changes, and sail_rest, which also leaves out the registers
    of Sail's own devices and those of the stand-ins here (w_*)
"""

import json
import pathlib
import re
import subprocess
import sys

sys.path.append(str(pathlib.Path(__file__).resolve().parents[2] / "cvw-common"))
from sail_sv import claims, repair

out = pathlib.Path(sys.argv[2])
CONSTANT = ("htif_tohost_base", "pma_regions", "mvendorid", "marchid", "mimpid", "mhartid", "mconfigptr")


def free(match: re.Match[str]) -> str:
    return match.group(0) if match.group(1) in CONSTANT else ""


# Before the repair, because the setup of a register that goes away can lose an exception, at which repair stops
text = re.sub(r"(?m)^ +sail_setup_reg_(\w+) reg_init_\d+\(in_\w+\);\n", free, pathlib.Path(sys.argv[1]).read_text())
text = repair(text)
text = re.sub(r"(?s)(\nmodule undefined_\w+\([^;]*\);\n)(?:(?!endmodule).)*internal_pick(?:(?!endmodule).)*endmodule", r"\1endmodule", text)
text = re.sub(r"\((\w+), (sail_stdout_\d+)\) = print_endline\(\w+, (sail_stdout_\d+)\);", r"\1 = SAIL_UNIT; \2 = \3;", text)
if "internal_pick" in text or "print_endline(" in text:
    sys.exit("wrap.py: unexpected internal_pick")

# Compute the global constants: keep only their setup in the top level
start = text.index("\nmodule sail_toplevel(")
top = text[start : text.index("\nendmodule", start)]
names = re.findall(r"(?m)^ +(\w+) = \1_1;$", top)
types = {name: kind for kind, name in re.findall(r"(?m)^ +(\S[^;()]*) (\w+);$", top)}
copies = "\n".join(f"  {types[name]} {name}, {name}_1;\n  assign {name} = {name}_1;" for name in names)
outputs = ", ".join(f"output {types[name]} O_{name}" for name in names)
assigns = "\n".join(f"  assign O_{name} = sail_globals.{name};" for name in names)
setup = "\n".join(re.findall(r"(?m)^ +sail_setup_let_\d+ \w+\(\);$", top))
(out / "constants.sv").write_text(text[:start] + f"\nmodule sail_constants;\n{copies}\n{setup}\nendmodule\nmodule constants ({outputs});\n  sail_constants sail_globals();\n{assigns}\nendmodule\n")
script = f"read_slang --top constants -I {out} -I {sys.argv[3]} {out}/constants.sv; proc; flatten; opt -full; select -assert-none t:$check t:$assert; write_json {out}/constants.json"
subprocess.run(["yosys", "-q", "-m", "slang", "-p", script], check=True)
nets = json.loads((out / "constants.json").read_text())["modules"]["constants"]["netnames"]
used = set(re.findall(r"\bsail_globals\.(\w+)", text))
params = []
for name in names:
    if name not in used:
        continue
    bits = nets[f"O_{name}"]["bits"][::-1]
    if any(isinstance(bit, int) for bit in bits):
        sys.exit(f"wrap.py: {name} is not constant")
    size, value = len(bits), "".join(bits)
    cast = "" if types[name].startswith(("bit", "logic")) else types[name] + "'"
    params.append(f"localparam {types[name]} C_{name} = {cast}({size}'b{value});")
text = re.sub(r"\bsail_globals\.(\w+)", lambda m: m.group(0) if m.group(1) not in names else "C_" + m.group(1), text)
first = text.index("\nmodule ")
text = text[:first] + "\n" + "\n".join(params) + "\n" + text[first:]
text = re.sub(r"(?m)^ +sail_setup_let_\d+ \w+\(\);\n", "", text)
for name in names:
    text = re.sub(rf"(?m)^ +(\S[^;()=]* {name}(_1)?|{name} = {name}_1);\n", "", text)

# Make the registers before and after the step ports.  Yosys cannot keep the modules if there are references into them.
start = text.index("\nmodule sail_toplevel(")
end = text.index("\nendmodule", start)
top = text[start:end]
STATE = r"(?m)^ +(\w[^;()=]*) ((?:in|out)_\w+|sail_have_exception)( \[\d+\])?;\n"
state = [r for r in re.findall(STATE, top) if r[0] != "sail_memory_writes"]
top = re.sub(STATE, lambda m: m.group(0) if m.group(1) == "sail_memory_writes" else "", top)
ports = "".join(f",\n    output {kind} {name}{size}" for kind, name, size in state)
top = top.replace("\n);", ports + "\n);", 1)
text = text[:start] + top + text[end:]

# The constants above must not have claims, because they are computed without a proof
(out / "laws.ys").unlink(missing_ok=True)
if sys.argv[4:] != ["plain"]:
    text = claims(text, out)

# An instance of module m is an instance of the empty module m__box, which build in lib.sh connects to m after Yosys has read every module.
INSTANCE = r"(?m)^( +)(\w+)( inst_\w+\()"
modules = {match.group(1): match.group(0) for match in re.finditer(r"(?s)\nmodule (\w+)\(.*?\);\n", text)}
bodies = dict(re.findall(r"(?s)\nmodule (\w+)(.*?)\nendmodule", text))
used, todo = set(), ["sail_toplevel"]
while todo:  # only modules that sail_toplevel uses
    found = {name for _, name, _ in re.findall(INSTANCE, bodies[todo.pop()]) if name in modules} - used
    used |= found
    todo += found
used = sorted(used)
text = re.sub(INSTANCE, lambda m: m.expand(r"\1\2__box\3") if m.group(2) in used else m.group(0), text)
boxes = "".join("\n(* blackbox *)" + modules[name].replace(f"module {name}(", f"module {name}__box(", 1) + "endmodule\n" for name in used)
(out / "spec.sv").write_text(text + boxes)
(out / "tops").write_text("--best-effort-hierarchy " + " ".join(f"--top {name}" for name in used) + "\n")
names = {name for _, name, _ in state}
# determined.py proves that the claims of a property file leave out no register but those of uncompared.txt
same = ""
for signal, others in (("sail_same", r"x\d+|nextPC"), ("sail_rest", r"x\d+|nextPC|w_\w+|msip|mtime|mtimecmp|sig_[ms][es]ip|stdout")):
    kept = []
    for _, name, size in state:
        if name.startswith("out_") and not re.fullmatch(others, name[4:]) and "in_" + name[4:] in names:
            kept += [f"{name[4:]}[{i}]" for i in range(int(size.strip(" []")))] if size else [name[4:]]
    same += f"logic {signal};\nassign {signal} = " + (" & ".join(f"(in_{n} == out_{n})" for n in kept) or "1'b1") + ";\n"
declared = "".join(f"{kind} {name}{size};\n" for kind, name, size in state)
(out / "sail_state.svh").write_text("// The registers before the step (in_*) and after it (out_*)\n" + declared + same)
