# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Repairs of the SystemVerilog that Sail 0.20.3 generates, shared by the wrap.py of each proof.

repair(text) makes these changes, and those of join below.  Those that name an issue or a directory in bugs/ repair an error of Sail.
"sail2" is the main branch of Sail, looked at on 2026-12-31 at 7e51139a:
  - "enum [n:0]" becomes "enum logic [n:0]", as the SystemVerilog standard requires.
    https://github.com/rems-project/sail/issues/1899, open
  - the final $finish goes
  - "if (c); else $fatal" becomes "assert (c)", so that the proof also shows that no Sail assertion fails
  - arithmetic right shift copies the sign bit.  Sail generates one that always shifts in ones.
    https://github.com/rems-project/sail/issues/1898, open, but fixed on sail2 by https://github.com/rems-project/sail/pull/1863
    according to Sail's own test; not yet in a release
  - a sum or difference of vectors whose width is computed is truncated to that width.  Sail forgets this, so its carry
    could stay in the unused upper bits and change a later comparison.
    https://github.com/rems-project/sail/issues/1902, open; the same pull request probably fixes it, not tested
  - updating a slice of a vector whose width is computed keeps the width of the vector.  Sail gives the result the width of the
    slice, so a later sign extension would take the wrong bit.
    No issue; ../../../cv32e40p-v1/bugs/sail-sv-slice-width shows it.  sail2 gives the right width
  - a slice x[hi .. lo] whose bounds are computed gets the length hi - lo + 1.  Sail gives it the length 128.  Its bits are right,
    so this matters only where the length is read, as in a comparison with ones().  No issue yet
  - bit becomes logic.  A bit without a driver is 0, so every Boolean register would be false instead of arbitrary, and the
    proof would leave out the other states.  Only sail_have_exception stays a bit: Sail leaves it without a driver in a
    function that throws nothing, and means 0.

join(text) then repairs what Sail loses where the paths of a function join, in the modules that sail_toplevel uses.
https://github.com/rems-project/sail/issues/1913, open, and ../../../cv32e40p-v1/bugs/sail-sv-lost-exception shows it.  Sail connects the exception
output of some modules to an exception from the middle of the function, computes the others, and never reads them, so "no exception"
could hold although Sail threw.  Each such module gets the OR of its own output and of every exception that nothing reads.  That can
only report more exceptions than Sail throws, so a proof that there is none stays sound.  The same error can hit the other outputs:
there the output becomes the version that the module assigns last, the one after all paths have joined.
repair ends with check(text), which stops if the text still has one of these errors.  sail_versions.py looks for the lost results.  It follows
the values in another way than join does, and stops at text that it does not know.  check also stops if the text catches an
exception: in y = g(y), Sail 0.20.3 changes y even if g throws, which code after a catch could see.
"""

import pathlib
import re
import sys

import sail_laws
import sail_versions

# A sail_bits is a bitvector with its width
HELPERS = """
function automatic sail_bits arith_shiftright(sail_bits a, logic [127:0] n);
   logic [127:0] mask, extended;
   mask = ~({128{1'b1}} << a.sb_size);
   extended = a.sb_bits[a.sb_size - 9'd1] ? a.sb_bits | ~mask : a.sb_bits;
   return '{a.sb_size, (n >= 128 ? {128{extended[127]}} : (extended >> n) | ({128{extended[127]}} & ~({128{1'b1}} >> n))) & mask};
endfunction
"""


def truncate(match: re.Match[str]) -> str:
    size, value = match.groups()
    if re.match(rf"{size}\.sb_bits [-+] ", value):
        return f"'{{{size}.sb_size, ({value}) & ~({{128{{1'b1}}}} << {size}.sb_size)}};"
    if value.startswith("(~(128'hFF") or value.endswith("& mask") or re.fullmatch(r"\w+\.sb_bits [&|^] \w+\.sb_bits", value):
        return match.group(0)  # truncated already, or as wide as its operands
    sys.exit(f"sail_sv.py: unexpected operation {match.group(0)}")


# '{128, (x >> lo) & ~(ones << (hi - lo + 1))}, a slice.  Its mask has the right width already
SLICE = re.compile(r"'\{9'b010000000, ([^;\n]*) & \(~\(128'hF{32} << signed'\((\([^;\n]* \+ 128'h1)\)\)\)\}")


def slices(text: str) -> str:
    """Return the text in which each slice with computed bounds has its length."""
    return SLICE.sub(r"'{9'(\2), \1 & (~(128'hFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF << signed'(\2)))}", text)


LEAVE = ("", "exception", "last", "width", "length")


def repair(text: str, helpers: str = "", leave: str = "") -> str:
    """Return the generated file with the changes above.  The helper functions go before the first module.

    leave names one of the last four repairs to leave out.  The checks then have to stop: this is for the planted tests only.
    """
    if leave not in LEAVE:
        sys.exit(f"sail_sv.py: there is no repair {leave}")
    text = text.replace("typedef enum [", "typedef enum logic [")
    text = text.replace("        $finish;\n", "")
    text = re.sub(r"\bbit\b(?! sail_have_exception)", "logic", text)
    text = re.sub(r"sail_return_1 = '\{value_0\.sb_size, .* >>> signed'\((\w+)\)\)\};", r"sail_return_1 = arith_shiftright(value_0, \1);", text)
    if ">>>" in text:
        sys.exit("sail_sv.py: unexpected arithmetic shift in the generated file")
    text = re.sub(r"'\{(\w+)\.sb_size, (.*)\};", truncate, text)
    # x with [hi .. lo] = v becomes '{hi - lo + 1, (x & ~mask) | (v << lo & mask)}, where the first field should be the width of x
    if leave != "width":
        text = re.sub(r"'\{\{[^;\n]*?\+ 128'h1\}\[[89]:0\], \((\w+)\.sb_bits & \(~", r"'{\1.sb_size, (\1.sb_bits & (~", text)
    text = re.sub(r"if \((.*)\); else \$fatal\(SAIL_UNIT\);", r"assert (\1);", text)
    include = '`include "sail_modules.sv"\n'
    if text.count(include) != 1:
        sys.exit("sail_sv.py: no place for the helper functions")
    if leave != "length":
        text = slices(text)
    text = join(text, leave)
    check(text)
    return text.replace(include, include + HELPERS + helpers)


def claims(text: str, out: pathlib.Path) -> str:
    """Add the claims of sail_laws.py about the lengths of vectors.  Call it after repair and before the instances get other names.

    out/laws.ys is a Yosys script that stops if one of those in the modules that sail_toplevel uses is not in the design.  A claim that
    Yosys lost would otherwise look like a proved one.
    """
    text, counts = sail_laws.add(text)
    bodies = dict(re.findall(r"(?ms)^module (\w+)(.*?)^endmodule", text))
    used, todo = set(), ["sail_toplevel"]
    while todo:
        found = set(re.findall(r"(?m)^ +(\w+) (?:#\([^;]*?\) )?\w+\(", bodies[todo.pop()])) & set(bodies)
        todo += found - used
        used |= found
    names = [name for module in sorted(used) for name in re.findall(r"always_comb (law_\w+):", bodies[module])]
    (out / "laws.ys").write_text("".join(f"select -assert-min 1 t:$assert n:*.{name} %i\n" for name in names))
    print(f"sail_laws.py: {counts}, {len(names)} claims in the modules that are used")
    return text


def check(text: str) -> None:
    """Stop if an error that repair has to remove is still there, so that no proof can run without the repair."""
    if re.search(r"'\{(?!\w+\.sb_size, )[^;\n]*?, \(\w+\.sb_bits & \(~[^;\n]* \| ", text):
        sys.exit("sail_sv.py: a slice update has the wrong width")
    if re.search(r"'\{9'b010000000, [^;]*<< signed'", text):
        sys.exit("sail_sv.py: a slice has the length 128")
    try:
        found, _ = sail_versions.faults(text)
    except sail_versions.Unknown as unknown:
        sys.exit(f"sail_sv.py: sail_versions.py does not know the text {unknown}")
    # A catch clears the flag, or reads which exception it was in optimized text
    if re.search(r"\bsail_have_exception_[1-9]\d* = 1'[hb]0;|\bsail_current_exception_\d+\.tag\b", text):
        sys.exit("sail_sv.py: the export catches an exception")
    # KIND is about which exception it is.  No claim reads that
    if serious := [line for line in found if not line.startswith("KIND")]:
        sys.exit("sail_sv.py: the export loses a result: " + "; ".join(serious))


EXCEPTION = r"\bsail_have_exception_\d+\b"


def modules(text: str) -> tuple[dict[str, str], set[str]]:
    """Return the text of each module, and the names of those that sail_toplevel uses."""
    bodies = {name: body for name, body in re.findall(r"(?s)\nmodule (\w+)(.*?)\nendmodule", text)}
    used, todo = set(), ["sail_toplevel"]
    while todo:
        found = {name for name in re.findall(r"(?m)^ +(\w+)(?: #\([^;]*?\))? inst_\w+\(", bodies[todo.pop()]) if name in bodies} - used
        used |= found
        todo += found
    return bodies, used


def lost(body: str) -> list[str]:
    """Return the exceptions that have a driver and no reader."""
    found = []
    for signal in re.findall(rf"(?m)^ *(?:bit|logic) ({EXCEPTION});$", body):
        lines = [line for line in body.splitlines() if re.search(rf"\b{signal}\b", line) and not re.fullmatch(rf" *(?:bit|logic) {signal};", line)]
        if len(lines) == 1 and "= 1'h0;" not in lines[0]:
            found.append(signal)
    return found


def join(text: str, leave: str = "") -> str:
    """Return the text in which no module that sail_toplevel uses loses an exception or a result, and print what changed."""
    changed, results = [], []
    _, used = modules(text)

    def last(name: str, ports: str, body: str) -> str:
        """Give every output but the exceptions the version that is assigned last."""
        for kind, base, number in re.findall(r"(?m)^ *output (.*?)\b(\w+)_(\d+)(?: */\*.*?\*/)?,?$", ports):
            versions = re.findall(rf"(?m)^ *{base}_(\d+) = ", body)
            if base in ("sail_have_exception", "sail_current_exception") or not versions or versions[-1] == number:
                continue
            results.append(f"{name}.{base}")
            body = re.sub(rf"\b{base}_{number}\b", f"w_early_{base}", body)
            body = f"\n    {kind}w_early_{base};{body}\n    assign {base}_{number} = {base}_{versions[-1]};"
        return body

    def fix(match: re.Match[str]) -> str:
        name, ports, body = match.groups()
        if name not in used:
            return match.group(0)
        if leave != "last":
            body = last(name, ports, body)
        signals = lost(body) if leave != "exception" else []
        if signals:
            port = re.search(rf"output (?:bit|logic) ({EXCEPTION})", ports)
            if not port:
                sys.exit(f"sail_sv.py: {name} loses {signals} and has no exception output")
            changed.append(name)
            body = re.sub(rf"\b{port.group(1)}\b", "w_own_exception", body)
            body = f"\n    bit w_own_exception;{body}\n    assign {port.group(1)} = w_own_exception | {' | '.join(signals)};"
        return f"\nmodule {name}({ports});{body}\nendmodule"

    text = re.sub(r"(?s)\nmodule (\w+)\(((?:(?!\);).)*)\);(.*?)\nendmodule", fix, text)
    print(f"sail_sv.py: {len(changed)} of {len(used)} modules lost an exception: {' '.join(changed)}; last version for {results}")
    return text
