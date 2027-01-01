// fma_spec.sv for single and half precision, for fma-spec-rtl-sh.lisp
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
module fma_spec_sh(input logic [63:0] A, B, C, input logic [47:0] ps, input logic [21:0] ph, input logic np, nz, input logic [2:0] md, output logic [63:0] wds, wdh, output logic [4:0] fls, flh);
  fma_spec #(24, 8) s(.A(A), .B(B), .C(C), .p(ps), .np(np), .nz(nz), .md(md), .wd(wds), .fl(fls));
  fma_spec #(11, 5) h(.A(A), .B(B), .C(C), .p(ph), .np(np), .nz(nz), .md(md), .wd(wdh), .fl(flh));
endmodule
