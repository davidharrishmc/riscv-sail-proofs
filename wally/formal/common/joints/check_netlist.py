#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Check a netlist just before write_smt2, for things that write_smt2 gives another meaning, or that make a proof weaker than its text.

Usage: check_netlist.py <design.il>... [--starts <file>] [--also <file>] [--list] [-j jobs]

  SIZE   A memory whose number of rows is not 2^(address bits of its ports).  write_smt2 makes an array with a row for every address, so a row that
         does not exist in the RTL could be written and read back.  Such a memory needs memory_map, which makes registers.
  X      A constant x, z or don't care at a pin or a signal.  write_smt2 makes it 0.  setundef -anyseq must come after the last pass that makes one.
  START  A register or a memory with a value at the start, if no line of the files matches "<module>/<name> = <value>".  The proof holds only for this value.
         The files have regular expressions, one in each line, and # for comments.  Each line of --starts must match something in one of the designs; those of
         --also need not.
Exits 1 if it finds one.  --list prints all memories and start values.  It reads the text of write_rtlil line by line, and stops at a line that it does not know.
"""

import argparse
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

ap = argparse.ArgumentParser()
ap.add_argument("design")
ap.add_argument("more", nargs="*")
ap.add_argument("--starts")
ap.add_argument("--also")
ap.add_argument("-j", type=int, default=1)
ap.add_argument("--used", action="store_true", help="print the lines of --starts that match, and do not ask for the others")
ap.add_argument("--list", action="store_true")
args = ap.parse_args()


def lines(path):
    if not path:
        return []
    with open(path, encoding="utf-8") as f:
        return [line.strip() for line in f if line.strip() and not line.startswith("#")]


needed, allowed = set(lines(args.starts)), lines(args.starts) + lines(args.also)
if args.more:
    options = [f"--{o}={v}" for o, v in (("starts", args.starts), ("also", args.also)) if v] + ["--list"] * args.list
    with ThreadPoolExecutor(args.j) as pool:
        runs = list(
            pool.map(
                lambda d: subprocess.run([sys.executable, "-I", __file__, d, "--used", *options], capture_output=True, text=True, check=False),
                [args.design, *args.more],
            )
        )
    for r in runs:
        needed -= {line[5:] for line in r.stdout.splitlines() if line.startswith("USED ")}
        if r.returncode or args.list:
            print("\n".join(line for line in (r.stdout + r.stderr).splitlines() if not line.startswith("USED ")))
    for a in sorted(needed):
        print(f"START no start value matches {a}")
    failed = sum(r.returncode != 0 for r in runs)
    print(f"{len(runs)} netlists, {failed} with faults")
    sys.exit(bool(failed or needed))
unused, bad, count = needed.copy(), [], {"memories": 0, "starts": 0, "signals": 0, "cells": 0}
LOOSE = re.compile(r"(?<![\w\\$.])\d+'s?[01xzm-]*[xzm-]")
memories, ports, module, cell, init = {}, [], None, None, None


TOKEN = re.compile(r"\{|\}|\[(\d+)(?::(\d+))?\]|(\d+)'s?([01xzm-]*)|(-?\d+)(?=\s|$)|([\\$]\S+)")
loose = False  # a signal has an x somewhere


def number(text):
    m = re.fullmatch(r"(?:\d+'s?([01]+)|(-?\d+))", text)
    if not m:
        sys.exit(f"{args.design}: line {n}: not a number: {text}")
    return int(m[1], 2) if m[1] else int(m[2])


def loose_bits():
    """the bits with x, z or m that a cell reads through a signal.  A signal gets its bits from the connect lines outside of the cells"""
    width, equal, pins = {}, [], []
    with open(args.design, encoding="utf-8") as f:
        inside = False
        for line in f:
            w = line.partition("  # ")[0].split()
            if not w or w[0] not in ("wire", "cell", "connect", "end"):
                continue
            if w[0] == "wire":
                width[w[-1]] = int(w[w.index("width") + 1]) if "width" in w else 1
            elif w[0] == "connect":
                (pins if inside else equal).append(line.partition("  # ")[0].strip()[8:])
            else:
                inside = w[0] == "cell"

    def bits(text):
        found = []  # one list for each part, the lowest bit first
        for m in TOKEN.finditer(text):
            if m[6]:
                found.append([(m[6], i) for i in range(width.get(m[6], 0))])
            elif m[1]:
                high, low = int(m[1]), int(m[2] or m[1])
                found[-1] = found[-1][low : high + 1]
            elif m[3]:
                value = m[4] or "x"
                found.append(list(reversed(value.rjust(int(m[3]), value[0] if value[0] in "xzm-" else "0"))))
            elif m[5]:
                found.append(["0"] * 32)
        return [b for part in reversed(found) for b in part]

    bad_bits, before = set(), -1
    pairs = []
    for text in equal:
        if text.startswith("{"):
            left, right = text[: text.index("}") + 1], text[text.index("}") + 1 :]
        else:
            m = re.match(r"\S+( \[[\d:]+\])?", text)
            left, right = m[0], text[m.end() :]
        a, b = bits(left), bits(right)
        if len(a) != len(b):
            sys.exit(f"{args.design}: {len(a)} and {len(b)} bits: connect {text[:80]}")
        pairs += zip(a, b)
    while len(bad_bits) != before:
        before = len(bad_bits)
        bad_bits.update(a for a, b in pairs if b in bad_bits or (isinstance(b, str) and b in "xzm-"))
    names = {name for name, _ in bad_bits}
    hits = [(b, text) for text in pins if any(name in text for name in names) for b in bits(text.partition(" ")[2]) if b in bad_bits]
    return [f"X a cell reads bit {i} of {name}: {text[:60]}" for (name, i), text in hits]


def start(name, value):
    count["starts"] += 1
    if args.list:
        print(f"start value {name} = {value[:60]}")
    if not (found := [a for a in allowed if re.search(a, f"{name} = {value}")]):
        bad.append(f"START {name} = {value[:60]}")
    unused.difference_update(found)


def size(name, rows, offset, bits):
    count["memories"] += 1
    if args.list:
        print(f"memory {name}: {rows} rows from {offset}, addresses of {bits} bits")
    if offset or rows != 2**bits:
        bad.append(f"SIZE {name}: rows {offset} to {offset + rows - 1}, addresses of {bits} bits")


def end_cell():
    kind, name, par, pins = cell
    if kind.startswith(("$memrd", "$memwr", "$meminit")):
        memid = par["MEMID"].strip(chr(34)).lstrip(chr(92))
        if kind.startswith("$meminit"):
            start(f"{module}/{memid}", "contents")
        else:
            ports.append((memid, number(par["ABITS"])))
    elif kind in ("$mem", "$mem_v2"):
        size(f"{module}/{par['MEMID']}", number(par["SIZE"]), number(par["OFFSET"]), number(par["ABITS"]))
        if not re.fullmatch(r"(\d+')?x+", par["INIT"]):
            start(f"{module}/{par['MEMID']}", par["INIT"])


def end_module():
    for name, (rows, offset) in memories.items():
        if used := [bits for memid, bits in ports if memid == name]:
            size(f"{module}/{name}", rows, offset, max(used))
    if missing := {memid for memid, _ in ports} - set(memories):
        sys.exit(f"{args.design}: no memory {sorted(missing)[0]}")
    memories.clear()
    ports.clear()


def words(text):
    """the words of a line; a name that Yosys writes as a number has the real one in a comment behind it"""
    text, _, name = text.partition("  # ")
    found = text.split()
    return found[:-1] + [name.lstrip("\\")] if name else [w.lstrip("\\") for w in found]


names = 0  # 1 in the block metadata, 2 in the block twines inside
with open(args.design, encoding="utf-8") as f:
    for n, line in enumerate(f, 1):
        word, _, rest = line.strip().partition(" ")
        if not word or word.startswith("#") or word in ("autoidx", "src"):
            continue
        if word in ("metadata", "twines"):
            names += 1
            continue
        if names:
            names -= word == "end"
            continue
        if word == "attribute":
            name, _, value = rest.partition(" ")
            if name == "\\init" and re.search(r"[01]", value.partition("'")[2] or value):
                init = value
        elif word == "module":
            module = words(rest)[-1]
        elif word == "wire":
            count["signals"] += 1
            if init is not None:
                start(f"{module}/{words(rest)[-1]}", init)
            init = None
        elif word == "memory":
            p = words(rest)
            opt = dict(zip(p[:-1:2], p[1:-1:2]))
            memories[p[-1]] = int(opt.get("size", 1)), int(opt.get("offset", 0))
        elif word == "cell":
            kind, name = words(rest)
            count["cells"] += 1
            cell = kind, name, {}, {}
        elif word == "parameter":
            p = rest.split(" ", 2)
            if p[0] in ("signed", "real"):
                p = p[1:]
            if cell:
                cell[2][p[0].lstrip("\\")] = " ".join(p[1:])
        elif word == "connect":
            pin, _, value = rest.partition("  # ")[0].partition(" ")
            m = LOOSE.search(value)
            if cell:
                if m:
                    bad.append(f"X {module}/{' '.join(cell[:2])} {pin}: {m[0][:40]}")
            elif m:
                loose = True
        elif word == "end":
            if cell:
                end_cell()
                cell = None
            else:
                end_module()
        elif word == "process":
            sys.exit(f"{args.design}: line {n}: a process; run proc first")
        else:
            sys.exit(f"{args.design}: line {n}: unknown text: {line[:80]}")
if loose:
    bad += loose_bits()
if args.used:
    for a in sorted(needed - unused):
        print(f"USED {a}")
else:
    bad += [f"START no start value matches {a}" for a in sorted(unused)]
for b in bad[:40]:
    print(b)
if len(bad) > 40:
    print(f"... {len(bad)} in all")
print(f"{args.design}: {len(bad)} faults; " + ", ".join(f"{v} {k}" for k, v in count.items()))
sys.exit(bool(bad))
