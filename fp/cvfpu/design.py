"""The designs of the proof of CVFPU, for prove.py."""
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

from designs import edit, lemmas

ZONES = 3
ASSUMES = {"top_mode": "Frm <= 4"}  # all that the theorem may assume


def far(f):
    """The distances between the operands for which the lemma far_same is proved one by one"""
    return range(f.pr + 2, {53: 161, 24: 74, 11: 35}[f.pr])


def builds(f, here, directory, spec, out, swap):
    """Name: top module, parameters, files; and the include directories"""
    cells = here / "rtl/common_cells"
    names = ("fpnew_pkg", "fpnew_classifier", "fpnew_rounding", "fpnew_fma")
    rtl = {name: swap.get(f"{name}.sv", here / f"rtl/cvfpu/src/{name}.sv") for name in names}
    # The proof is about a copy in which the product is a number that cvfpu_core.sv gives.  cvfpu_top.sv proves that the original does the same
    edit(here.__class__(rtl["fpnew_fma"]), out / "fpnew_fma_cut.sv", {
        "module fpnew_fma #(": "module fpnew_fma_cut #(",
        "  assign product = mantissa_a * mantissa_b;": "  assign product = cvfpu_core.Pm;",
    })
    designs, shared = lemmas(f, directory, spec, f.pr, 3 - 2 ** (f.ew - 1), 0, swap)
    files = [rtl["fpnew_pkg"], cells / "src/cf_math_pkg.sv", cells / "src/lzc.sv", rtl["fpnew_classifier"], rtl["fpnew_rounding"]]
    files += [out / "fpnew_fma_cut.sv", *shared, here / "cvfpu_core.sv"]
    size = {"PR": f.pr, "EW": f.ew, "FMT": f.fmt, "ZONE": f.zone}
    designs["core"] = ("cvfpu_core", size, files)
    designs["top"] = ("cvfpu_top", size, [*files, swap.get("top:fpnew_fma.sv", rtl["fpnew_fma"]), here / "cvfpu_top.sv"])
    return designs, [cells / "include"]
