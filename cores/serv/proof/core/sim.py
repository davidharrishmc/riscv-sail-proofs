# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Run a test bench on the RTL with the theorem beside it, in the simulator of Yosys.  needed.py and ../../planted-bugs/run.py use it."""

import os
import pathlib
import re
import shutil
import subprocess

here = pathlib.Path(__file__).resolve().parent


def replace(path: pathlib.Path, old: str, new: str) -> str:
    """Replace the only occurrence of a text in a file, and return an error."""
    text = path.read_text()
    if text.count(old) != 1:
        return f"ERROR: {path.name} has {text.count(old)} times {old!r}"
    path.write_text(text.replace(old, new))
    return ""


def build(work: pathlib.Path, rtl: pathlib.Path) -> str:
    """Build the theorem from work/core and an RTL directory, and return an error."""
    run = subprocess.run([work / "core/build.sh", work, rtl], env={**os.environ, "DEFS": ""}, capture_output=True, text=True)
    (work / "build.txt").write_text(run.stdout + run.stderr)
    return f"ERROR: build, see {work}/build.txt" if run.returncode else ""


def copy(work: pathlib.Path) -> None:
    """Start a new directory with a copy of the statement."""
    shutil.rmtree(work, ignore_errors=True)
    shutil.copytree(here, work / "core", ignore=shutil.ignore_patterns("__pycache__"))


def simulate(work: pathlib.Path, theorem: pathlib.Path, bench: str, signals: list[str], cycles: int, stop: bool = False) -> tuple[str, str]:
    """Return the first claim or assumption that fails, or an error, or nothing, and the log.  stop: end the run there.  The model of the MDU returns what the bench gives to AnyRes."""
    work.mkdir(parents=True, exist_ok=True)
    connect = "connect -set mdu.o_mdu_rd AnyRes"
    if stop:  # an error can make the core stop for good, and then Yosys removes signals that the bench reads
        wires = set(re.findall(r"^  wire .*\\(\S+)$", (theorem / "theorem.il").read_text(), re.M))
        for signal in set(signals) - wires:
            bench = re.sub(rf",\s*\.\\?{re.escape(signal)} ?\(\w+\)", "", bench)
        signals = [signal for signal in signals if signal in wires]
        connect = connect if "mdu.o_mdu_rd" in wires else ""
    (work / "bench.v").write_text(bench)
    (work / "sim.ys").write_text(f"""read_rtlil {theorem}/theorem.il
expose {' '.join('w:' + s for s in signals)}
delete t:$anyseq t:$anyconst
{connect}
setundef -undriven -zero
read_verilog {work}/bench.v
hierarchy -check -top bench
proc
flatten
opt_clean
sim -clock clk -zinit -n {cycles} {'-assert' if stop else ''} bench
""")
    run = subprocess.run(["timeout", "1200", "yosys", work / "sim.ys"], capture_output=True, text=True)
    log = run.stdout + run.stderr
    (work / "sim.log").write_text(log)
    failed = re.findall(r"(?:Assertion|Assumption) \S*?((?:thm|env)_\w+)\S* \(.*?\) failed", log)
    if (run.returncode or "End of script" not in log) and not (stop and failed):
        return f"ERROR: simulation, see {work}/sim.log", log
    if not failed and "failed" in log.lower():
        return f"ERROR: unexpected failure, see {work}/sim.log", log
    return (failed[0] if failed else "nothing"), log
