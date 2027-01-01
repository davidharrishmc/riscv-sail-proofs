///////////////////////////////////////////
// cvfpu_top.sv
//
// Purpose: The unmodified fpnew_fma of CVFPU, with its own multiplier, gives the result and flags of fma_spec.sv
//
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
////////////////////////////////////////////////////////////////////////////////////////////////

module cvfpu_top #(parameter PR = 53, EW = 11, FMT = 1, ZONE = 0) (input logic [63:0] A, B, C, input logic np, nz, input logic [2:0] Frm);
  localparam WD = PR + EW;
  logic [WD-1:0] Res; logic [4:0] Flg; logic [2:0] boxed;
  if (WD == 64) assign boxed = '1;
  else          assign boxed = {&C[63:WD], &B[63:WD], &A[63:WD]};
  // operands 0 and 1 are multiplied, and 2 is added.  Without pipeline registers, the outputs depend on nothing but these inputs
  fpnew_fma #(.FpFormat(fpnew_pkg::fp_format_e'(FMT)), .NumPipeRegs(0)) rtl(.clk_i(1'b0), .rst_ni(1'b1), .operands_i({C[WD-1:0], B[WD-1:0], A[WD-1:0]}), .is_boxed_i(boxed),
    .rnd_mode_i(fpnew_pkg::roundmode_e'(Frm)), .op_i(np ? fpnew_pkg::FNMSUB : fpnew_pkg::FMADD), .op_mod_i(nz), .tag_i(1'b0), .mask_i(1'b0), .aux_i(1'b0), .in_valid_i(1'b1), .in_ready_o(), .flush_i(1'b0),
    .result_o(Res), .status_o(Flg), .extension_bit_o(), .tag_o(), .mask_o(), .aux_o(), .out_valid_o(), .out_ready_i(1'b1), .busy_o(), .reg_ena_i(1'b0), .early_out_valid_o());

  // the design of the other steps, in which the product is a free value: here it is the true product
  cvfpu_core #(PR, EW, FMT, ZONE, 0) core(.A, .B, .C, .p(low.p), .Pfree(rtl.product), .np, .nz, .Frm);
  fma_prod #(PR, PR) low(.x(core.spec.sx), .y(core.spec.sy), .X(rtl.mantissa_a), .Y(rtl.mantissa_b));
  logic num; assign num = ~(core.spec.xi | core.spec.yi | core.spec.xn | core.spec.yn);
  logic Zone; assign Zone = ~core.spec.fin | core.zone == ZONE;       // together, the zones are all operands (z_zone)
  always_comb begin
    top_mode: assume (Frm <= 4);
    if (num) q_sig: assert (rtl.mantissa_a == core.spec.sx & rtl.mantissa_b == core.spec.sy);
    q_prod: assert (rtl.product == core.Pm);
    q_sum:  assert ({rtl.sum, rtl.final_sign, rtl.sticky_before_add} == {core.dut.sum, core.dut.final_sign, core.dut.sticky_before_add});
    q_lzc:  assert ({rtl.leading_zero_count, rtl.lzc_zeroes} == {core.dut.leading_zero_count, core.dut.lzc_zeroes});
    q_amt:  assert ({rtl.norm_shamt, rtl.normalized_exponent} == {core.dut.norm_shamt, core.dut.normalized_exponent});
    q_shf:  assert (rtl.sum_shifted == core.dut.sum_shifted);
    q_nrm:  assert ({rtl.final_mantissa, rtl.sum_sticky_bits, rtl.final_exponent} == {core.dut.final_mantissa, core.dut.sum_sticky_bits, core.dut.final_exponent});
    q_rnd:  assert ({rtl.rounded_sign, rtl.rounded_abs, rtl.result_zero, rtl.pre_round_abs, rtl.round_sticky_bits} == {core.dut.rounded_sign, core.dut.rounded_abs, core.dut.result_zero, core.dut.pre_round_abs, core.dut.round_sticky_bits});
    q_same: assert ({Res, Flg} == {core.Res, core.Flg});
    if (Zone) thm_result: assert ((64'(Res) | ~64'({WD{1'b1}})) == core.wd);
    if (Zone) thm_flags:  assert (Flg == core.fl);
    if (Zone & core.spec.fin) cov_res: cover (Flg[0]);
  end
endmodule
