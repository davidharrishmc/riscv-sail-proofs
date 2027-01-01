"""designs.py: what the build files of the FPUs share: the lemmas, and the edit that takes the multiplier out of a copy of the RTL."""
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1


def lemmas(f, directory, spec, guard, low, near, swap):
    """The designs in which the lemmas are proved alone, with the parameters that the FPU uses.  guard: bits below the sum"""
    files = [swap.get("fma_spec.sv", spec / "fma_spec.sv")] + [directory / f"{name}.sv" for name in ("fp_round", "shift_sum", "norm_same", "round_same", "fma_link", "products")]
    size = {"PR": f.pr, "EW": f.ew}
    width = 3 * f.pr + 4 + guard
    return {
        "shift": ("shift_sum", {}, files),
        "swap": ("sum_swap", {}, files),
        "norm": ("norm_same", {"F": width}, files),
        "two": ("shift_twice", {}, files),
        "kr": ("kr_same", {**size, "F": width, "Z": 2 * f.pr + guard}, files),
        "far": ("far_same", {**size, "NEAR": near}, files),
        "link": ("fma_link", {**size, "G": guard, "LO": low}, files),
        "prod": ("fma_prod", {"PR": f.pr, "N": f.pr}, files),
    }, files


def edit(source, target, changes, drop=()):
    """Copy a file with some lines changed, each of which has to occur once, and without the modules named in drop."""
    lines = [line.rstrip() for line in source.read_text(encoding="latin-1").splitlines()]
    for old, new in changes.items():
        if lines.count(old) != 1:
            raise SystemExit(f"prove.py: {source} has {lines.count(old)} lines '{old}', not one")
        lines[lines.index(old)] = new
    text = "\n".join(lines) + "\n"
    for name in drop:
        start = text.index(f"module\n    {name}#(")
        end = text.index("endmodule\n", start) + len("endmodule\n")
        text = text[:start] + text[end:]
    target.write_text(text, encoding="latin-1")
