#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Make the SystemVerilog that Sail generates readable by yosys-slang, and wrap it for sail_equiv.sv.

Usage: wrap.py <generated wallyspec.sv> <directory>

Writes spec.sv, the generated file with the repairs that ../../cvw-common/sail_sv.py explains, and wrap.sv, whose module
sail_state gives sail_toplevel the same ports for every instruction class.

Sail declares only the registers that the class touches.  A register it does not read is an arbitrary value here, and
one it does not write keeps its value.  The output Same says that no register changes for which sail_state has no port.  The instance name is the scope that Sail uses for its global constants.  The
modules that give registers their initial values are removed, so the in_* signals of sail_toplevel have no driver and are
arbitrary too.
"""

import pathlib
import re
import sys

sys.path.append(str(pathlib.Path(__file__).resolve().parents[2] / "cvw-common"))
from sail_sv import claims, repair

out = pathlib.Path(sys.argv[2])
# Without this, a register such as menvcfg would have Sail's initial value, and the proof would leave out all others
text = re.sub(r"(?m)^ +sail_setup_reg_\w+ reg_init_\d+\(in_\w+\);\n", "", pathlib.Path(sys.argv[1]).read_text())
text = claims(repair(text), out)
(out / "spec.sv").write_text(text)
# rv32e.json gives memory at every address and PMP entries, which the core does not have.  No instruction here may read either.
if re.search(r"(?i)pmpcfg|pmpaddr|pma_regions|pmpCheck|pmaCheck", text):
    sys.exit("wrap.py: the export reads PMP entries or memory regions")
start = text.index("\nmodule sail_toplevel(")
top = text[start : text.index("endmodule", start)]


def has(name: str) -> bool:
    return f" {name};" in top


lines = [
    "module sail_state (input logic [31:0] Instr, output logic Ok, Load, Store, Same, output logic [31:0] PC, NextPC,",
    "  output logic [31:0] XIn[16], XOut[16], output logic [31:0] LoadWord, Adr, WData, output logic [2:0] Bytes);",
    "  logic Ret;",
    "  sail_toplevel sail_globals(.arg0(Instr), .sail_return(Ret));",
    "  assign Ok = Ret & ~sail_globals.sail_have_exception;",
]


def signal(port: str, name: str, default: str) -> None:
    """Connect a port to a signal of sail_toplevel if it exists, or to the default."""
    lines.append(f"  assign {port} = {'sail_globals.' + name if has(name) else default};")


def anyvalue(port: str, name: str, width: int) -> None:
    if has(name):
        lines.append(f"  assign {port} = sail_globals.{name};")
    else:
        free = f"Any_{name}"
        lines.append(f"  (* anyseq *) logic [{width - 1}:0] {free};")
        lines.append(f"  assign {port} = {free};")


anyvalue("PC", "in_PC", 32)
anyvalue("LoadWord", "in_mem_rword", 32)
signal("NextPC", "out_nextPC", "'x")
lines += ["  assign XIn[0] = '0;", "  assign XOut[0] = '0;"]
for i in range(1, 16):
    anyvalue(f"XIn[{i}]", f"in_x{i}", 32)
    signal(f"XOut[{i}]", f"out_x{i}", f"XIn[{i}]")
signal("Load", "out_mem_load", "1'b0")
signal("Store", "out_mem_store", "1'b0")
signal("Adr", "out_mem_adr", "'0")
signal("Bytes", "out_mem_bytes", "'0")
signal("WData", "out_mem_wdata", "'0")
# every other result of Sail: the CSRs, x16-x31, and what the ports above do not show
kept = []
for name, size in re.findall(r"(?m)^ +[^;()=]* out_(\w+)(?: \[(\d+)\])?;$", top):
    if name == "memory_writes" or any(re.search(rf"\bsail_globals\.out_{name};", line) for line in lines):
        continue                   # memory_writes is Sail's own memory, which --sv-nomem leaves out
    if not has(f"in_{name}") and not size:
        sys.exit(f"wrap.py: {name} has no value before the step")
    kept += [f"{name}[{i}]" for i in range(int(size))] if size else [name]
lines.append("  assign Same = " + " & ".join(f"(sail_globals.in_{n} == sail_globals.out_{n})" for n in kept) + ";")
lines.append("endmodule")
(out / "wrap.sv").write_text("\n".join(lines) + "\n")
