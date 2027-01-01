///////////////////////////////////////////
// round_same.sv
//
// Purpose: The rounding of fma_spec.sv and that of fp_round.sv give the same result
//
// Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
////////////////////////////////////////////////////////////////////////////////////////////////

import fp_format::*;

// a number x * 2^(Se - BIAS - Z), with no sticky bit
module kr_same #(parameter F = 214, Z = 158, ASSUME = 1, PR = P.NF + 1, EW = P.NE) (input logic en, input logic [F-1:0] x, input logic signed [P.NE+1:0] Se, input logic s, input logic [2:0] md);
  logic [PR+EW-1:0] R, KR; logic [4:0] Fl, KF;
  logic [511:0] q; logic signed [15:0] ee;
  fp_round #(F, Z, PR, EW) fp(.Sm(x), .SeS(Se), .Sticky(1'b0), .Ss(s), .Frm(md), .Result(R), .Flags(Fl));
  assign q  = {fp.N, (512-F)'(0)};
  assign ee = 16'(fp.E) - 16'(2**(EW-1) - 1);
  kround #(PR, EW) kr(.q, .ee, .s, .md, .res(KR), .fl(KF));
  always_comb if (en & x != 0) begin
    begin if (ASSUME) in_md: assume (md <= 4); else ob_md: assert (md <= 4); end
    kr_bits: assert (kr.r == (PR+1)'(fp.T[PR+2:3]) + (PR+1)'(fp.Up) & kr.g == fp.Gd & kr.st == fp.St);
    kr_res:  assert (KR == R);
    kr_fl:   assert (KF == Fl);
  end
endmodule

// (m1 * 2^d +- m2) * 2^(e1-d), where m2 is less than a quarter of 2^d.  The RTL has only m1, at a fixed place in Sm, and a sticky bit
// NEAR = 1: also for operands that are less far apart, for an FPU that already replaces an addend by a sticky bit there
module far_same #(parameter ASSUME = 1, D = 0, PR = P.NF + 1, EW = P.NE, NEAR = 0) (
  input logic en, kp, sub, s, input logic [511:0] m, input logic [2*PR-1:0] m1, m2, input logic [7:0] d, input logic signed [P.NE+1:0] Se, input logic [2:0] md
);
  localparam NF = P.NF, F = P.FMALEN, BF = 2**(EW-1) - 1, DB = P.BIAS - BF, DMAX = PR == NF + 1 ? 3*PR + 1 : PR == 24 ? 83 : 96;
  logic [F-1:0] x;                                     // Sm
  logic [511:0] q; logic [8:0] j; logic signed [15:0] ee;
  logic [PR+EW-1:0] R, KR; logic [4:0] Fl, KF;
  assign x  = kp ? (F'(m1) << (NF + 1 - PR + NF + 2)) - (sub ? 3'd4 : 3'd0) : (F'(m1) << (2*(NF + 1 - PR) + 2)) - F'(sub);
  fp_round #(F, 2*NF + 2, PR, EW) fp(.Sm(x), .SeS(Se), .Sticky(1'b1), .Ss(s), .Frm(md), .Result(R), .Flags(Fl));
  norm512 norm(.m, .q, .j);
  assign ee = 16'd511 + (16'(Se) - 16'(P.BIAS) - 16'(kp ? PR - 1 : 2*PR - 2) - 16'(d)) - 16'({1'b0, j});
  kround #(PR, EW) kr(.q, .ee, .s, .md, .res(KR), .fl(KF));
  always_comb if (en) begin
    begin if (ASSUME) in_md:  assume (md <= 4); else ob_md: assert (md <= 4); end
    begin if (ASSUME) in_m1:  assume (kp ? m1 != 0 & m1 >> PR == 0 : m1 >> (PR - 1) != 0); else ob_m1: assert (kp ? m1 != 0 & m1 >> PR == 0 : m1 >> (PR - 1) != 0); end
    begin if (ASSUME) in_big: assume (kp ? Se >= 1 + DB & (m1[PR-1] | Se == 1 + DB) : Se > (NEAR ? PR : 2*PR) + DB); else ob_big: assert (kp ? Se >= 1 + DB & (m1[PR-1] | Se == 1 + DB) : Se > (NEAR ? PR : 2*PR) + DB); end
    begin if (ASSUME) in_m:   assume (m == (sub ? (512'(m1) << d) - 512'(m2) : (512'(m1) << d) + 512'(m2))); else ob_m: assert (m == (sub ? (512'(m1) << d) - 512'(m2) : (512'(m1) << d) + 512'(m2))); end
    begin if (ASSUME) in_m2:  assume (m2 != 0 & m2 >> (d - 2) == 0); else ob_m2: assert (m2 != 0 & m2 >> (d - 2) == 0); end
    begin if (ASSUME) in_d:   assume (d >= (NEAR & ~kp ? 3 : PR + 2) & d <= DMAX); else ob_d: assert (d >= (NEAR & ~kp ? 3 : PR + 2) & d <= DMAX); end
    if (ASSUME & D != 0) in_case: assume (d == D);
    far_e:   assert (ee == 16'(fp.E) - 16'(BF));
    far_g:   assert (kr.r == (PR+1)'(fp.T[PR+2:3]) + (PR+1)'(fp.Up) & kr.g == fp.Gd & kr.st == fp.St);
    far_res: assert (KR == R);
    far_fl:  assert (KF == Fl);
  end
endmodule
