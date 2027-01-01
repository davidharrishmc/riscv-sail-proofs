///////////////////////////////////////////
// products.sv
//
// Purpose: What the proofs use of products.  No other step has to reason about a multiplication
//
// Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
////////////////////////////////////////////////////////////////////////////////////////////////

// Equal operands give equal products.  Proved alone, for operands that are any numbers; it holds for every width
module mul_same #(parameter W = 212) (input logic [W-1:0] x, y, xs, ys, output logic [W-1:0] a, b);
  assign a = x * y;
  assign b = xs * ys;
  always_comb if (x == xs & y == ys) c_same: assert (a == b);
endmodule

// xs is x or x << K; YX exchanges the operands of each multiplication
module mul_shift #(parameter W = 212, K = 1, YX = 0) (input logic [W-1:0] x, xs, y, output logic [W-1:0] a, b);
  logic [W-1:0] c, xk;
  assign xk = x << K;
  assign a = YX ? y * x : x * y;
  assign b = YX ? y * xs : xs * y;
  assign c = YX ? y * xk : xk * y;
  mul_same #(W) keep(.x(YX ? y : xs), .y(YX ? xs : y), .xs(YX ? y : x),  .ys(YX ? x : y),  .a(), .b());
  mul_same #(W) move(.x(YX ? y : xs), .y(YX ? xs : y), .xs(YX ? y : xk), .ys(YX ? xk : y), .a(), .b());
  always_comb begin
    c_const: assert (c == a << K);
    if (xs == x)  c_keep:  assert (b == a);
    if (xs == xk) c_shift: assert (b == a << K);
  end
endmodule

// the same product in more bits
module mul_wide #(parameter PR = 53, W = 212) (input logic [PR-1:0] x, y, output logic [W-1:0] w, output logic [2*PR-1:0] n);
  assign w = W'(x) * W'(y);
  assign n = (2*PR)'(x) * (2*PR)'(y);
  always_comb c_wide: assert (w == W'(n));
endmodule

// The RTL multiplies significands of N bits, and a narrow one is at the left of them
module fma_prod #(parameter PR = 53, N = 53) (input logic [PR-1:0] x, y, input logic [N-1:0] X, Y);
  localparam K = N - PR;
  logic [2*N-1:0]  P;
  logic [2*PR-1:0] p;
  assign P = (2*N)'({x, {K{1'b0}}}) * (2*N)'({y, {K{1'b0}}});
  assign p = (2*PR)'(x) * (2*PR)'(y);
  always_comb begin
    if (X == {x, {K{1'b0}}} & Y == {y, {K{1'b0}}}) m_same: assert ((2*N)'(X) * (2*N)'(Y) == P);
    m_shift: assert (P == (2*N)'(p) << 2*K);
    m_zero:  assert ((p == 0) == (x == 0 | y == 0));
    if (x[PR-1]) m_xlow: assert (p >= {1'b0, y, (PR-1)'(0)});
    m_xup:   assert (p <= {y, PR'(0)});
    if (y[PR-1]) m_ylow: assert (p >= {1'b0, x, (PR-1)'(0)});
    m_yup:   assert (p <= {x, PR'(0)});
  end
endmodule

// The product of two normalized significands is the product of the significands, shifted, and no bit of it is lost
module norm_prod #(parameter PR = 53) (input logic [PR-1:0] x, y, output logic [2*PR-1:0] p, N);
  localparam W = 4*PR, S = $clog2(PR);                                // W has room for every bit
  logic [5:0] lx, ly; logic [6:0] lp;
  always_comb begin
    {lx, ly} = '0;
    for (int i = 0; i < PR; i++) begin
      if (x[i]) lx = 6'(PR - 1 - i);
      if (y[i]) ly = 6'(PR - 1 - i);
    end
  end
  assign lp = 7'(lx) + ly;
  logic [PR-1:0] X, Y;
  assign {X, Y} = {x << lx, y << ly};
  // one bit of each distance at a time: first y, then x
  logic [W-1:0] u[S+1], v[S+1], au[S], bu[S], av[S], bv[S], w0, wN, w1, w2;
  assign u[0] = W'(y);
  assign v[0] = W'(x);
  mul_wide #(PR, W) mp(.x, .y, .w(w0), .n(p));
  mul_wide #(PR, W) mn(.x(X), .y(Y), .w(wN), .n(N));
  mul_same #(W)     ms(.x(v[S]), .y(u[S]), .xs(W'(X)), .ys(W'(Y)), .a(w1), .b(w2));
  fma_prod #(PR, PR) low(.x(X), .y(Y), .X, .Y);
  for (genvar i = 0; i < S; i++) begin : st
    assign u[i+1] = ly[i] ? u[i] << 2**i : u[i];
    assign v[i+1] = lx[i] ? v[i] << 2**i : v[i];
    mul_shift #(W, 2**i, 1) mu(.x(u[i]), .xs(u[i+1]), .y(W'(x)), .a(au[i]), .b(bu[i]));
    mul_shift #(W, 2**i, 0) mv(.x(v[i]), .xs(v[i+1]), .y(u[S]),  .a(av[i]), .b(bv[i]));
    always_comb begin
      d_u: assert (bu[i] == au[i] << (ly[i] ? 2**i : 0));
      d_v: assert (bv[i] == av[i] << (lx[i] ? 2**i : 0));
      if (i > 0) j_u: assert (au[i] == bu[i-1]);
      if (i > 0) j_v: assert (av[i] == bv[i-1]);
      g_u: assert (bu[i] == W'(p) << ly[i:0]);
      g_v: assert (bv[i] == bu[S-1] << lx[i:0]);
    end
  end
  always_comb begin
    j_p:    assert (au[0] == w0);                                    // the same product, written twice
    j_m:    assert (av[0] == bu[S-1]);
    j_e:    assert (w1 == bv[S-1]);
    j_n:    assert (w2 == wN);
    e_sh:   assert (u[S] == W'(Y) & v[S] == W'(X));
    e_top:  assert ((x == 0 | X[PR-1]) & (y == 0 | Y[PR-1]) & (x == 0) == (X == 0) & (y == 0) == (Y == 0));
    e_n:    assert (N == low.p);
    n_prod: assert (W'(N) == W'(p) << lp);
    n_same: assert (N == p << lp & (p << lp) >> lp == p);
    if (x != 0 & y != 0) n_norm: assert (N[2*PR-1] | N[2*PR-2]);
  end
endmodule
