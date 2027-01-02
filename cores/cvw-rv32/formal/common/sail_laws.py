#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Add to the SystemVerilog that Sail generates what Sail's types say about the lengths of vectors, as claims.  A comparison proves them with its own claims.

Usage: sail_laws.py <spec.sv>      changes the file, and prints how many claims it added
From Python: add(text) gives the new text and the counts of the claims.  Call it after all repairs, and before the instances get other names.

A sail_bits has the length sb_size and the bits sb_bits.  Sail compares or joins two vectors only if both have the type bits('n), with the same 'n.
  law_same   two vectors that are compared, or joined bit by bit, have the same length
  law_fits   a vector that is made has no bit beyond its length
  law_path   see below
They are never assumptions.

The text computes both sides of each branch, and a side that is not taken can break a law.  So law_same and law_fits hold under the condition of their path,
which the zphi before the statement give, if the export has them all.  law_on carries it to the function that is called.
A condition that is too narrow would hide a fault.  Sail itself gives the condition at each of its assertions, and at each call of a function with one, and law_path
claims that the one from the zphi is no narrower there.  Where the script cannot tell the path, the claim has no condition, which is stronger.
"""

import bisect
import re
import sys

import sail_versions

COMPARED = re.compile(r"\((\w+)\.sb_size [!=]= (\w+)\.sb_size\)")
JOINED = re.compile(r"\b(\w+)\.sb_bits (?:[-+&|^]|<<|>>) (\w+)\.sb_bits\b")
MADE = re.compile(r"(?m)^\s*(?:assign )?(\w+) = (?:'\{(?!\{? *default)|\w+\()")
PHI = re.compile(r"\b(zphiz3\d+) = ([^;]*);")
CALL = re.compile(r"(?ms)^( +)(\w+) (z?inst_\d+_\w+)\(([^;]*)\);$")
RUN = re.compile(r"(?:\s*\bzphiz3\d+ = [^;]*;)+")
NEXT = re.compile(r"(?:(?!\s*\bzphiz3\d+ = |\n    end;)[^;]*;)*")  # the statements up to the next zphi
COPY = re.compile(r"\b(\w+?)_\d+ = \1_\d+;")
ASSERTED = re.compile(r"\b(?:if|assert) \((?=\(!(\(zassert_reachablez3 && .*?\)|zassert_reachablez3)\)+ \|\| \(!zassert_reachablez3\) \|\| )")
BLOCK = re.compile(r"(?m)^    always_comb begin$")
REACHED = "zassert_reachablez3"


class Paths:
    """The condition of the path at a position in the text of a module.

    Before the statements of a block stands one zphi for each way into it, and before those, the zphi of blocks without statements.  A block with more than one
    way starts with statements that join versions, which name the ways, or copy a version that is the same on all of them.  In the second case all zphi in front
    count, which gives a wider condition and so a stronger claim."""

    def __init__(self, body, all_there):
        self.starts, self.conditions = [], []
        for m in RUN.finditer(body) if all_there else ():
            phis = [p[1] for p in PHI.finditer(m[0])]
            rest = NEXT.match(body, m.end())
            used = [phis.index(p) for p in re.findall(r"\b(zphiz3\d+)\b", rest[0]) if p in phis] if rest else []
            self.starts.append(m.end())
            if used:
                phis = phis[min(used) :]
            elif not rest or not COPY.search(rest[0]):
                phis = phis[-1:]
            self.conditions.append("(" + " || ".join(phis) + ")")

    def at(self, position):
        i = bisect.bisect_right(self.starts, position)
        return self.conditions[i - 1] if i else None


def places_of(calls, blocks, body, modules):
    """For each call, the numbers i for which it can stand between always_comb i and the next one.

    Sail writes the calls in their order, and starts a new always_comb after a call if there are statements in between.  So the places only go up, and each has
    a call.  A call comes after the statements that give its arguments, and before those that use its results."""
    last, n = len(blocks) - 2, len(calls)
    if last < 0:
        return [[] for _ in calls]
    given, used = {}, {}
    for block, start in enumerate(blocks):
        part = body[start : blocks[block + 1] if block < last + 1 else len(body)]
        for name in re.findall(r"(?m)^\s*(\w+)(?:\.\w+|\[\w+\])* = ", part):
            given[name] = block
        for name in set(re.findall(r"\w+", part)):
            used.setdefault(name, block)
    low, high = [], []
    for k, call in enumerate(calls):
        arguments = [a.strip() for a in sail_versions.split(call[4], ",")] if call[4].strip() else []
        outputs = [out for _, out in modules[call[2]].ports] if call[2] in modules else [False] * len(arguments)
        first = max([given.get(s, 0) for a, out in zip(arguments, outputs) if not out for s in re.findall(r"\w+", a)], default=0)
        final = min([used[a] - 1 for a, out in zip(arguments, outputs) if out and a in used], default=last)
        low.append(max(first, last - (n - 1 - k), low[-1] if low else 0))
        high.append(min(final, k, last))
    for k in range(n - 2, -1, -1):
        high[k] = min(high[k], high[k + 1])
    return [range(a, b + 1) if a <= b else range(last + 1) for a, b in zip(low, high)]


def add(text):
    modules = sail_versions.read(text)
    callers = {}
    for name, m in modules.items():
        for call in CALL.finditer(m.text):
            callers.setdefault(call[2], set()).add(name)
    # those that Sail's top or a harness instantiates keep their ports, and so does a recursive one
    fixed = {n for n in modules if "sail_toplevel" in callers.get(n, ()) or n not in callers or n in callers[n]}
    fixed |= set(re.findall(r"(?m)^module (\w+)\s*[#;]", text)) | set(re.findall(r"(?m)^\s*(\w+) #\([^;]*;", text))
    fixed |= {n for n, instance in re.findall(r"(?m)^\s*(\w+) (\w+) ?\(", text) if not re.match(r"z?inst_\d+_", instance)}
    # Sail can leave out each zphi that nothing reads.  Then the last one says nothing about the path, and the claims have no condition
    numbers = [[int(p[1][6:]) for p in PHI.finditer(m.text)] for m in modules.values()]
    all_there = all(found == list(range(len(found))) for found in numbers)
    counts = {"same": 0, "fits": 0, "path": 0, "calls": 0, "wide": 0, "paths": all_there}

    def claims(match):
        name, parameters, head, body = match[1], match[2] or "", match[3] or "", match[4]
        if name == "sail_toplevel" or name.endswith("__box"):
            return match[0]
        calls = list(CALL.finditer(body))
        # a recursive module has its text in a generate block, where the order of calls and blocks is another one: no condition there
        plain = all(c[1] == " " * 4 for c in calls)
        paths = Paths(body, all_there and plain)
        blocks = [m.start() for m in BLOCK.finditer(body)] if plain else []
        places = iter(places_of(calls, blocks, body, modules))

        def give(call):
            ways = [paths.at(blocks[i + 1]) for i in next(places)]
            on = None if None in ways or not ways else ways[0] if len(ways) == 1 else f"({' || '.join(ways)})"
            counts["wide"] += len(ways) != 1
            ports = [p for p, _ in modules[call[2]].ports] if call[2] in modules else []
            if on and REACHED in ports:
                given = sail_versions.split(call[4], ",")[ports.index(REACHED)].strip()
                lines.append(f"    always_comb law_path_{counts['path']}: assert (!(law_on && ({given})) || {on});")
                counts["path"] += 1
                on = f"({given})"
            if call[2] in fixed or call[2] not in modules:
                return call[0]
            counts["calls"] += 1
            return f"{call[1]}{call[2]} {call[3]}({f'law_on && {on}' if on else 'law_on'}{', ' if call[4].strip() else ''}{call[4]});"

        vectors = set(re.findall(r"\bsail_bits (\w+)", head + body))
        if len(re.findall(r"\.sb_size\s*[!=]=", body)) != len(COMPARED.findall(body)):
            sys.exit(f"sail_laws.py: a comparison of lengths that it does not know in {name}")
        lines = []

        def claim(kind, position, condition):
            on = paths.at(position)
            lines.append(f"    always_comb law_{kind}_{counts[kind]}: assert (!({f'law_on && {on}' if on else 'law_on'}) || {condition});")
            counts[kind] += 1

        for form in (COMPARED, JOINED):
            for m in form.finditer(body):
                if m[1] != m[2] and {m[1], m[2]} <= vectors:
                    claim("same", m.start(), f"{m[1]}.sb_size == {m[2]}.sb_size")
        for m in MADE.finditer(body):
            if m[1] in vectors:
                claim("fits", m.start(), f"({m[1]}.sb_bits & ({{$bits({m[1]}.sb_bits){{1'b1}}}} << {m[1]}.sb_size)) == 0")
        new = CALL.sub(give, body)
        for m in ASSERTED.finditer(body):
            if on := paths.at(m.start()):
                given = body[m.end() : body.index(" || (!zassert_reachablez3) || ", m.end())]
                lines.append(f"    always_comb law_path_{counts['path']}: assert (!(law_on && !{given}) || {on});")
                counts["path"] += 1
        if name in fixed:
            new = "\n    wire law_on = 1'b1;" + new
        else:
            head = f"\n    input bit law_on{',' if head.strip() else ''}{head}"
        return f"module {name}{parameters}{f'({head})' if head else ''};{new}" + "".join(line + "\n" for line in lines) + "endmodule"

    new, number = re.subn(r"(?ms)^module (\w+)(\s*#\([^()]*\)\s*)? ?(?:\((.*?)\))?;(.*?)^endmodule", claims, text)
    if number != len(modules):
        sys.exit(f"sail_laws.py: it reads {number} of {len(modules)} modules")
    ported = {n for n in modules if n not in fixed and n != "sail_toplevel" and not n.endswith("__box")}
    for m in re.finditer(r"(?m)^\s*(\w+)\s+(?:#\([^;]*?\)\s*)?(\w+)\s*\((?!law_on\b)", new):
        if m[1] in ported:
            sys.exit(f"sail_laws.py: {m[2]} is an instance of {m[1]} without the new port")
    return new, counts


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    with open(sys.argv[1], encoding="utf-8") as f:
        old = f.read()
    if "law_on" in old:
        sys.exit("sail_laws.py: the file has these claims already")
    new, counts = add(old)
    with open(sys.argv[1], "w", encoding="utf-8") as f:
        f.write(new)
    print(
        f"sail_laws.py: {counts['same']} law_same, {counts['fits']} law_fits, {counts['path']} law_path; {'with' if counts['paths'] else 'WITHOUT'} conditions of the paths, {counts['wide']} calls have more than one possible place"
    )
