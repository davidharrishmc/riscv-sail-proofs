"""The designs of the proof of HardFloat, for prove.py."""
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

from designs import edit, lemmas

ZONES = 2
ASSUMES = {"top_mode": "Frm <= 4", "top_box": "&A[63:WD] & &B[63:WD] & &C[63:WD]"}  # all that the theorem may assume


def far(f):
    """The distances between the operands for which the lemma far_same is proved one by one"""
    return range(3, {53: 161, 24: 74, 11: 35}[f.pr])


def builds(f, here, directory, spec, out, swap):
    """Name: top module, parameters, files; and the include directories"""
    source = here / "rtl/unpacked/HardFloat-1/source"
    names = ("HardFloat_primitives", "HardFloat_rawFN", "RISCV/HardFloat_specialize", "isSigNaNRecFN", "fNToRecFN", "recFNToFN", "mulAddRecFN")
    rtl = {name: swap.get(f"{name}.v", source / f"{name}.v") for name in names}
    # The proof is about a copy in which the product is a number that hardfloat_core.sv gives.  hardfloat_top.sv proves that the original does the same
    edit(here.__class__(rtl["mulAddRecFN"]), out / "mulAddRecFN_cut.v", {
        "    mulAddRecFNToRaw#(parameter expWidth = 3, parameter sigWidth = 3) (": "    mulAddRecFNToRaw_cut#(parameter expWidth = 3, parameter sigWidth = 3) (",
        "    mulAddRecFN#(parameter expWidth = 3, parameter sigWidth = 3) (": "    mulAddRecFN_cut#(parameter expWidth = 3, parameter sigWidth = 3) (",
        "    mulAddRecFNToRaw#(expWidth, sigWidth)": "    mulAddRecFNToRaw_cut#(expWidth, sigWidth)",
        "    wire [sigWidth*2:0] mulAddResult = mulAddA * mulAddB + mulAddC;": "    wire [sigWidth*2:0] mulAddResult = hardfloat_core.Pm + mulAddC;",
    }, drop=("mulAddRecFNToRaw_preMul", "mulAddRecFNToRaw_postMul"))
    designs, shared = lemmas(f, directory, spec, f.pr, 5 - 2 ** (f.ew - 1) - 2 * f.pr, 1, swap)
    own = [*rtl.values(), out / "mulAddRecFN_cut.v", *shared, here / "hf_round.sv", here / "hardfloat_core.sv"]
    size = {"PR": f.pr, "EW": f.ew}
    zone = {"FMT": f.fmt, "ZONE": f.zone}
    designs["hfr"] = ("hf_round", size, own)
    designs["np"] = ("norm_prod", {"PR": f.pr}, shared)
    designs["same"] = ("mul_same", {"W": 4 * f.pr}, shared)
    designs["core"] = ("hardfloat_core", {**size, **zone}, own)
    designs["top"] = ("hardfloat_top", {**size, **zone}, [*(swap.get("top:mulAddRecFN.v", file) if file == rtl["mulAddRecFN"] else file for file in own), here / "hardfloat_top.sv"])
    return designs, [source, source / "RISCV"]
