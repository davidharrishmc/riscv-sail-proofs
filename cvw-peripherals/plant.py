#!/usr/bin/env python3
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Put one of the errors of planted/<list>.txt into a copy of this directory.

plant.py <copy of this directory> <list>            prints the names and their options
plant.py <copy of this directory> <list> <name>     changes the file; fails if the text to replace is not there
"""

import pathlib
import re
import sys

root = pathlib.Path(sys.argv[1])
text = (pathlib.Path(__file__).parent / "planted" / f"{sys.argv[2]}.txt").read_text()
entries = {}
for part in re.split(r"^### ", text, flags=re.M)[1:]:
    title, body = part.split("\n", 1)
    name, file, options, meaning = [x.strip() for x in title.split("|")]
    pairs = [tuple(x.split("\n+++ new\n")) for x in body.removesuffix("\n").split("--- old\n")[1:]]
    entries[name] = (file, options.split(), meaning, [(old, new.removesuffix("\n")) for old, new in pairs])
if len(sys.argv) == 3:
    for name, (_, options, _, _) in entries.items():
        print(name, *options)
    sys.exit()
file, options, _, pairs = entries[sys.argv[3]]
path = root / file
source = path.read_text()
for old, new in pairs:
    if old not in source:
        sys.exit(f"plant.py: the text to replace for {sys.argv[3]} is not in {file}")
    source = source.replace(old, new) if "all" in options else source.replace(old, new, 1)
path.write_text(source)
