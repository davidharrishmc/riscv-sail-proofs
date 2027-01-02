#!/usr/bin/env python3
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Show that ports.py and from_rtl.py can fail: change a list or the source in one place at a time, and each time they have to name the mistake.

Usage: lists_test.py <output of ../core/check.sh> <output of ../units/check.sh>
"""

import pathlib
import shutil
import subprocess
import sys
import tempfile

here = pathlib.Path(__file__).resolve().parent
core, units = (pathlib.Path(argument).resolve() for argument in sys.argv[1:3])
SOURCE = (here / "../core").resolve()
PORTS, FROM_RTL, REFINE, INV = "ports.txt", "from_rtl.txt", "serv_refine.sv", "serv_inv.svh"
ADR = "dbus_adr[1:0] == 2'b00 & (E.Fence"
# what is wrong: the design for ports.py, or from_rtl.py; the changes, each with the file, the text and its replacement; what the message has to say
CASES = {
    "the unchanged list of the core": ("core", [], ""),
    "the unchanged list of the MDU": ("mdu", [], ""),
    "the unchanged list of values from the RTL": ("from_rtl", [], ""),
    "an input without a line": ("core", [(PORTS, "core ||| i_timer_irq |||", "other ||| i_timer_irq |||")], "not listed: i_timer_irq"),
    "an output without a line": ("core", [(PORTS, "core ||| o_dbus_we |||", "other ||| o_dbus_we |||")], "not listed: o_dbus_we"),
    "a port that does not exist": ("core", [(PORTS, "core ||| clk |||", "core ||| clock |||")], "no such port: clock"),
    "an output as an input": ("core", [(PORTS, "o_mdu_valid ||| out", "o_mdu_valid ||| in")], "o_mdu_valid is not an input"),
    "a claim that does not exist": ("core", [(PORTS, "in ||| thm_int |||", "in ||| thm_irq |||")], "no claim or assumption thm_irq"),
    "a claim that does not read the port": ("core", [(PORTS, "in ||| env_drdata |||", "in ||| env_iack |||")], "env_iack does not read it"),
    "the same for the result of the MDU": ("core", [(PORTS, "env_mdu ||| its value without i_ext_ready", "thm_mduready ||| its value without i_ext_ready")], "i_ext_rd: thm_mduready does not read it"),
    "a port without a claim and without a remark": ("core", [(PORTS, "env_dack ||| -", "- ||| -")], "neither a claim nor a remark"),
    "the result of the MDU without its claim": ("mdu", [(PORTS, "out ||| step6_thm |||", "out ||| step1_thm_ready |||")], "step1_thm_ready does not read it"),
    "thm_adr without bits 1:0": ("core", [(REFINE, "assert (" + ADR, "assert ((E.Fence")], "o_dbus_adr: thm_adr does not read its bits 0, 1"),
    "thm_rstfirst without bits 1:0": ("core", [(REFINE, "dbus_we == E.Store & dbus_adr[1:0] == 2'b00 &", "dbus_we == E.Store &")], "o_dbus_adr: thm_rstfirst does not read its bits 0, 1"),
    "thm_iadr without bits 1:0": ("core", [(REFINE, "ibus_adr == (Fetched[0] ? PC4 : SpecPC)", "ibus_adr[31:2] == (Fetched[0] ? PC4[31:2] : SpecPC[31:2])")], "o_ibus_adr: thm_iadr does not read its bits 0, 1"),
    "thm_sel through a sum that drops its upper bits": ("core", [(REFINE, "assert (dbus_sel == E.Strb);", "assert (2'(dbus_sel + 4'd1) == 2'(E.Strb + 4'd1));")], "o_dbus_sel: thm_sel does not read its bits 2, 3"),
    "thm_sel through a choice of three without its bit 3": ("core", [(REFINE, "  always_comb if (Live) begin\n    // fetches:", "  logic [3:0] Chosen;\n  always_comb case (F3)\n    3'd0: Chosen = dbus_sel;\n    3'd1: Chosen = E.Strb;\n    3'd2: Chosen = ~dbus_sel;\n    default: Chosen = 4'd0;\n  endcase\n  always_comb if (Live) begin\n    // fetches:"),
        (REFINE, "assert (dbus_sel == E.Strb);", "assert (Chosen[2:0] == E.Strb[2:0]);")], "o_dbus_sel: thm_sel does not read its bits 3"),
    "a value from the RTL without a line": ("from_rtl", [(FROM_RTL, "dut.cpu.trap |||", "# |||")], "not listed: dut.cpu.trap"),
    "a line without a value from the RTL": ("from_rtl", [(REFINE, "assign Ack  = dut.cpu.wb_ibus_ack;", "assign Ack  = 1'b0;")], "listed but not used: dut.cpu.wb_ibus_ack"),
    "one more value from the RTL": ("from_rtl", [(REFINE, "logic        Boot;", "logic Jump; assign Jump = dut.cpu.jump; logic Boot;")], "not listed: dut.cpu.jump"),
    "the same through a name in an included file": ("from_rtl", [(INV, "  logic [5:0] K1;", "  logic CoreInt; assign CoreInt = dut.cpu.new_irq;\n  logic [5:0] K1;"),
        (REFINE, "assign TakeInt = IrqQ & S.MIE & S.MTIE;", "assign TakeInt = CoreInt;")], "not listed: dut.cpu.new_irq, through CoreInt"),
    "the same through two names and a block": ("from_rtl", [(INV, "  logic [5:0] K1;", "  logic CoreInt, Other;\n  always_comb if (dut.cpu.new_irq) begin\n    Other = 1;\n  end\n  assign CoreInt = Other;\n  logic [5:0] K1;"),
        (REFINE, "assign TakeInt = IrqQ & S.MIE & S.MTIE;", "assign TakeInt = CoreInt;")], "not listed: dut.cpu.new_irq, through CoreInt"),
    "the same through the condition of a block with a declaration in it": ("from_rtl", [(INV, "  logic [5:0] K1;", "  logic CoreInt;\n  always_comb if (dut.cpu.new_irq) begin\n    logic Other;\n    Other = 1;\n    CoreInt = Other;\n  end else CoreInt = 0;\n  logic [5:0] K1;"),
        (REFINE, "assign TakeInt = IrqQ & S.MIE & S.MTIE;", "assign TakeInt = CoreInt;")], "not listed: dut.cpu.new_irq, through CoreInt"),
    "a value from the RTL in another file": ("from_rtl", [("serv_priv.sv", "assign Adr = Instr[31:20];", "assign Adr = serv_refine.dut.cpu.trap ? '0 : Instr[31:20];")], "serv_priv.sv reads the RTL"),
}


def check(kind: str, changes: list[tuple[str, str, str]], work: pathlib.Path) -> subprocess.CompletedProcess[str]:
    """Change a copy of the files and run the check on it."""
    shutil.copytree(SOURCE, work / "core", ignore=shutil.ignore_patterns("__pycache__"))
    for name in (PORTS, FROM_RTL):
        shutil.copy(here / ".." / name, work / name)
    for name, old, new in changes:
        path = work / name if name in (PORTS, FROM_RTL) else work / "core" / name
        text = path.read_text()
        if text.count(old) != 1:
            sys.exit(f"FAIL lists_test.py: {text.count(old)} times {old!r}")
        path.write_text(text.replace(old, new))
    if kind == "from_rtl":
        command = [here / "from_rtl.py", work / "core", work / FROM_RTL]
    elif kind == "mdu":
        command = [here / "ports.py", units / "mdu/dut.json", units / "mdu/ties.json", "mdu_equiv", "dut", "mdu", work / PORTS]
    else:
        design = core / "ties.json"
        if any(name == REFINE for name, *_ in changes):      # elaborate the changed statement in the same way
            design = work / "ties.json"
            script = (core / "build1.ys").read_text().split("json -o ")[0].replace(f"{SOURCE}/", f"{work}/core/").replace(f"-I {SOURCE} ", f"-I {work}/core ")
            (work / "build.ys").write_text(script + f"json -o {design} serv_refine\n")
            if f"{work}/core/{REFINE}" not in script or f"-I {work}/core " not in script or subprocess.run(["yosys", "-q", work / "build.ys"], capture_output=True).returncode:
                sys.exit("FAIL lists_test.py: the changed statement does not build")
        command = [here / "ports.py", core / "dut.json", design, "serv_refine", "dut", "core", work / PORTS]
    return subprocess.run([sys.executable, *command], capture_output=True, text=True)


failed = False
for name, (kind, changes, wanted) in CASES.items():
    with tempfile.TemporaryDirectory() as tmp:
        run = check(kind, changes, pathlib.Path(tmp).resolve())
    good = (run.returncode != 0 and wanted in run.stderr) if wanted else run.returncode == 0
    failed |= not good
    print(f"{'FAIL' if not good else 'CAUGHT' if wanted else 'PASS'} {name}{': ' + run.stderr.strip()[:200] if wanted or not good else ''}")
sys.exit(failed)
