///////////////////////////////////////////
// hardfloat_core.sv
//
// Purpose: Prove that HardFloat's mulAddRecFN, between fNToRecFN and recFNToFN, gives the result and flags of fma_spec.sv, given the product
//
// Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
////////////////////////////////////////////////////////////////////////////////////////////////

import fp_format::*;

// ZONE 0: the sum is exact, or the addend is only a sticky bit.  1: the product is far below the addend, and not at its true place
module hardfloat_core #(parameter PR = 53, EW = 11, FMT = 1, ZONE = 0, ASSUME = 1) (
  input logic [63:0] A, B, C, input logic [2*PR-1:0] p, Pfree, input logic np, nz, input logic [2:0] Frm
);
  localparam NF = PR - 1, F = 3*PR + 4, G = PR, WD = PR + EW, BIAS = P.BIAS, LW = 3*PR + 3;
  // the design
  logic [2*PR-1:0] Pm;
  logic [WD:0] ra, rb, rc, ro; logic [WD-1:0] Res; logic [4:0] Flg;
  fNToRecFN #(EW, PR) fa(.in(A[WD-1:0]), .out(ra));
  fNToRecFN #(EW, PR) fb(.in(B[WD-1:0]), .out(rb));
  fNToRecFN #(EW, PR) fc(.in(C[WD-1:0]), .out(rc));
  mulAddRecFN_cut #(EW, PR) dut(.control(1'b1), .op({np, nz}), .a(ra), .b(rb), .c(rc), .roundingMode(Frm), .out(ro), .exceptionFlags(Flg));
  recFNToFN #(EW, PR) fo(.in(ro), .out(Res));

  logic [63:0] wd; logic [4:0] fl;
  fma_spec #(PR, EW) spec(.A, .B, .C, .p, .np, .nz, .md(Frm), .wd, .fl);
  // HardFloat multiplies normalized significands
  logic [5:0] lx, ly, lz; logic [6:0] lp;
  always_comb begin
    {lx, ly, lz} = '0;
    for (int i = 0; i < PR; i++) begin
      if (spec.sx[i]) lx = 6'(PR - 1 - i);
      if (spec.sy[i]) ly = 6'(PR - 1 - i);
      if (spec.sz[i]) lz = 6'(PR - 1 - i);
    end
  end
  assign lp = 7'(lx) + ly;
  assign Pm = ~(spec.xi | spec.yi | spec.xn | spec.yn) ? p << lp : Pfree;
  if (WD < 64) begin : box
    always_comb begin if (ASSUME) in_box: assume (&A[63:WD] & &B[63:WD] & &C[63:WD]); else pr_box: assert (&A[63:WD] & &B[63:WD] & &C[63:WD]); end     // HardFloat knows nothing of NaN boxes
  end
  always_comb begin
    begin if (ASSUME) in_mode: assume (Frm <= 4); else pr_mode: assert (Frm <= 4); end
    begin if (ASSUME) in_zero: assume ((p == 0) == (spec.sx == 0 | spec.sy == 0)); else pr_zero: assert ((p == 0) == (spec.sx == 0 | spec.sy == 0)); end
    if (p != 0) begin if (ASSUME) in_norm: assume (|((p << lp) >> (2*PR - 2)) & (p << lp) >> lp == p); else pr_norm: assert (|((p << lp) >> (2*PR - 2)) & (p << lp) >> lp == p); end   // (sx << lx) * (sy << ly) has 2*PR-1 or 2*PR bits
  end

  // 1. the operands
  logic signed [15:0] Pe, Ze, Zr, Df;                                 // biased exponents of the normalized product and addend, and of the addend as it is
  logic sub;
  assign Zr  = spec.iz + 16'(BIAS + NF);
  assign Pe  = 16'(spec.ix + spec.iy + BIAS + 2*NF) - 16'({1'b0, lp});
  assign Ze  = Zr - 16'({1'b0, lz});
  assign Df  = Ze - Pe;
  assign sub = spec.pg != spec.zg;
  logic [PR:0] sigA, sigB, sigC; logic signed [EW+1:0] seA, seB, seC;
  assign {sigA, sigB, sigC} = {dut.mulAddRecFNToRaw.mulAddToRaw_preMul.sigA, dut.mulAddRecFNToRaw.mulAddToRaw_preMul.sigB, dut.mulAddRecFNToRaw.mulAddToRaw_preMul.sigC};
  assign {seA, seB, seC} = {dut.mulAddRecFNToRaw.mulAddToRaw_preMul.sExpA, dut.mulAddRecFNToRaw.mulAddToRaw_preMul.sExpB, dut.mulAddRecFNToRaw.mulAddToRaw_preMul.sExpC};
  always_comb begin
    u_num: assert ({dut.mulAddRecFNToRaw.mulAddToRaw_preMul.isNaNA, dut.mulAddRecFNToRaw.mulAddToRaw_preMul.isNaNB, dut.mulAddRecFNToRaw.mulAddToRaw_preMul.isNaNC, dut.mulAddRecFNToRaw.mulAddToRaw_preMul.isSigNaNA, dut.mulAddRecFNToRaw.mulAddToRaw_preMul.isSigNaNB,
                    dut.mulAddRecFNToRaw.mulAddToRaw_preMul.isSigNaNC, dut.mulAddRecFNToRaw.mulAddToRaw_preMul.isInfA, dut.mulAddRecFNToRaw.mulAddToRaw_preMul.isInfB, dut.mulAddRecFNToRaw.mulAddToRaw_preMul.isInfC}
                == {spec.xn, spec.yn, spec.zn, spec.xs, spec.ys, spec.zs, spec.xi, spec.yi, spec.zi});
    if (spec.fin) begin
      u_zero: assert ({dut.mulAddRecFNToRaw.mulAddToRaw_preMul.isZeroA, dut.mulAddRecFNToRaw.mulAddToRaw_preMul.isZeroB, dut.mulAddRecFNToRaw.mulAddToRaw_preMul.isZeroC} == {spec.sx == 0, spec.sy == 0, spec.sz == 0});
      u_sig:  assert (sigA == {1'b0, spec.sx << lx} & sigB == {1'b0, spec.sy << ly} & sigC == {1'b0, spec.sz << lz});
      u_lead: assert ((spec.sz == 0 | sigC[PR-1]) & sigC[PR-1:0] >> lz == spec.sz);
      u_sign: assert (dut.mulAddRecFNToRaw.mulAddToRaw_preMul.signProd == spec.pg & dut.mulAddRecFNToRaw.mulAddToRaw_preMul.opSignC == spec.zg & dut.mulAddRecFNToRaw.mulAddToRaw_preMul.doSubMags == sub);
      if (spec.sx != 0) u_ea: assert (16'(seA) == spec.ix + 16'(NF + 2**EW) - 16'({1'b0, lx}));
      if (spec.sy != 0) u_eb: assert (16'(seB) == spec.iy + 16'(NF + 2**EW) - 16'({1'b0, ly}));
      if (spec.sz != 0) u_ec: assert (16'(seC) == spec.iz + 16'(NF + 2**EW) - 16'({1'b0, lz}));
      if (spec.sz != 0) u_lo: assert (Ze >= 1 - NF & Ze <= 2*BIAS & Zr >= 1 & (lz == 0 | Zr == 1));
      if (p != 0)       u_pe: assert (Pe >= 2 - BIAS - 2*NF & Pe <= 3*BIAS);
      u_spec: assert (dut.mulAddRecFNToRaw.mulAddToRaw_preMul.specialCase == (p == 0 & spec.sz == 0));
    end
  end

  // 2. the exact sum, in the fixed-point format of the other proofs: the last bit of the product is bit G+2 of {Sm, Fr}
  logic KP, KZ, In, fin, zone, two, sw;
  logic Ss, Sticky; logic [F-1:0] Sm; logic signed [P.NE+1:0] Se; logic [G-1:0] Fr; logic [F+G-1:0] Z;
  logic [PR-1:0] Cz;
  logic [511:0] ex; logic signed [15:0] exe, Low, Up; logic exs;
  assign Cz   = spec.sz << lz;
  assign KP   = p == 0 | spec.sz != 0 & Df > PR + 2;
  assign KZ   = ~KP & spec.sz != 0 & Df < -2*PR;
  assign In   = ~KP & ~KZ;
  assign zone = KP & p != 0;
  assign fin  = spec.fin & zone == ZONE;
  if (ZONE == 0) begin : exact
    assign {ex, exe, exs} = {spec.m, spec.e, spec.s};
  end else begin : exact
    assign ex  = ~sub ? (512'(Cz) << (2*PR + 2)) + 512'(Pm) : (512'(Cz) << (2*PR + 2)) - 512'(Pm);
    assign exe = Low + 16'(G + 2);
    assign exs = spec.zg;
  end
  assign Se = (P.NE+2)'(KP ? Ze - 16'(PR + 3) : Pe);
  assign Z  = KP ? (F+G)'(Cz) << (3*PR + 4) : spec.sz == 0 ? '0 : KZ ? (F+G)'(1) : (F+G)'(Cz) << 8'(2*PR + 1 + Df);
  assign Low = 16'(Se) - 16'(BIAS + 2*NF + 2 + G);
  assign Up  = exe - Low;
  logic [471:0] Pw, Sum, Mus, Mu;
  assign Pw  = 472'(Pm) << (G + 2);
  assign Mu  = 472'(ex) << Up[7:0];
  assign {Sm, Fr} = Sum[F+G-1:0];
  assign Sticky = Fr != 0;
  assign Ss  = sub & Pw < 472'(Z) ? spec.zg : spec.pg;
  shift_sum lem(.a(ZONE == 0 ? spec.xx[215:0] : 216'(Cz) << (2*PR + 2)), .b(ZONE == 0 ? 216'(spec.m2) : 216'(Pm)), .u(Up[7:0]), .sub);
  sum_swap swap(.x(Pw), .y(472'(Z)), .sub, .xy(Sum), .yx(Mus));
  assign two = ZONE != 0 | spec.m2 != 0;
  assign sw  = ZONE != 0 | spec.sw;
  // the shifts that put the significands there, as one shift each
  logic [8:0] nz_, np_, nx, nl;
  assign nz_ = KP ? 9'(3*PR + 4) : 9'(2*PR + 1 + Df);
  assign np_ = 9'(G + 2);
  assign nx  = {1'b0, spec.d[7:0]};
  shift_twice tz(.m(512'(spec.sz)), .a(9'(lz)), .b(nz_));
  shift_twice tp(.m(512'(p)), .a(9'(lp)), .b(np_));
  shift_twice ta(.m(512'(spec.m1)), .a(nx), .b(9'(Up[7:0])));
  always_comb if (fin & ~KZ & ZONE == 0 & spec.m2 != 0) begin
    a_num:  assert (spec.d >= 0 & spec.d < 256 & 16'(nx) + Up < 512 & 16'(nz_) == (KP ? 16'(3*PR + 4) : 16'(2*PR + 1) + Df)
                    & (spec.sw ? 16'(nx) + Up == 16'(lz) + 16'(nz_) & Up == 16'(lp) + 16'(np_) : 16'(nx) + Up == 16'(lp) + 16'(np_) & Up == 16'(lz) + 16'(nz_)));
    a_zfit: assert (512'(Z) == 512'(Cz) << nz_ & 512'(Cz) == 512'(spec.sz) << 9'(lz));
    a_pfit: assert (512'(Pw) == 512'(Pm) << np_ & 512'(Pm) == 512'(p) << 9'(lp));
    a_zz:    assert (512'(Z) == 512'(spec.sz) << (10'(lz) + nz_));
    a_pp:    assert (512'(Pw) == 512'(p) << (10'(lp) + np_));
    a_xx:   assert (spec.xx == 512'(spec.m1) << nx);
    a_xfit: assert (spec.xx << 9'(Up[7:0]) == 512'(spec.m1) << (10'(nx) + 9'(Up[7:0])));
    a_xlen: assert (spec.xx >> 216 == 0);
  end
  always_comb if (fin) begin
    s_top: assert (Sum >> (F + G) == 0 & (KZ | Df >= -2*PR | KP | spec.sz == 0));
    if (~KZ & (two | ex != 0)) begin
      s_up:     assert (Up >= 0 & Up <= 4*PR + 3);
      if (two) begin
        t_big:  assert ((ZONE != 0 | spec.xx >> 216 == 0) & lem.sa[8] == (sw ? 472'(Z) : Pw));
        t_small:  assert (lem.sb[8] == (sw ? Pw : 472'(Z)));
        if (~sw) t_ord0: assert (Sum == lem.big);
        if (sw)  t_ord1: assert (Mus == lem.big);
        t_pick: assert (ex == 512'(lem.m));
        t_shft: assert (Mu == lem.m << Up[7:0]);
        t_spec: assert (Sum == Mu);
      end else begin
        t_one:  assert ((sw ? 472'(Z) : Pw) == 472'(spec.m1) << Up[7:0] & (sw ? Pw : 472'(Z)) == 0);
        t_zero: assert (Sum == Mu);
      end
      t_len:    assert (ex >> 216 == 0);
      if (ex != 0) s_sign: assert (Ss == exs);
    end
  end

  // 3. HardFloat's sum: the same number without its last bits, which are one sticky bit
  logic [LW-1:0] S3, zs, al, sg; logic CD; logic [7:0] dst; logic signed [EW+1:0] xSum;
  logic [2*PR+2:0] nab; logic nsg;
  assign S3   = {Sm[F-1:2], Sm[1:0] != 0 | Sticky};
  assign zs   = {Z[F+G-1:G+2], Z[G+1:0] != 0};
  assign al   = dut.mulAddRecFNToRaw.mulAddToRaw_preMul.alignedSigC;
  assign CD   = dut.mulAddRecFNToRaw.mulAddToRaw_preMul.CIsDominant;
  assign dst = 8'(dut.mulAddRecFNToRaw.mulAddToRaw_preMul.CAlignDist);
  assign xSum = dut.mulAddRecFNToRaw.mulAddToRaw_preMul.sExpSum;
  assign sg   = dut.mulAddRecFNToRaw.mulAddToRaw_postMul.sigSum;
  assign nab  = dut.mulAddRecFNToRaw.mulAddToRaw_postMul.notCDom_absSigSum;
  assign nsg  = dut.mulAddRecFNToRaw.mulAddToRaw_postMul.notCDom_signSigSum;
  logic [PR+2:0] osig; logic signed [EW+1:0] osx; logic [3*PR+3:0] W; logic [7:0] nd;
  assign osig = dut.mulAddRecFNToRaw.out_sig;
  assign osx  = dut.mulAddRecFNToRaw.out_sExp;
  assign nd   = 8'(dut.mulAddRecFNToRaw.mulAddToRaw_postMul.notCDom_nearNormDist);
  assign W    = CD ? (3*PR+4)'(S3) << dst : (3*PR+4)'(S3) << nd;
  // the exact sum, rounded once, and what HardFloat keeps of it, rounded once
  fp_round #(F, 2*NF + 2, PR, EW) rs(.Sm, .SeS(Se), .Sticky, .Ss, .Frm, .Result(), .Flags());
  hf_round #(0, PR, EW) hf(.en(spec.fin & ex != 0 & fin), .sig(osig), .sExp(osx), .sign(Ss), .md(Frm));
  logic [F-1:0] V; logic signed [15:0] wl;                             // S3 where Sm has it; the place of the leading 1 in W
  assign V  = {S3, 1'b0};
  assign wl = CD ? (W[3*PR+3] ? 16'(3*PR + 3) : W[3*PR+2] ? 16'(3*PR + 2) : 16'(3*PR + 1)) : W[2*PR+3] ? 16'(2*PR + 3) : 16'(2*PR + 2);
  always_comb if (fin & ~(p == 0 & spec.sz == 0)) begin
    h_dom:  assert (CD == (spec.sz != 0 & (KP | Df >= 3)));
    if (spec.sz != 0) h_dist: assert (16'(dst) == 16'(KP ? 0 : PR + 3 - Df > 3*PR + 2 ? 3*PR + 2 : PR + 3 - Df));
    h_exp:  assert (xSum == (EW+2)'((CD ? Ze : Pe + 16'sd3) + 16'(2**EW - BIAS)));                 // it can wrap here, and wraps back below
    h_al:   assert (al == (sub ? ~zs : zs));
    h_sum:  assert (sg == {{(PR+2){1'b0}}, Pm, 1'b0} + al);
    h_s3:   assert (S3 == (~sub ? {{(PR+2){1'b0}}, Pm, 1'b0} + zs : Ss == spec.zg ? zs - {{(PR+2){1'b0}}, Pm, 1'b0} : {{(PR+2){1'b0}}, Pm, 1'b0} - zs));
    if (~CD) begin
      n_abs:  assert (S3 == (3*PR+3)'(nab));
      n_sign: assert (S3 == 0 | nsg == (Ss != spec.pg));
      n_nd:   assert (nd <= 2*PR + 4 & (S3 == 0 | (W >> (2*PR + 4) == 0 & W[2*PR+3 -: 2] != 0)));
      n_out:  assert (osig == {W[2*PR+3 -: PR+2], W[PR+1:0] != 0});
      n_low:  assert (S3 == 0 | nd >= 2 | Pe <= 2*BIAS);
      n_exp:  assert (S3 == 0 | 16'(osx) == Pe + 16'sd3 + 16'(2**EW - BIAS) - 16'(nd));
    end else begin
      c_sign: assert (Ss == spec.zg & S3 != 0);
      c_dst:  assert (dst <= PR);
      c_w:    assert (sub ? ~W[3*PR+3] & W[3*PR+2 -: 2] != 0 : W[3*PR+3 -: 2] != 0);
      c_out:  assert (osig == (sub ? {W[3*PR+2 -: PR+2], W[2*PR:0] != 0} : {W[3*PR+3 -: PR+2], W[2*PR+1:0] != 0}));
      c_exp:  assert (16'(osx) == Ze + 16'(2**EW - BIAS) - 16'(sub));
    end
    k_sign: assert (S3 == 0 | dut.mulAddRecFNToRaw.out_sign == Ss);
    k_zero: assert (dut.mulAddRecFNToRaw.out_isZero == (S3 == 0));
    k_flag: assert (~dut.mulAddRecFNToRaw.invalidExc & ~dut.mulAddRecFNToRaw.out_isNaN & ~dut.mulAddRecFNToRaw.out_isInf);
    k_big:  assert (Sm[1:0] == 0 & ~Sticky | Sm >> (PR + 6) != 0);
    k_s3:   assert ((S3 == 0) == (Sm == 0 & ~Sticky));
    if (S3 != 0) begin
      q_exp:  assert (hf.fp.E == rs.E);
      q_l:    assert (16'(rs.L) == 16'(3*PR + 2) - wl + 16'(CD ? dst : nd) & rs.L < F);
      q_w:    assert (V << rs.L == F'(W) << 8'(16'(3*PR + 3) - wl));
      q_sm:   assert ((V << rs.L) >> (F - PR - 1) == rs.N >> (F - PR - 1) & ((V << rs.L) << (PR + 1) != 0) == (rs.N << (PR + 1) != 0 | Sticky));
      q_top:  assert (hf.fp.Top[NF+3:2] == rs.Top[NF+3:2] & (hf.fp.Top[1:0] != 0) == (rs.Top[1:0] != 0 | rs.Rest));
      q_res:  assert (hf.R == rs.Result & hf.Fl == rs.Flags);
      q_rtl:  assert (Res == hf.H & Flg == hf.Hl);
    end
  end

  // 4. the sum is exact (near), or the addend is only a sticky bit (far)
  logic near, far, Mid; logic [F+G-1:0] Xx; logic [7:0] Ux;
  assign near = fin & ~KZ & ex != 0;
  assign far  = fin & KZ;
  assign Xx   = {Sm, Fr};
  assign Ux   = Up[7:0];
  norm_same #(F + G)                      ns(.m(ex), .x(Xx), .u(Ux));
  kr_same #(F + G, 2*NF + 2 + G, 0, PR, EW) ks(.en(near), .x(Xx), .Se, .s(Ss), .md(Frm));
  fma_link #(0, PR, EW, G, 2 - BIAS - 2*NF) lk(.en(near), .Sm, .Fr, .Se, .Ss, .Frm);
  assign Mid  = spec.d <= 3*PR + 1;                                   // the specification still adds exactly
  if (ZONE == 0) begin : z
    far_same #(0, 0, PR, EW, 1) fs(.en(far), .m(spec.m), .kp(1'b0), .sub(spec.s1 != spec.s2), .s(spec.s1), .m1(Pm), .m2(Mid ? spec.m2 : (2*PR)'(1)), .d((Mid ? spec.d[7:0] : 8'(PR + 2)) - 8'(lp)), .Se((P.NE+2)'(Pe)), .md(Frm));
    logic [7:0] dm; assign dm = Mid ? spec.d[7:0] : 8'(PR + 2);
    shift_twice tm(.m(512'(p)), .a(9'(lp)), .b(9'(8'(dm - lp))));             // r[9] = (p << lp) << (dm - lp)
    always_comb begin
      if (far) begin
        o_num: assert (dm >= lp & 10'(lp) + 9'(8'(dm - lp)) == 10'(dm));
        o_sh:  assert (512'(Pm) == 512'(p) << 9'(lp));
        o_r:   assert (512'(Pm) << 9'(8'(dm - lp)) == tm.r[9]);
        o_c:   assert (tm.c[9] == 10'(dm));
        o_t:   assert (tm.r[9] == tm.t[9]);
        o_p:   assert (tm.t[9] == 512'(p) << 10'(dm));
        o_q:   assert (512'(Pm) << 9'(8'(dm - lp)) == 512'(p) << 10'(dm));
        o_m:   assert (spec.m == (sub ? (512'(p) << 10'(dm)) - 512'(fs.m2) : (512'(p) << 10'(dm)) + 512'(fs.m2)));
      end
      if (near) y_res: assert (spec.kres == ks.KR & spec.kfl == ks.KF);
      if (far) begin
        cov_far: cover (Flg == 1 & Frm == 0);
        x_fsm:   assert (Sm == fs.x & Sticky);
        x_fsign: assert (spec.s == Ss & spec.s1 == Ss & ~spec.sw & (spec.s1 == spec.s2) == ~sub);
        x_fd:    assert (spec.d >= 3 + lp & Pe == spec.e1 + 16'(BIAS) + 16'(2*PR - 2) - 16'({1'b0, lp}) & lp <= NF);
        x_fe:    assert (spec.ee == fs.ee);
        y_fq:    assert (spec.q == fs.q);
        y_fres:  assert (spec.kres == fs.KR & spec.kfl == fs.KF);
        y_frtl:  assert (fs.R == rs.Result & fs.Fl == rs.Flags);
      end
    end
  end else begin : z
    // both are the addend, just pushed over by a product that is somewhere below its last place
    far_same #(0, 0, PR, EW, 1) fs(.en(near), .m(spec.m), .kp(1'b1), .sub(spec.s1 != spec.s2), .s(spec.s1), .m1(spec.m1), .m2(Mid ? spec.m2 : (2*PR)'(1)), .d(Mid ? spec.d[7:0] : 8'(PR + 2)), .Se((P.NE+2)'(Zr)), .md(Frm));
    far_same #(0, 0, PR, EW, 1) fe(.en(near), .m(ex), .kp(1'b1), .sub(spec.s1 != spec.s2), .s(spec.s1), .m1(spec.m1), .m2(Pm), .d(8'(2*PR + 2) + 8'(lz)), .Se((P.NE+2)'(Zr)), .md(Frm));
    always_comb if (near) begin
      w_far:  assert (spec.sw & spec.s1 == Ss & spec.s == Ss & spec.m1 == spec.sz & spec.m2 == p & (spec.s1 != spec.s2) == sub);
      w_e1:   assert (fe.ee == ks.ee);
      w_e2:   assert (spec.ee == fs.ee);
      w_q:    assert (spec.q == fs.q & fe.q == ks.q);
      w_rtl:  assert (fe.KR == ks.KR & fe.KF == ks.KF);
      w_can:  assert (fe.R == fs.R & fe.Fl == fs.Fl);
      w_spec: assert (spec.kres == fs.KR & spec.kfl == fs.KF);
    end
  end
  always_comb begin
    if (near) begin
      x_exact: assert (512'(Xx) == ex << Ux & ex >> 216 == 0);
      x_low:   assert (Low == exe - 16'(Ux));
      x_sign:  assert (exs == Ss);
      y_ok:    assert (ns.ok);
      y_q:     assert (ns.qm == ks.q);
      y_ee:    assert (16'd511 + exe - 16'({1'b0, ns.jm}) == ks.ee);
      y_fp:    assert (ks.R == lk.R1 & ks.Fl == lk.F1);
      y_short: assert (lk.R2 == rs.Result & lk.F2 == rs.Flags);
    end
    if (fin) x_zero: assert ((ex == 0) == (Sm == 0) & (Sm != 0 | ~Sticky));
  end

  // 5. the result
  logic [63:0] RB; assign RB = 64'(Res) | ~64'({WD{1'b1}});
  always_comb begin
    if (~spec.fin)     z_special: assert (RB == wd & Flg == fl);
    if (fin & ex == 0) z_zero:    assert (RB == wd & Flg == fl);
    if (fin & ex != 0) z_num:     assert (RB == wd & Flg == fl);
    if (near)          cov_near:  cover (Flg[0] & Frm == 3);
    if (near & sub)    cov_sub:   cover (Frm == 2);
  end
endmodule
