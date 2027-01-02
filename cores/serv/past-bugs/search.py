#!/usr/bin/env python3
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Put one past bug into a copy of the RTL of SERV, and look whether the proof of ../proof/core notices it.  run.sh calls this.

Usage: search.py <output directory> <patch or control> [name of a planted error, instead of a patch]

1. random:    the random programs of ../planted-bugs/run.py run on the changed RTL with the theorem beside it, from reset, in the simulator of Yosys.
2. directed:  if these show nothing, the program of ../past-bugs/sim/sim.py for this bug does, in a loop, with interrupts and resets of one cycle at any time,
               and ones in the memory of x0.
3. induction: the induction of ../proof/core, as in its check.sh.
The control, which is the unchanged RTL, runs all random programs, the directed programs of all bugs, and the induction.
An assumption (env_*) that fails first is not a catch, and the search goes on.
Prints one line: patch, random, directed, induction, seconds, CPU seconds, largest process in kB.
"""

import importlib.util
import pathlib
import re
import resource
import shutil
import subprocess
import sys
import time

here = pathlib.Path(__file__).resolve().parent
LOOP = 300                                                   # instructions of a directed run


def module(name: str, path: pathlib.Path) -> object:
    """Load a script that is not in a package."""
    spec = importlib.util.spec_from_file_location(name, path)
    assert spec and spec.loader
    loaded = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(loaded)
    return loaded


out, name = pathlib.Path(sys.argv[1]).resolve(), sys.argv[2]
planted = sys.argv[3] if len(sys.argv) > 3 else ""
sys.argv = ["run.py", str(out)]
run = module("planted", here / "../planted-bugs/run.py")
cases = module("cases", here / "sim/sim.py")
sim = run.sim


def replace(text: str, old: str, new: str) -> str:
    assert text.count(old) == 1, old
    return text.replace(old, new)


def directed(work: pathlib.Path, which: str) -> str:
    """Simulate the program for a bug in a loop.  The bench gives the instructions in this order, whatever the PC is."""
    words = [word for _, word in sorted((cases.CASES | cases.SWEEP)[which][0].items())]
    words = (words * (LOOP // len(words) + 1))[:LOOP]
    bench = run.bench(words)
    bench = replace(bench, "start ? r[13:12] :", "start ? 2'd0 :")                          # a reset takes one cycle
    bench = replace(bench, "    if (r[16:15] == 0) irq <= r[9:8] == 0;\n", "    if (r[13:9] == 5'd3) irq <= ~irq;\n")  # the line changes at any time
    folder = work / f"directed_{which}"
    folder.mkdir()
    (folder / "bench.v").write_text(bench)
    (folder / "sim.ys").write_text(f"""read_rtlil {work}/theorem.il
expose {' '.join('w:' + s for s in run.SIGNALS)}
delete t:$anyseq t:$anyconst
connect -set mdu.o_mdu_rd AnyRes
setundef -undriven -zero
select -assert-count 16 w:dut.rf_ram.memory??? w:dut.rf_ram.memory?1[012345]?
setattr -set init 2'b11 w:dut.rf_ram.memory??? w:dut.rf_ram.memory?1[012345]?
read_verilog {folder}/bench.v
hierarchy -check -top bench
proc
flatten
opt_clean
sim -clock clk -zinit -n {52 * LOOP} {'' if name == 'control' else '-assert'} bench
""")
    done = subprocess.run(["timeout", "1200", "yosys", folder / "sim.ys"], capture_output=True, text=True)
    log = done.stdout + done.stderr
    (folder / "sim.log").write_text(log)
    failed = re.findall(r"(?:Assertion|Assumption) \S*?((?:thm|env)_\w+)\S* \(.*?\) failed", log)
    if not failed and (done.returncode or "End of script" not in log or "failed" in log.lower()):
        return f"ERROR: see {folder}"
    if name == "control":
        return "nothing" if not failed and len(re.findall("EVENT done", log)) >= 100 else f"ERROR: {failed[:1]}, see {folder}"
    return failed[0] if failed else "nothing"


def main() -> None:
    start, work = time.time(), out / (planted or name)
    sim.copy(work)
    shutil.copytree(run.RTL, work / "rtl")
    if planted:
        file, old, new, _ = run.BUGS[planted]
        if error := sim.replace(work / "rtl" / file, old, new):
            sys.exit(error)
    elif name != "control":
        subprocess.run(["patch", "-s", "-p1", "-d", work, "-i", here / f"patches/{name}.patch"], check=True)
    if error := sim.build(work, work / "rtl"):
        sys.exit(error)
    random = "nothing"
    for seed, words, bench in run.runs():
        failed, _ = sim.simulate(work / f"run{seed}", work, bench, run.SIGNALS, 52 * len(words), name != "control")
        if failed != "nothing":
            random = f"{failed} in run {seed}"
        if failed.startswith(("thm_", "ERROR")):
            break
    if name == "control":
        found = {which: directed(work, which) for which in cases.CASES | cases.SWEEP}
        own = "; ".join(f"{a} {b}" for a, b in found.items() if b != "nothing") or f"nothing in {len(found)} programs"
    else:
        own = "-" if random.startswith("thm_") else directed(work, name)
    proof = run.induction(work)
    used = resource.getrusage(resource.RUSAGE_CHILDREN)
    print("\t".join([planted or name, random, own, proof, f"{time.time() - start:.0f}", f"{used.ru_utime + used.ru_stime:.0f}", f"{used.ru_maxrss // (1024 if sys.platform == 'darwin' else 1)}"]), flush=True)


if __name__ == "__main__":
    main()
