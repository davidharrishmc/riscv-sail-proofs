#!/usr/bin/env python3
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Check that from_rtl.txt lists every signal inside the RTL that the specification machine takes, instead of computing the value.

Usage: from_rtl.py <directory with serv_refine.sv> <list>

These are the names dut.* in serv_refine.sv outside of its assertions.  An assertion may read any signal: it then says something about it.
The files that serv_refine.sv includes hold invariants and covers, which give names to many signals of the RTL.  If serv_refine.sv uses such a name outside of its
assertions, or if an included file assumes something about it, the signals behind it count too, also through several names.  A name there counts as depending on all
signals in the same assignment, block or instance, which can be too much but not too little.
The other files of the specification must not have a name dut.* at all.
The list has "signal ||| what the specification takes ||| what would show that it is wrong" on each line.
"""

import pathlib
import re
import sys

core = pathlib.Path(sys.argv[1])
ITEM = re.compile(r"(?m)^(?=\s*(?:assign|always\w*|logic|generate|for\s*\(genvar|\w+\s+\w+\s*\(\s*\.))")      # where a declaration, an assignment, a block or an instance begins
BLOCK = {"begin": 1, "end": -1, "function": 1, "endfunction": -1, "task": 1, "endtask": -1}
SIGNAL = r"\bdut\.[A-Za-z_][\w.]*"


def read(path: pathlib.Path) -> str:
    """Return a file without comments, assertions and covers."""
    text = re.sub(r"//[^\n]*|/\*.*?\*/", "", path.read_text(), flags=re.S)
    while match := re.search(r"\b(assert|cover)\s*\(", text):  # cut out each one, with the brackets that belong to it
        end, depth = match.end(), 1
        while depth:
            depth += {"(": 1, ")": -1}.get(text[end], 0)
            end += 1
        text = text[: match.start()] + text[end:]
    return text


def items(text: str) -> list[str]:
    """Return the assignments, blocks and instances of a file.  A block with everything in it is one item, so that its condition stays with declarations inside."""
    found, depth = [""], 0
    for piece in ITEM.split(text):
        found[-1 if depth else len(found) :] = [(found[-1] if depth else "") + piece]
        depth += sum(BLOCK[word] for word in re.findall(rf"\b({'|'.join(BLOCK)})\b", piece))
    return found


problems = [f"{path.name} reads the RTL" for path in sorted(core.glob("*.sv")) if path.name != "serv_refine.sv" and re.search(SIGNAL, read(path))]
text = read(core / "serv_refine.sv")
includes = [read(core / name) for name in re.findall(r'`include\s+"([^"]+)"', text)]
behind: dict[str, set[str]] = {}                              # name in an included file: what it depends on, signals of the RTL and other names
assumed: set[str] = set()                                    # what the assumptions there read
for item in (item for include in includes for item in items(include)):
    signals, plain = set(re.findall(SIGNAL, item)), re.sub(SIGNAL, "", item)
    names = set(re.findall(r"(?<![\w.'`])[A-Za-z_]\w*", plain))
    given = set(re.findall(r"([A-Za-z_]\w*)\s*(?:\[[^\]]*\]\s*)*<?=(?!=)", plain))
    for group in re.findall(r"\{([^{}]*)\}\s*<?=(?!=)", plain):
        given |= set(re.findall(r"[A-Za-z_]\w*", group))
    if re.search(r"\(\s*\.\w+", plain):                     # an instance: each name at its ports can be an output
        given |= names
    for target in given:
        behind.setdefault(target, set()).update(signals | names)
    if re.search(r"\bassume\b", plain):
        assumed |= signals | names
found = {signal: signal for signal in re.findall(SIGNAL, text)}
todo = [(name, name) for name in {*re.findall(r"(?<![\w.'`])[A-Za-z_]\w*", re.sub(SIGNAL, "", text)), *assumed} if name in behind or name.startswith("dut.")]
done = set()
while todo:
    name, first = todo.pop()
    if name.startswith("dut."):
        found.setdefault(name, f"{name}, through {first} of an included file")
    elif name not in done:
        done.add(name)
        todo += [(other, first) for other in behind.get(name, ())]
listed = set()
for line in pathlib.Path(sys.argv[2]).read_text().splitlines():
    if line and not line.startswith("#"):
        fields = line.split(" ||| ")
        if len(fields) != 3 or not all(field.strip() for field in fields) or fields[0] in listed:
            sys.exit(f"from_rtl.py: malformed or double: {line}")
        listed.add(fields[0])
problems += [f"not listed: {found[name]}" for name in sorted(set(found) - listed)] + [f"listed but not used: {name}" for name in sorted(listed - set(found))]
if problems or not found or len(includes) < 2:
    sys.exit("from_rtl.py: " + "; ".join(problems or ["nothing found"]))
print(f"from_rtl.py: the specification takes {len(found)} signals from the RTL, all listed; {len(includes)} included files read too")
