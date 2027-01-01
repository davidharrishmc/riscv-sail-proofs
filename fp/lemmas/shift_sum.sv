///////////////////////////////////////////
// shift_sum.sv
//
// Purpose: A shift of a sum or difference is the sum or difference of the shifted numbers, for numbers that fit
//
// Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
////////////////////////////////////////////////////////////////////////////////////////////////

`define ARITH(i) ss[i] == sa[i] + sb[i] & sd[i] == sa[i] - sb[i] & sn[i] == sb[i] - sa[i]

module shift_sum #(parameter W = 472, N = 216) (input logic [N-1:0] a, b, input logic [7:0] u, input logic sub);
  // shift by 1, 2, ... 128 in turn, so that each step is a shift by a constant
  logic [W-1:0] sa[9], sb[9], ss[9], sd[9], sn[9];     // a, b, a + b, a - b, b - a
  logic [W-1:0] sm[9];                                 // m, which is one of a + b, b - a and a - b: at each step it is still that one
  logic         lt;
  logic [W-1:0] m, big;                                // |a +- b| and |sa +- sb|
  assign lt  = a < b;
  assign m   = ~sub ? ss[0] : lt ? sn[0] : sd[0];
  assign sm[0] = m;
  assign big = ~sub ? sa[8] + sb[8] : sa[8] < sb[8] ? sb[8] - sa[8] : sa[8] - sb[8];
  assign {sa[0], sb[0], ss[0], sd[0], sn[0]} = {W'(a), W'(b), W'(a) + W'(b), W'(a) - W'(b), W'(b) - W'(a)};
  for (genvar i = 0; i < 8; i++) begin : by
    assign sa[i+1] = u[i] ? sa[i] << 2**i : sa[i];
    assign sb[i+1] = u[i] ? sb[i] << 2**i : sb[i];
    assign ss[i+1] = u[i] ? ss[i] << 2**i : ss[i];
    assign sd[i+1] = u[i] ? sd[i] << 2**i : sd[i];
    assign sn[i+1] = u[i] ? sn[i] << 2**i : sn[i];
    assign sm[i+1] = u[i] ? sm[i] << 2**i : sm[i];
  end
  always_comb begin
    if (u[0])  h0: assert (`ARITH(1));
    if (~u[0]) k0: assert (`ARITH(1));
    c0: assert ((sa[1] < sb[1]) == lt & sa[1] >> (N + 2**1 - 1) == 0 & sb[1] >> (N + 2**1 - 1) == 0);
    if (u[1])  h1: assert (`ARITH(2));
    if (~u[1]) k1: assert (`ARITH(2));
    c1: assert ((sa[2] < sb[2]) == lt & sa[2] >> (N + 2**2 - 1) == 0 & sb[2] >> (N + 2**2 - 1) == 0);
    if (u[2])  h2: assert (`ARITH(3));
    if (~u[2]) k2: assert (`ARITH(3));
    c2: assert ((sa[3] < sb[3]) == lt & sa[3] >> (N + 2**3 - 1) == 0 & sb[3] >> (N + 2**3 - 1) == 0);
    if (u[3])  h3: assert (`ARITH(4));
    if (~u[3]) k3: assert (`ARITH(4));
    c3: assert ((sa[4] < sb[4]) == lt & sa[4] >> (N + 2**4 - 1) == 0 & sb[4] >> (N + 2**4 - 1) == 0);
    if (u[4])  h4: assert (`ARITH(5));
    if (~u[4]) k4: assert (`ARITH(5));
    c4: assert ((sa[5] < sb[5]) == lt & sa[5] >> (N + 2**5 - 1) == 0 & sb[5] >> (N + 2**5 - 1) == 0);
    if (u[5])  h5: assert (`ARITH(6));
    if (~u[5]) k5: assert (`ARITH(6));
    c5: assert ((sa[6] < sb[6]) == lt & sa[6] >> (N + 2**6 - 1) == 0 & sb[6] >> (N + 2**6 - 1) == 0);
    if (u[6])  h6: assert (`ARITH(7));
    if (~u[6]) k6: assert (`ARITH(7));
    c6: assert ((sa[7] < sb[7]) == lt & sa[7] >> (N + 2**7 - 1) == 0 & sb[7] >> (N + 2**7 - 1) == 0);
    if (u[7])  h7: assert (`ARITH(8));
    if (~u[7]) k7: assert (`ARITH(8));
    c7: assert ((sa[8] < sb[8]) == lt & sa[8] >> (N + 2**8 - 1) == 0 & sb[8] >> (N + 2**8 - 1) == 0);
  end
`define PICK(i) sm[i] == (~sub ? ss[i] : lt ? sn[i] : sd[i])
  always_comb begin
    r1: assert (`PICK(1));
    r2: assert (`PICK(2));
    r3: assert (`PICK(3));
    r4: assert (`PICK(4));
    r5: assert (`PICK(5));
    r6: assert (`PICK(6));
    r7: assert (`PICK(7));
    r8: assert (`PICK(8));
  end
  always_comb begin
    is_a: assert (sa[8] == W'(a) << u);
    is_b: assert (sb[8] == W'(b) << u);
    is_s: assert (ss[8] == ss[0] << u);
    is_d: assert (sd[8] == sd[0] << u);
    is_n: assert (sn[8] == sn[0] << u);
  end
  always_comb begin
    e_s: assert (ss[8] == sa[8] + sb[8]);
    e_d: assert (sd[8] == sa[8] - sb[8]);
    e_n: assert (sn[8] == sb[8] - sa[8]);
    e_l: assert ((sa[8] < sb[8]) == lt);
    if (~sub)      m_add: assert (big == ss[8] & m == ss[0]);
    if (sub & lt)  m_neg: assert (big == sn[8] & m == sn[0]);
    if (sub & ~lt) m_sub: assert (big == sd[8] & m == sd[0]);
    m_pick: assert (big == sm[8]);
    is_m:  assert (sm[8] == m << u);
    m_all: assert (big == m << u);
  end
endmodule

// |x +- y| does not depend on the order of x and y
module sum_swap #(parameter W = 472) (input logic [W-1:0] x, y, input logic sub, output logic [W-1:0] xy, yx);
  assign xy = ~sub ? x + y : x < y ? y - x : x - y;
  assign yx = ~sub ? y + x : y < x ? x - y : y - x;
  logic gt; assign gt = y < x;
  always_comb begin
    w_ord:  assert (~(gt & x < y) & (gt | x < y | x == y));
    w_swap: assert (xy == yx);
  end
endmodule
