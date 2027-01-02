#!/usr/bin/env python3
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""A later search, which was chosen after the results of run.sh were known: the directed programs again, but with a reset about once in 64 cycles and not in 1024.

Usage: later.py <output directory> [patch...]

For each patch, without arguments those that only the induction showed: the same program and bench on the changed RTL and on the unchanged one.
"""

import importlib.util
import pathlib
import shutil
import subprocess
import sys

here = pathlib.Path(__file__).resolve().parent
out, names = pathlib.Path(sys.argv[1]).resolve(), sys.argv[2:] or ["reset_jump", "reset_rf_ready", "reset_misalign", "bufreg_early"]
found = {}
for kind in ("control", "patched"):
    sys.argv = ["search.py", str(out), kind]
    spec = importlib.util.spec_from_file_location(kind, here / "search.py")
    assert spec and spec.loader
    search = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(search)
    search.run.BENCH = search.replace(search.run.BENCH, "@HIT@", "r[5:0] == 6'h15")
    search.run.BENCH = search.replace(search.run.BENCH, "(dbus_cyc & r[3:0] == 4'd9)", "(dbus_cyc & r[4:0] == 5'd9)")  # as in the bench of the test
    for name in names:
        work = out / kind / name
        search.sim.copy(work)
        shutil.copytree(search.run.RTL, work / "rtl")
        if kind == "patched":
            subprocess.run(["patch", "-s", "-p1", "-d", work, "-i", here / f"patches/{name}.patch"], check=True)
        if error := search.sim.build(work, work / "rtl"):
            sys.exit(error)
        found[kind, name] = search.directed(work, name)
for name in names:
    print(f"{name}: {found['patched', name]} fails on the changed RTL, {found['control', name]} on the unchanged RTL")
