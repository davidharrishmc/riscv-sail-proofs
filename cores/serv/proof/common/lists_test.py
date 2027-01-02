#!/usr/bin/env python3
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Show that ports.py and from_rtl.py can fail: change one line of a list or of the source at a time, and each time they have to name the mistake.

Usage: lists_test.py <output of ../core/check.sh> <output of ../units/check.sh>
"""

import pathlib
import subprocess
import sys
import tempfile

here = pathlib.Path(__file__).resolve().parent
core, units = sys.argv[1:3]
FLAT = tempfile.TemporaryDirectory()
CORE = [f"{core}/dut.json", f"{FLAT.name}/core.json", "serv_refine", "dut", "core"]
MDU = [f"{units}/mdu/dut.json", f"{FLAT.name}/mdu.json", "mdu_equiv", "dut", "mdu"]
for design, name in ((f"{core}/refine.il", "core"), (f"{units}/mdu/design.il", "mdu")):
    subprocess.run(["yosys", "-q", "-p", f"read_rtlil {design}; json -o {FLAT.name}/{name}.json"], check=True)
SOURCE = here / "../core/serv_refine.sv"
# what is wrong: script and its design, text, its replacement (of the list, or of the source for "source"), what the message has to say
CASES = {
    "the unchanged list of the core": (CORE, "", "", ""),
    "the unchanged list of the MDU": (MDU, "", "", ""),
    "the unchanged list of values from the RTL": ("list", "", "", ""),
    "an input without a line": (CORE, "core ||| i_timer_irq |||", "other ||| i_timer_irq |||", "not listed: i_timer_irq"),
    "an output without a line": (CORE, "core ||| o_dbus_we |||", "other ||| o_dbus_we |||", "not listed: o_dbus_we"),
    "a port that does not exist": (CORE, "core ||| clk |||", "core ||| clock |||", "no such port: clock"),
    "an output as an input": (CORE, "o_mdu_valid ||| out", "o_mdu_valid ||| in", "o_mdu_valid is not an input"),
    "a claim that does not exist": (CORE, "in ||| thm_int |||", "in ||| thm_irq |||", "no claim or assumption thm_irq"),
    "a claim that does not read the port": (CORE, "in ||| env_drdata |||", "in ||| env_iack |||", "env_iack does not read it"),
    "the same for the result of the MDU": (CORE, "env_mdu ||| its value without i_ext_ready", "thm_mduready ||| its value without i_ext_ready", "i_ext_rd: thm_mduready does not read it"),
    "a port without a claim and without a remark": (CORE, "env_dack ||| -", "- ||| -", "neither a claim nor a remark"),
    "the result of the MDU without its claim": (MDU, "out ||| step6_thm |||", "out ||| step1_thm_ready |||", "step1_thm_ready does not read it"),
    "a value from the RTL without a line": ("list", "dut.cpu.trap |||", "# |||", "not listed: dut.cpu.trap"),
    "a line without a value from the RTL": ("source", "assign Ack  = dut.cpu.wb_ibus_ack;", "assign Ack  = 1'b0;", "listed but not used: dut.cpu.wb_ibus_ack"),
    "one more value from the RTL": ("source", "logic        Boot;", "logic Jump; assign Jump = dut.cpu.jump; logic Boot;", "not listed: dut.cpu.jump"),
}
failed = False
for name, (design, old, new, wanted) in CASES.items():
    files = {"ports": here / "../ports.txt", "list": here / "../from_rtl.txt", "source": SOURCE}
    changed = design if isinstance(design, str) else "ports"
    with tempfile.TemporaryDirectory() as tmp:
        text = files[changed].read_text()
        if old and text.count(old) != 1:
            sys.exit(f"FAIL lists_test.py: {text.count(old)} times {old!r}")
        files[changed] = pathlib.Path(tmp) / changed
        files[changed].write_text(text.replace(old, new) if old else text)
        command = [here / "from_rtl.py", files["source"], files["list"]] if isinstance(design, str) else [here / "ports.py", *design, files["ports"]]
        run = subprocess.run([sys.executable, *command], capture_output=True, text=True)
    good = (run.returncode != 0 and wanted in run.stderr) if wanted else run.returncode == 0
    failed |= not good
    print(f"{'FAIL' if not good else 'CAUGHT' if wanted else 'PASS'} {name}{': ' + run.stderr.strip()[:200] if wanted or not good else ''}")
sys.exit(failed)
