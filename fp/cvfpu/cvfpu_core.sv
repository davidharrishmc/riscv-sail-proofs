///////////////////////////////////////////
// cvfpu_core.sv
//
// Purpose: Prove that fpnew_fma of CVFPU gives the result and flags of fma_spec.sv, given the product
//
// Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
////////////////////////////////////////////////////////////////////////////////////////////////

import fp_format::*;

// ZONE 0: the sum is exact, or the addend is only a sticky bit.  1: the product is far below the addend, and not at its true place.
// 2: the same, but there is no addend
module cvfpu_core #(parameter PR = 53, EW = 11, FMT = 1, ZONE = 0, ASSUME = 1) (
  input logic [63:0] A, B, C, input logic [2*PR-1:0] p, Pfree, input logic np, nz, input logic [2:0] Frm
);
  localparam NF = PR - 1, F = 3*PR + 4, G = PR, WD = PR + EW, BIAS = P.BIAS;
  logic [2*PR-1:0] Pm;
  logic [WD-1:0] Res; logic [4:0] Flg;
  logic [2:0] boxed;
  if (WD == 64) assign boxed = '1;
  else          assign boxed = {&C[63:WD], &B[63:WD], &A[63:WD]};
  fpnew_fma_cut #(.FpFormat(fpnew_pkg::fp_format_e'(FMT)), .NumPipeRegs(0)) dut(.clk_i(1'b0), .rst_ni(1'b1), .operands_i({C[WD-1:0], B[WD-1:0], A[WD-1:0]}), .is_boxed_i(boxed),
    .rnd_mode_i(fpnew_pkg::roundmode_e'(Frm)), .op_i(np ? fpnew_pkg::FNMSUB : fpnew_pkg::FMADD), .op_mod_i(nz), .tag_i(1'b0), .mask_i(1'b0), .aux_i(1'b0), .in_valid_i(1'b1), .in_ready_o(), .flush_i(1'b0),
    .result_o(Res), .status_o(Flg), .extension_bit_o(), .tag_o(), .mask_o(), .aux_o(), .out_valid_o(), .out_ready_i(1'b1), .busy_o(), .reg_ena_i(1'b0), .early_out_valid_o());
  logic [63:0] wd; logic [4:0] fl;
  fma_spec #(PR, EW) spec(.A, .B, .C, .p, .np, .nz, .md(Frm), .wd, .fl);
  assign Pm = ~(spec.xi | spec.yi | spec.xn | spec.yn) ? p : Pfree;
  always_comb begin
    begin if (ASSUME) in_mode: assume (Frm <= 4); else pr_mode: assert (Frm <= 4); end
    begin if (ASSUME) in_zero: assume ((p == 0) == (spec.sx == 0 | spec.sy == 0)); else pr_zero: assert ((p == 0) == (spec.sx == 0 | spec.sy == 0)); end
    if (spec.sx[PR-1]) begin if (ASSUME) in_x: assume (p >= {1'b0, spec.sy, (PR-1)'(0)} & p <= {spec.sy, PR'(0)}); else pr_x: assert (p >= {1'b0, spec.sy, (PR-1)'(0)} & p <= {spec.sy, PR'(0)}); end
    if (spec.sy[PR-1]) begin if (ASSUME) in_y: assume (p >= {1'b0, spec.sx, (PR-1)'(0)} & p <= {spec.sx, PR'(0)}); else pr_y: assert (p >= {1'b0, spec.sx, (PR-1)'(0)} & p <= {spec.sx, PR'(0)}); end
  end

  // 1. the operands
  logic signed [15:0] Pe, Ze, Df;                                     // biased exponents of the product and the addend
  assign Pe = p == 0 ? 16'(2 - BIAS) : 16'(spec.ix + spec.iy + BIAS + 2*NF);
  assign Ze = spec.iz + 16'(BIAS + NF);
  assign Df = Ze - Pe;
  always_comb begin
    u_num: assert ({dut.info_a.is_nan, dut.info_b.is_nan, dut.info_c.is_nan, dut.info_a.is_signalling, dut.info_b.is_signalling, dut.info_c.is_signalling, dut.info_a.is_inf, dut.info_b.is_inf, dut.info_c.is_inf}
                == {spec.xn, spec.yn, spec.zn, spec.xs, spec.ys, spec.zs, spec.xi, spec.yi, spec.zi});
    if (spec.fin) begin
      u_sig:  assert (dut.mantissa_c == spec.sz & dut.mantissa_a == spec.sx & dut.mantissa_b == spec.sy);
      u_sign: assert (dut.tentative_sign == spec.pg & dut.operand_c.sign == spec.zg & dut.effective_subtraction == (spec.pg != spec.zg));
      u_exp:  assert (16'(dut.exponent_product) == Pe & 16'(dut.exponent_addend) == Ze & 16'(dut.exponent_difference) == Df);
      u_spec: assert (~dut.result_is_special);
    end
  end

  // 2. the sum
  logic KP, KZ, In, fin; logic [1:0] zone;
  logic Ss, Sticky; logic [F-1:0] Sm; logic signed [P.NE+1:0] Se; logic [G-1:0] Fr; logic [F+G-1:0] Z;
  logic [511:0] ex; logic signed [15:0] exe, Low, Up; logic exs;
  assign KP   = Df > PR + 2;
  assign KZ   = spec.sz != 0 & Df < -2*PR;
  assign In   = ~KP & ~KZ;
  assign zone = KP & p != 0 ? (spec.sz == 0 ? 2'd2 : 2'd1) : 2'd0;
  assign fin  = spec.fin & zone == ZONE;
  // what the RTL adds.  In zone 1, that is the product where it would be if the exponents were PR + 3 apart
  if (ZONE == 0) begin : exact
    assign {ex, exe, exs} = {spec.m, spec.e, spec.s};
  end else begin : exact
    assign ex  = ZONE == 2 ? 512'(p) : spec.zg == spec.pg ? (512'(spec.sz) << (2*PR + 2)) + 512'(p) : (512'(spec.sz) << (2*PR + 2)) - 512'(p);
    assign exe = spec.iz - 16'(2*PR + 2);
    assign exs = ZONE == 2 ? spec.pg : spec.zg;
  end
  assign {Sm, Sticky} = {dut.sum, dut.sticky_before_add};
  assign Ss = dut.final_sign;
  assign Se = (P.NE+2)'(KP ? Ze - 16'(PR + 3) : Pe);                  // the exponent of the product that the place of the sum corresponds to
  assign Z  = KP ? (F+G)'(spec.sz) << (3*PR + 4) : spec.sz == 0 ? '0 : (F+G)'(spec.sz) << 8'(2*PR + 1 + Df);
  assign Fr = (spec.pg != spec.zg) & Ss == spec.pg ? -Z[G-1:0] : Z[G-1:0];
  assign Low = 16'(Se) - 16'(BIAS + 2*NF + 2 + G);
  assign Up  = exe - Low;
  logic [471:0] Pw, Sum, Mus, Mu;
  assign Pw  = 472'(Pm) << (G + 2);
  assign Mu  = 472'(ex) << Up[7:0];
  shift_sum lem(.a(ZONE == 0 ? spec.xx[215:0] : 216'(spec.sz) << (2*PR + 2)), .b(ZONE == 0 ? 216'(spec.m2) : 216'(p)), .u(Up[7:0]), .sub(spec.pg != spec.zg));
  sum_swap swap(.x(Pw), .y(472'(Z)), .sub(spec.pg != spec.zg), .xy(Sum), .yx(Mus));
  logic two, sw; logic Add;                                           // both operands are there; the addend is the larger one; the sum is that of the two
  assign two = ZONE != 0 | spec.m2 != 0;
  assign sw  = ZONE != 0 | spec.sw;
  assign Add = ~KZ;
  always_comb if (fin) begin
    s_kill: assert (16'(dut.addend_shamt) == 16'(KP ? 0 : Df < -2*PR ? 3*PR + 4 : PR + 3 - Df) & 16'(dut.tentative_exponent) == (Df > 0 ? Ze : Pe));
    s_zero: assert (p != 0 | KP);
    if (Add) begin
      s_shift:  assert ({dut.addend_after_shift, dut.addend_sticky_bits} == Z & Sticky == (Fr != 0));
      s_up:     assert (Up >= 0 & Up <= 3*PR + 4);
      if (two) begin
        t_big:  assert ((ZONE != 0 | spec.xx >> 216 == 0) & lem.sa[8] == (sw ? 472'(Z) : Pw));
        if (~sw) t_ord0: assert (Sum == lem.big);
        if (sw)  t_ord1: assert (Mus == lem.big);
        t_pick: assert (ex == 512'(lem.m));
        t_shft: assert (Mu == lem.m << Up[7:0]);
        t_spec: assert (Sum == Mu);
        t_small:  assert (lem.sb[8] == (sw ? Pw : 472'(Z)));
      end else begin
        t_one:  assert ((sw ? 472'(Z) : Pw) == 472'(spec.m1) << Up[7:0] & (sw ? Pw : 472'(Z)) == 0);
        t_zero: assert (Sum == Mu);
      end
      t_rtl:    assert (472'({Sm, Fr}) == Sum);
      t_len:    assert (ex >> 216 == 0);
      if (~two) s_sum0: assert (472'({Sm, Fr}) == Mu);
      if (two)  s_sum1: assert (472'({Sm, Fr}) == Mu);
      if (ex != 0) s_sign: assert (Ss == exs);
    end
  end

  // 3. the RTL's rounding, with the values after the adder as its inputs
  logic signed [P.NE+1:0] SeQ;
  logic [WD-1:0] R; logic [4:0] Fq;
  assign SeQ = dut.addend_shamt_q == 0 ? (P.NE+2)'(dut.tentative_exponent_q) - (P.NE+2)'(PR + 3) : (P.NE+2)'(dut.exponent_product_q);
  fp_round #(F, 2*NF + 2, PR, EW) rs(.Sm(dut.sum_q), .SeS(SeQ), .Sticky(dut.sticky_before_add_q), .Ss(dut.final_sign_q), .Frm(dut.rnd_mode_q), .Result(R), .Flags(Fq));
  logic Anch;                                                         // the RTL takes the place of the leading 1 from the addend
  assign Anch = ~(dut.exponent_difference_q <= 0 | dut.effective_subtraction_q & dut.exponent_difference_q <= 2);
  logic signed [15:0] EL, K, J, nsh; logic up1, dn1;
  assign EL  = 16'(SeQ) + 16'(PR + 3);                                // E + L
  assign K   = rs.E >= 1 ? 16'(rs.L) : EL - 16'sd1;
  assign J   = rs.E >= 1 ? 16'd0 : 16'sd1 - 16'(rs.E);
  assign nsh = 16'(dut.norm_shamt);
  shift_twice tw(.m(512'(dut.sum_q)), .a(K[8:0]), .b(J[8:0]));
  assign dn1 = dut.sum_shifted[F];
  assign up1 = ~dut.sum_shifted[F] & ~dut.sum_shifted[F-1] & dut.normalized_exponent > 1;
  always_comb if (spec.fin) begin
    r_mode: assert (dut.rnd_mode_q <= 4 & ~dut.result_is_special_q);
    r_exp:  assert (dut.exponent_difference_q > PR + 2 ? dut.addend_shamt_q == 0 & dut.tentative_exponent_q >= 1
                  : 16'(dut.addend_shamt_q) == 16'(dut.exponent_difference_q < -2*PR ? 3*PR + 4 : PR + 3 - dut.exponent_difference_q) & 16'(dut.tentative_exponent_q) == 16'(dut.exponent_product_q) + (dut.exponent_difference_q > 0 ? 16'(dut.exponent_difference_q) : 16'd0));
    r_low:  assert (16'(dut.exponent_product_q) >= 2 - BIAS & 16'(dut.exponent_product_q) <= 3*BIAS & 16'(dut.tentative_exponent_q) <= 3*BIAS & 16'(dut.exponent_difference_q) + 16'(dut.exponent_product_q) >= 1);
    r_prod: assert (Anch | dut.sum_q >> (2*PR + 3) == 0);
    r_anch: assert (~Anch | ({1'b0, dut.sum_q} << dut.addend_shamt_q) >> (3*PR + 2) != 0 | dut.tentative_exponent_q == 1);
    r_top:  assert (~Anch | {1'b0, dut.sum_q} >> (F - 32'(dut.addend_shamt_q)) <= 1);
    r_none: assert (dut.sum_q != 0 | ~dut.sticky_before_add_q);
    r_tiny: assert (~dut.sticky_before_add_q | dut.exponent_product_q >= 1);
    if (dut.sum_q != 0) begin
      mid_exp: assert (16'(dut.pre_round_exponent) == (rs.E > 2*BIAS ? 2*BIAS : rs.E >= 1 ? 16'(rs.E) : 0));
      // both shift the sum left by K: the RTL in two steps, the specification to the leading 1 and back
      if (~Anch) v_lzc: assert (~dut.lzc_zeroes & 16'(rs.L) == 16'(dut.leading_zero_count) + 16'(PR + 1));
      v_low:  assert (EL >= 1);
      v_le:   assert (nsh <= 16'(rs.L) + 1);
      v_one:  assert (dut.sum_q[(F-1) - 32'(rs.L)] & rs.L < F);
      v_top:  assert (dut.sum_shifted[F] == (nsh == 16'(rs.L) + 1) & (dut.sum_shifted[F] | dut.sum_shifted[F-1] == (nsh == 16'(rs.L))));
      v_amt:  assert (K == nsh + 16'(up1) - 16'(dn1));
      v_rtl:  assert ({dut.final_mantissa, dut.sum_sticky_bits} == dut.sum_q << K[7:0]);
      v_j:    assert (K >= 0 & J >= 0 & K + J == 16'(rs.L) & rs.L < F);
      v_max:  assert (512'(rs.N) == 512'(dut.sum_q) << rs.L);
      v_add:  assert (10'(K[8:0]) + J[8:0] == 10'(rs.L));
      v_ns:   assert (512'(rs.N) == 512'(dut.sum_q) << (10'(K[8:0]) + J[8:0]));
      v_nn:    assert (512'(rs.N) == (512'(dut.sum_q) << K[8:0]) << J[8:0]);
      v_fit:  assert (((512'(dut.sum_q) << K[8:0]) << J[8:0]) >> J[8:0] == 512'(dut.sum_q) << K[8:0]);
      v_und:    assert (512'(rs.N) >> J[8:0] == 512'(dut.sum_q) << K[8:0]);
      v_spec: assert ((rs.E >= 1 ? 512'(rs.N) : 512'(rs.N) >> J[8:0]) == 512'(dut.sum_q) << K[8:0]);
      if (rs.E <= 2*BIAS) mid_sig: assert (dut.pre_round_mantissa == rs.T[NF+2:3] & dut.round_sticky_bits == {rs.Gd, rs.St});
      mid_big: assert (dut.of_before_round == (rs.E > 2*BIAS));
      round_res: assert (Res == R);
      round_flg: assert (Flg == Fq);
    end else round_zero: assert (Res == {dut.effective_subtraction_q ? dut.rnd_mode_q == 2 : dut.final_sign_q, (WD-1)'(0)} & Flg == 0);
  end

  // 4. the sum of the RTL is exact (near), or the addend is only a sticky bit (far)
  logic near, far, Mid; logic [F+G-1:0] Xx; logic [7:0] Ux;
  assign near = fin & Add & ex != 0;
  assign far  = fin & ~Add;
  assign Xx   = {Sm, Fr};
  assign Ux   = Up[7:0];
  norm_same #(F + G)                      ns(.m(ex), .x(Xx), .u(Ux));
  kr_same #(F + G, 2*NF + 2 + G, 0, PR, EW) ks(.en(near), .x(Xx), .Se, .s(Ss), .md(Frm));
  fma_link #(0, PR, EW, G)                lk(.en(near), .Sm, .Fr, .Se, .Ss, .Frm);
  assign Mid  = spec.d <= 3*PR + 1;                                   // the specification still adds exactly
  if (ZONE != 2) begin : fz
    far_same #(0, 0, PR, EW) fs(.en(far | ZONE == 1 & near), .m(spec.m), .kp(spec.sw), .sub(spec.s1 != spec.s2), .s(spec.s1), .m1(spec.m1), .m2(Mid ? spec.m2 : (2*PR)'(1)), .d(Mid ? spec.d[7:0] : 8'(PR + 2)), .Se((P.NE+2)'(spec.sw ? Ze : Pe)), .md(Frm));
  end
  if (ZONE == 0) begin : z
    always_comb begin
      if (far) cov_far: cover (Flg == 1 & Frm == 0);
      if (near) y_res: assert (spec.kres == ks.KR & spec.kfl == ks.KF);
      if (far) begin
        x_fsm:   assert (Sm == fz.fs.x & Sticky);
        x_fsign: assert (exs == Ss & spec.s1 == Ss & ~spec.sw & (spec.s1 == spec.s2) == (spec.pg == spec.zg));
        x_fd:    assert (spec.d >= PR + 2 & 16'(Se) == Pe & Pe == spec.e1 + 16'(BIAS) + 16'(2*PR - 2));
        x_fe:    assert (spec.ee == fz.fs.ee);
        y_fq:    assert (spec.q == fz.fs.q);
        y_fres:  assert (spec.kres == fz.fs.KR & spec.kfl == fz.fs.KF);
        y_frtl:  assert (fz.fs.R == rs.Result & fz.fs.Fl == rs.Flags);
      end
    end
  end else if (ZONE == 1) begin : z
    // both are the addend, just pushed over by a product that is somewhere below its last place
    far_same #(0, 0, PR, EW) fe(.en(near), .m(ex), .kp(1'b1), .sub(spec.s1 != spec.s2), .s(spec.s1), .m1(spec.m1), .m2(p), .d(8'(2*PR + 2)), .Se(fz.fs.Se), .md(Frm));
    always_comb if (near) begin
      w_far:  assert (spec.sw & spec.s1 == Ss & spec.s == Ss & spec.m1 == spec.sz & spec.m2 == p & (spec.s1 != spec.s2) == (spec.pg != spec.zg));
      w_e1:   assert (fe.ee == ks.ee);
      w_e2:   assert (spec.ee == fz.fs.ee);
      w_q:    assert (spec.q == fz.fs.q & fe.q == ks.q);
      w_rtl:  assert (fe.KR == ks.KR & fe.KF == ks.KF);
      w_can:  assert (fe.R == fz.fs.R & fe.Fl == fz.fs.Fl);
      w_spec: assert (spec.kres == fz.fs.KR & spec.kfl == fz.fs.KF);
    end
  end else begin : z
    // no addend: both are less than half of the smallest number
    always_comb if (near) begin
      w_low:  assert (spec.ee < 1 - BIAS - PR & rs.E < 1 - PR & spec.q[511] & rs.N[F-1] & spec.s == Ss);
      w_spec: assert (spec.kres == {spec.s, (WD-1)'(Frm == 2 & spec.s | Frm == 3 & ~spec.s)} & spec.kfl == 3);
      w_rtl:  assert (rs.Result == {rs.Ss, (WD-1)'(rs.Frm == 2 & rs.Ss | rs.Frm == 3 & ~rs.Ss)} & rs.Flags == 3);
    end
  end
  always_comb begin
    if (fin) begin
      x_exact: assert (~Add | (512'(Xx) == ex << Ux & ex >> 216 == 0));
      x_low:     assert (~Add | Low == exe - 16'(Ux));
      x_zero:  assert ((ex == 0) == (Sm == 0) & (Sm != 0 | ~Sticky));
      x_sign:  assert (ex == 0 | exs == Ss);
      x_pipe:  assert (Sm == dut.sum_q & Se == SeQ & Sticky == dut.sticky_before_add_q & Ss == dut.final_sign_q & Frm == dut.rnd_mode_q);
    end
    if (near) begin
      y_ok:    assert (ns.ok);
      y_q:     assert (ns.qm == ks.q);
      y_ee:    assert (16'd511 + exe - 16'({1'b0, ns.jm}) == ks.ee);
      y_fp:    assert (ks.R == lk.R1 & ks.Fl == lk.F1);
      y_short: assert (lk.R2 == rs.Result & lk.F2 == rs.Flags);
    end
  end

  // 5. the result
  logic [63:0] RB; assign RB = 64'(Res) | ~64'({WD{1'b1}});
  always_comb begin
    z_zone: assert (~spec.fin | zone == 0 | zone == 1 | zone == 2);
    if (~spec.fin)     z_special: assert (RB == wd & Flg == fl);
    if (fin & ex == 0) z_zero:    assert (RB == wd & Flg == fl);
    if (fin & ex != 0) z_num:     assert (RB == wd & Flg == fl);
    if (near)          cov_near:  cover (Flg[0] & Frm == 3);
    if (near & spec.pg != spec.zg) cov_sub: cover (Frm == 2);
  end
endmodule
