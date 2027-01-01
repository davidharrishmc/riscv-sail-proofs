#!/usr/bin/env python3
# Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
# Origin: cv32e40p-v1/proof/sail/config.py, adapted to cve2
"""Prepare the Sail configuration for the SystemVerilog export.

Usage: config.py <sail.json> <output.json> [flat]

flat changes the memory map: all 4 GiB are one region with the attributes of the first region of sail.json, which is executable
memory.  Sail needs a CLINT, as the source of time, and wants it in a region of type IOMemory, which matters only for page tables.
Its CLINT does not answer a hart with an ID of 4095 or more, so the hart has the ID 4095.  The interrupt generator is Sail's only
source of external interrupts, so it stays, and always answers.  Its 32 bytes move to 0x01000000, ordinary memory in sail.json.
<output.json>.stock is the same for the stock simulator, without the two changes below.

Two changes:
  - num_triggers is 1 instead of 0, because the backend cannot make a vector with no elements.  The export still has no
    triggers: Sdtrig is off, and the proof shows that no trigger code is reached
  - each element of memory.regions is copied to wally.region0, wally.region1, ..., because yosys-slang cannot read a list
"""

import json
import pathlib
import re
import sys

text = pathlib.Path(sys.argv[1]).read_text()
text = re.sub(r'("(?:\\.|[^"\\])*")|//[^\n]*', lambda m: m.group(1) or "", text)  # comments are not JSON
text, count = re.subn(r'"num_triggers"\s*:\s*0\b', '"num_triggers": 1', text)
if count != 1:
    sys.exit("config.py: num_triggers is not 0")
config = json.loads(text, strict=False)
if sys.argv[3:] == ["flat"]:
    memory = config["memory"]["regions"][0]
    memory["base"]["value"], memory["size"]["value"] = "0x0", hex(1 << 32)
    memory["attributes"]["mem_type"] = "IOMemory"
    config["memory"]["regions"] = [memory]
    config["platform"]["hartid"] = 4095
    config["platform"]["simple_interrupt_generator"]["base"] = 0x01000000
    stock = json.loads(json.dumps(config))
    stock["extensions"]["Sdtrig"]["num_triggers"] = 0
    pathlib.Path(sys.argv[2] + ".stock").write_text(json.dumps(stock, indent=1))
config["wally"] = {f"region{i}": region for i, region in enumerate(config["memory"]["regions"])}
pathlib.Path(sys.argv[2]).write_text(json.dumps(config, indent=1))
print(f"config.py: {len(config['wally'])} memory regions")
