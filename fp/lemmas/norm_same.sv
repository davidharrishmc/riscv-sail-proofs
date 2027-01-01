///////////////////////////////////////////
// norm_same.sv
//
// Purpose: Normalizing m and normalizing m << u give the same significand, and shift amounts that differ by u
//
// Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
////////////////////////////////////////////////////////////////////////////////////////////////

// (m << a) << b is m << (a + b)
module shift_twice (input logic [511:0] m, input logic [8:0] a, b);
  logic [511:0] r[10], t[10];
  logic [9:0]   c[10];
  assign r[0] = m << a;
  assign c[0] = 10'(a);
  for (genvar i = 0; i < 9; i++) begin : by
    assign r[i+1] = b[i] ? r[i] << 2**i : r[i];
    assign c[i+1] = b[i] ? 10'(c[i] + 2**i) : c[i];
  end
  for (genvar i = 0; i < 10; i++) begin : to
    assign t[i] = m << c[i];
  end
  always_comb if (10'(a) + b < 512) begin
    c_all: assert (c[9] == 10'(a) + b & c[8] <= c[9] & c[7] <= c[9] & c[6] <= c[9] & c[5] <= c[9] & c[4] <= c[9] & c[3] <= c[9] & c[2] <= c[9] & c[1] <= c[9]);
    if (b[0]) t0: assert (t[1] == t[0] << 1);
    if (b[1]) t1: assert (t[2] == t[1] << 2);
    if (b[2]) t2: assert (t[3] == t[2] << 4);
    if (b[3]) t3: assert (t[4] == t[3] << 8);
    if (b[4]) t4: assert (t[5] == t[4] << 16);
    if (b[5]) t5: assert (t[6] == t[5] << 32);
    if (b[6]) t6: assert (t[7] == t[6] << 64);
    if (b[7]) t7: assert (t[8] == t[7] << 128);
    if (b[8]) t8: assert (t[9] == t[8] << 256);
    v0: assert (r[1] == t[1]);
    v1: assert (r[2] == t[2]);
    v2: assert (r[3] == t[3]);
    v3: assert (r[4] == t[4]);
    v4: assert (r[5] == t[5]);
    v5: assert (r[6] == t[6]);
    v6: assert (r[7] == t[7]);
    v7: assert (r[8] == t[8]);
    v8: assert (r[9] == t[9]);
    v_is:  assert (r[9] == (m << a) << b);
    v_all: assert ((m << a) << b == m << (10'(a) + b));
  end
endmodule

module norm_same #(parameter F = 214) (input logic [511:0] m, input logic [F-1:0] x, input logic [7:0] u);
  logic [511:0] qm, qx, y;
  logic [8:0]   jm, jx;
  logic [$clog2(F+1)-1:0] L;                           // leading zeros of x, as fp_round counts them
  logic ok;
  assign ok = m != 0 & m >> 216 == 0 & x == m << u & (m << u) >> F == 0;
  assign y  = {x, (512-F)'(0)};
  always_comb begin
    L = '0;
    for (int i = 0; i < F; i++) if (x[i]) L = F - 1 - i;
  end
  norm512 nm(.m, .q(qm), .j(jm));
  logic [8:0] a;
  assign a = 9'(512 - F) + u;
  shift_twice two(.m, .a, .b(jx));
  norm512 nx(.m(y), .q(qx), .j(jx));
  // the place of the leading 1 of m
  logic [8:0] pm, px;
  assign pm = 9'd511 - jm;
  assign px = 9'd511 - jx;
  always_comb begin
    if (m != 0) begin
      a_mtop: assert (qm[511] & m >> pm == 1);
      a_mis:  assert (qm == m << jm);
    end
    if (x != 0) begin
      a_xtop: assert (qx[511] & y >> px == 1);
      a_xis:  assert (qx == y << jx);
      a_xl:   assert (jx == L);
    end
    if (ok) begin
      b_x:    assert (x != 0 & y == m << (9'(512 - F) + u));
      b_top:  assert (y >> (pm + (512 - F) + u) == 1 & 10'(pm) + (512 - F) + u < 512);
      b_pos:  assert (px == pm + (512 - F) + u);
      b_sum:  assert (jm == a + jx & 10'(a) + jx < 512);
      b_1:    assert (y << jx == (m << a) << jx);
      b_2:    assert (qx == m << (10'(a) + jx));
      b_3:    assert (qm == m << (10'(a) + jx));
      b_same: assert (qm == qx);
      b_l:    assert ({x << L, (512-F)'(0)} == y << L);
      b_l2:   assert (y << L == y << jx);
      n_q:    assert (qm == {x << L, (512-F)'(0)});
      n_j:    assert (jm == a + L);
    end
  end
endmodule
