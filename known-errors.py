#!/usr/bin/env python3
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Print the known errors of the RTL of a core, which its statement leaves out.  The check.sh of a core calls this at its end.

Usage: known-errors.py <bugs directory of the core>

The directory has known-errors.txt and README.md.  Each line of known-errors.txt is an error:
  number ||| what happens ||| what the statement does about it ||| who reported it ||| link
"Who" is "reported by us", "reported by others" or "not reported".  The link is that of the issue or pull request, or "-" if there is none
or if it is not known here.  " fix " and a second link can follow, for a proposed or merged fix.  Fails if the list is missing, empty or malformed, or if README.md has other numbers or not all of the links.
A line can also be an observation, which is worth knowing but is not counted as an error:
  observation A ||| what happens ||| what the statement does about it ||| why it is not counted
README.md then has to describe "**Observation A.**", and no other observation.
"""

import pathlib
import re
import sys

REPORTED = ("reported by us", "reported by others", "not reported")


def fail(text: str) -> None:
    sys.exit(f"FAIL known errors of the RTL: {text}")


bugs = pathlib.Path(sys.argv[1])
try:
    lines = (bugs / "known-errors.txt").read_text().splitlines()
    readme = (bugs / "README.md").read_text()
except (OSError, UnicodeDecodeError) as problem:
    fail(str(problem))
errors, observations = [], []
for line in lines:
    if line.startswith("#") or not line.strip():
        continue
    fields = [field.strip() for field in line.split("|||")]
    if fields[0].startswith("observation"):
        if len(fields) != 4 or not all(fields) or not re.fullmatch(r"observation [A-Z]", fields[0]):
            fail(f"malformed line: {line}")
        observations.append((fields[0][-1], *fields[1:]))
        continue
    if len(fields) != 5 or not all(fields) or not re.fullmatch(r"[1-9]\d*", fields[0]):
        fail(f"malformed line: {line}")
    number, _, _, who, link = fields
    if who not in REPORTED or not re.fullmatch(r"-|https://\S+/\d+( fix https://\S+/\d+)?", link) or (who == "not reported" and link != "-") or (who == "reported by us" and link == "-"):
        fail(f"error {number} has to be one of {', '.join(REPORTED)}, with the link that fits")
    if set(re.findall(r"https://\S+", link)) - set(re.findall(r"https://[^\s)\]>]+", readme)):
        fail(f"README.md does not have every link of error {number}")
    errors.append((int(number), *fields[1:]))
if not errors:
    fail("the list is empty")
numbers = [error[0] for error in errors]
# a row of a table, or an entry of a numbered list with a bold title
described = [int(a or b) for a, b in re.findall(r"(?m)^(?:\| *(\d+) *\||(\d+)\. \*\*)", readme)]
if numbers != sorted(set(numbers)) or numbers != described:
    fail(f"the list has the numbers {numbers} and README.md has {described}")
letters, seen = [observation[0] for observation in observations], re.findall(r"\*\*Observation ([A-Z])\.\*\*", readme)
if letters != sorted(set(letters)) or letters != seen:
    fail(f"the list has the observations {letters} and README.md has {seen}")
print(f"== Known errors of the RTL: {len(errors)}.  The statement leaves out what they touch, so this result does not mean that the core is free of errors")
for number, effect, statement, who, link in errors:
    print(f"KNOWN ERROR {number}: {effect}  Statement: {statement}  {who[0].upper() + who[1:]}{'' if link == '-' and who == 'not reported' else ': ' + (link if link != '-' else 'link not recorded here')}")
for letter, effect, statement, why in observations:
    print(f"OBSERVATION {letter}, not counted as an error: {effect}  Statement: {statement}  Why not counted: {why}")
