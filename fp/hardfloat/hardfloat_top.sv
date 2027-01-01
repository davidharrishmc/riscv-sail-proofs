///////////////////////////////////////////
// hardfloat_top.sv
//
// Purpose: The unmodified mulAddRecFN of HardFloat, with its own multiplier, between fNToRecFN and recFNToFN, gives the result and flags of fma_spec.sv
//
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
////////////////////////////////////////////////////////////////////////////////////////////////

module hardfloat_top #(parameter PR = 53, EW = 11, FMT = 1, ZONE = 0) (input logic [63:0] A, B, C, input logic np, nz, input logic [2:0] Frm);
  localparam WD = PR + EW;
  logic [WD:0] ra, rb, rc, ro; logic [WD-1:0] Res; logic [4:0] Flg;
  fNToRecFN #(EW, PR) fa(.in(A[WD-1:0]), .out(ra));
  fNToRecFN #(EW, PR) fb(.in(B[WD-1:0]), .out(rb));
  fNToRecFN #(EW, PR) fc(.in(C[WD-1:0]), .out(rc));
  mulAddRecFN #(EW, PR) rtl(.control(1'b1), .op({np, nz}), .a(ra), .b(rb), .c(rc), .roundingMode(Frm), .out(ro), .exceptionFlags(Flg));
  recFNToFN #(EW, PR) fo(.in(ro), .out(Res));

  // the design of the other steps, in which the product is a free value: here it is the true product
  hardfloat_core #(PR, EW, FMT, ZONE, 0) core(.A, .B, .C, .p(low.p), .Pfree(own.n), .np, .nz, .Frm);
  norm_prod #(PR) low(.x(core.spec.sx), .y(core.spec.sy), .p(), .N());
  fma_prod #(PR, PR) sig(.x(core.spec.sx), .y(core.spec.sy), .X(core.spec.sx), .Y(core.spec.sy));
  mul_wide #(PR, 2*PR + 1) own(.x(rtl.mulAddRecFNToRaw.mulAddA), .y(rtl.mulAddRecFNToRaw.mulAddB), .w(), .n());       // the RTL multiplies in 2*PR + 1 bits
  fma_prod #(PR, PR) eq(.x(low.X), .y(low.Y), .X(rtl.mulAddRecFNToRaw.mulAddA), .Y(rtl.mulAddRecFNToRaw.mulAddB));
  logic num; assign num = ~(core.spec.xi | core.spec.yi | core.spec.xn | core.spec.yn);
  logic Zone; assign Zone = ~core.spec.fin | core.zone == ZONE;
  if (WD < 64) begin : box
    always_comb top_box: assume (&A[63:WD] & &B[63:WD] & &C[63:WD]);
  end
  always_comb begin
    top_mode: assume (Frm <= 4);
    if (num) q_sig: assert (rtl.mulAddRecFNToRaw.mulAddA == low.X & rtl.mulAddRecFNToRaw.mulAddB == low.Y);
    q_n:    assert (sig.p == low.p & eq.p == low.N);
    q_own:  assert (own.n == (2*PR)'(rtl.mulAddRecFNToRaw.mulAddA) * (2*PR)'(rtl.mulAddRecFNToRaw.mulAddB));
    q_wide: assert (rtl.mulAddRecFNToRaw.mulAddResult == own.w + rtl.mulAddRecFNToRaw.mulAddC);
    q_prod: assert (own.n == core.Pm);
    q_sum:  assert (rtl.mulAddRecFNToRaw.mulAddResult == core.dut.mulAddRecFNToRaw.mulAddResult);
    q_raw:  assert ({rtl.invalidExc, rtl.out_isNaN, rtl.out_isInf, rtl.out_isZero, rtl.out_sign, rtl.out_sExp, rtl.out_sig}
                 == {core.dut.invalidExc, core.dut.out_isNaN, core.dut.out_isInf, core.dut.out_isZero, core.dut.out_sign, core.dut.out_sExp, core.dut.out_sig});
    q_same: assert ({Res, Flg} == {core.Res, core.Flg});
    if (Zone) thm_result: assert ((64'(Res) | ~64'({WD{1'b1}})) == core.wd);
    if (Zone) thm_flags:  assert (Flg == core.fl);
    if (Zone & core.spec.fin) cov_res: cover (Flg[0]);
  end
endmodule
