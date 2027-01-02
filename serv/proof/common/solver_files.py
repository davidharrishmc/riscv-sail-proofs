#!/usr/bin/env python3
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Run cv32e40p-v1/proof/common/solver_files.py with ../assumptions.txt of SERV: it takes the lists next to the file name that it is given.

Before that, look at every design that a solver read: an assumption of the list must not have a condition that is not in its text.
../common/assumptions.py checks this for the designs of SERV.  The comparisons of cv32e40p-v1 that run for SERV too are checked only here.
"""

import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).parent))
from assumptions import ROOT, scan  # noqa: E402

listed = {" ||| ".join(line.split(" ||| ")[1:4]) for line in (ROOT / "assumptions.txt").read_text().splitlines() if line and not line.startswith("#")}
out = pathlib.Path(sys.argv[1]).resolve()
designs = [smt2.with_suffix(".il") for smt2 in out.rglob("*.smt2") if not any("mut" in part for part in smt2.relative_to(out).parts)]
bad = [f"{path.relative_to(out)}: {item}" for path in designs if path.is_file() for item in scan(str(path))[1] if item in listed]
if bad or not designs:
    sys.exit("\n".join(["solver_files.py: assumptions of the list that hold only under another condition, or no design:", *bad]))
template = pathlib.Path(__file__).resolve().parents[3] / "cv32e40p-v1/proof/common/solver_files.py"
exec(compile(template.read_text(), __file__, "exec"))
