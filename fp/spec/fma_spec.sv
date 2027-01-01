///////////////////////////////////////////
// fma_spec.sv
//
// Purpose: Fused multiply-add on whole numbers: k-fma of ../acl2/karith.lisp, line by line.  ../acl2 proves that it is what IEEE 754 and RISC-V ask for
//
// Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
////////////////////////////////////////////////////////////////////////////////////////////////

// k-round's normalization: shift left by 256, 128, ... 1 if that many upper bits are 0
module norm512 (input logic [511:0] m, output logic [511:0] q, output logic [8:0] j);
  logic [511:0] n[10];
  assign n[9] = m;
  assign q    = n[0];
  for (genvar i = 8; i >= 0; i--) begin : by
    assign j[i] = n[i+1][511 -: 2**i] == 0;
    assign n[i] = j[i] ? n[i+1] << 2**i : n[i+1];
  end
endmodule

// Round q * 2^(ee-511), where the top bit of q is 1, and encode it
module kround #(parameter PR = 53, EW = 11) (
  input  logic [511:0]         q,
  input  logic signed [15:0]   ee,
  input  logic                 s,
  input  logic [2:0]           md,
  output logic [PR+EW-1:0]     res,
  output logic [4:0]           fl
);
  localparam SW = PR - 1, WD = 1 + EW + SW, BIAS = 2**(EW-1) - 1, W = 512;
  localparam logic [WD-1:0] INF = {1'b0, {EW{1'b1}}, {SW{1'b0}}};
  localparam logic signed [15:0] EMIN = 1 - BIAS;

  logic signed [15:0] d0, dd, ef;
  assign d0 = EMIN - ee;
  assign dd = d0 > 0 ? (d0 > PR + 2 ? 16'(PR + 2) : d0) : '0;
  assign ef = ee < EMIN ? EMIN : ee;
  logic [W+PR+1:0] g1;                                 // the result, the round bit and what is below
  assign g1 = (W+PR+2)'(q) << 6'(PR + 2 - dd);
  logic [PR:0] r, r2;
  logic g, st, inc, in2, inx;
  assign g   = g1[W+1];
  assign st  = g1[W:0] != 0;
  assign inc = (md == 3 & ~s | md == 2 & s) & (g | st) | md == 4 & g | md == 0 & g & (st | g1[W+2]);
  assign r   = (PR+1)'(g1[W+PR+1:W+2]) + (PR+1)'(inc);
  assign in2 = (md == 3 & ~s | md == 2 & s) & (q[W-PR-1:0] != 0) | md == 4 & q[W-PR-1] | md == 0 & q[W-PR-1] & (q[W-PR-2:0] != 0 | q[W-PR]);
  assign r2  = (PR+1)'(q[W-1 -: PR]) + (PR+1)'(in2);
  assign inx = g | st;
  logic [31+PR:0] code;
  logic           big;
  assign code = (32+PR)'(r) + ((32+PR)'(16'(ef - EMIN)) << SW);
  assign big  = code >= (32+PR)'(INF);
  assign res = {s, ~big ? code[WD-2:0] : md == 1 | md == 2 & ~s | md == 3 & s ? INF[WD-2:0] - 1'b1 : INF[WD-2:0]};
  assign fl  = big ? 5'd5 : ~inx ? 5'd0 : ee < EMIN & ~(ee == EMIN - 1 & r2 == {1'b1, PR'(0)}) ? 5'd3 : 5'd1;
endmodule

// p is the product of the significands.  PR and EW are the precision and the exponent width; md is the rounding mode as in frm.
module fma_spec #(parameter PR = 53, EW = 11) (
  input  logic [63:0]     A, B, C,
  input  logic [2*PR-1:0] p,
  input  logic            np, nz,                      // negate the product, the addend
  input  logic [2:0]      md,
  output logic [63:0]     wd,
  output logic [4:0]      fl
);
  localparam SW = PR - 1, WD = 1 + EW + SW, BIAS = 2**(EW-1) - 1, W = 512, K = PR + 1, LIM = 3*PR + 1;
  localparam logic [WD-1:0] QNAN = {1'b0, {(EW+1){1'b1}}, {(SW-1){1'b0}}};
  localparam logic [WD-1:0] INF  = {1'b0, {EW{1'b1}}, {SW{1'b0}}};

  // a narrow number has ones above it, or it is a NaN
  logic [WD-1:0] x, y, z;
  if (WD == 64) begin : box
    assign {x, y, z} = {A, B, C};
  end else begin : box
    assign x = &A[63:WD] ? A[WD-1:0] : QNAN;
    assign y = &B[63:WD] ? B[WD-1:0] : QNAN;
    assign z = &C[63:WD] ? C[WD-1:0] : QNAN;
  end
  logic xn, yn, zn, xs, ys, zs, xi, yi, zi;            // NaN, signaling NaN, infinity
  logic [PR-1:0] sx, sy, sz;                           // significands
  logic signed [15:0] ix, iy, iz;                      // the value is significand * 2^i
  assign xi = &x[WD-2:SW] & x[SW-1:0] == 0;
  assign yi = &y[WD-2:SW] & y[SW-1:0] == 0;
  assign zi = &z[WD-2:SW] & z[SW-1:0] == 0;
  assign xn = &x[WD-2:SW] & x[SW-1:0] != 0;
  assign yn = &y[WD-2:SW] & y[SW-1:0] != 0;
  assign zn = &z[WD-2:SW] & z[SW-1:0] != 0;
  assign xs = xn & ~x[SW-1];
  assign ys = yn & ~y[SW-1];
  assign zs = zn & ~z[SW-1];
  assign sx = {x[WD-2:SW] != 0, x[SW-1:0]};
  assign sy = {y[WD-2:SW] != 0, y[SW-1:0]};
  assign sz = {z[WD-2:SW] != 0, z[SW-1:0]};
  assign ix = 16'(x[WD-2:SW]) + 16'(x[WD-2:SW] == 0) - 16'(BIAS + SW);
  assign iy = 16'(y[WD-2:SW]) + 16'(y[WD-2:SW] == 0) - 16'(BIAS + SW);
  assign iz = 16'(z[WD-2:SW]) + 16'(z[WD-2:SW] == 0) - 16'(BIAS + SW);
  logic pg, zg, fin;                                   // signs
  assign pg  = np ^ x[WD-1] ^ y[WD-1];
  assign zg  = nz ^ z[WD-1];
  assign fin = ~(xi | yi | zi | xn | yn | zn);

  // ksum: the exact sum (-1)^s * m * 2^e, or a number that rounds the same way if one term is far below the other
  logic sw, s1, s2, s;
  logic [2*PR-1:0] m1, m2;
  logic signed [15:0] e1, e2, d, e;
  logic [W-1:0] xx, m;
  assign sw = p == 0 | sz != 0 & ix + iy < iz;
  assign {s1, m1, e1} = sw ? {zg, (2*PR)'(sz), iz} : {pg, p, 16'(ix + iy)};
  assign {s2, m2, e2} = sw ? {pg, p, 16'(ix + iy)} : {zg, (2*PR)'(sz), iz};
  assign d  = e1 - e2;
  assign xx = W'(m1) << d[7:0];
  always_comb
    if (m2 == 0)               {s, m, e} = {s1, W'(m1), e1};
    else if (d > LIM)          {s, m, e} = {s1, s1 == s2 ? (W'(m1) << (K + 1)) + 1'b1 : (W'(m1) << (K + 1)) - 1'b1, 16'(e1 - K - 1)};
    else if (s1 == s2)         {s, m, e} = {s1, xx + W'(m2), e2};
    else if (xx < W'(m2))      {s, m, e} = {s2, W'(m2) - xx, e2};
    else                       {s, m, e} = {s1, xx - W'(m2), e2};

  // kround: normalize, then round at the place of the result
  logic [W-1:0]  q;
  logic [8:0]    j;
  logic signed [15:0] ee;
  logic [WD-1:0] kres;
  logic [4:0]    kfl;
  norm512 norm(.m, .q, .j);
  assign ee = 16'(W - 1) + e - 16'({1'b0, j});
  kround #(PR, EW) kr(.q, .ee, .s, .md, .res(kres), .fl(kfl));

  logic [WD-1:0] res;
  always_comb begin
    fl = '0;
    if (xi & sy == 0 | yi & sx == 0 | xs | ys | zs) {res, fl} = {QNAN, 5'd16};
    else if (xn | yn | zn)                          res = QNAN;
    else if (xi | yi)  if (zi & pg != zg)           {res, fl} = {QNAN, 5'd16};
                       else                         res = {pg, INF[WD-2:0]};
    else if (zi)                                    res = {zg, INF[WD-2:0]};
    else if (m == 0)                                res = {pg == zg ? pg : md == 2, {(WD-1){1'b0}}};
    else                                            {res, fl} = {kres, kfl};
  end
  if (WD == 64) begin : out
    assign wd = res;
  end else begin : out
    assign wd = {{(64-WD){1'b1}}, res};
  end
endmodule
