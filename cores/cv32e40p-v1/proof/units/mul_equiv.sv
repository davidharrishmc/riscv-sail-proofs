// The RTL of cv32e40p_mult has the handshake of ../core/mult_model.sv for all inputs, and gives the product under the
// conditions Kept and Good.  mul_joint.sv shows that ../core/mdu_rule.sv implies them.  mult_model is that model under another name.
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

module mul_equiv import cv32e40p_pkg::*; (
  input logic        clk, rst_n, enable_i, short_subword_i, is_clpx_i, clpx_img_i, ex_ready_i,
  input mul_opcode_e operator_i,
  input logic [1:0]  short_signed_i, dot_signed_i, clpx_shift_i,
  input logic [31:0] op_a_i, op_b_i, op_c_i, dot_op_a_i, dot_op_b_i, dot_op_c_i,
  input logic [4:0]  imm_i
);
  logic [31:0] result_o;
  logic        multicycle_o, ready_o, MultiM, ReadyM;
  cv32e40p_mult dut(.*);
  mult_model    model(.*, .result_o(), .multicycle_o(MultiM), .ready_o(ReadyM));

  logic Started = 1'b0;
  always_ff @(posedge clk) Started <= 1'b1;
  always_comb if (~Started) start_in_reset: assume (~rst_n);
  `ifdef GUIDE
  // only for the searches of mutants.sh, the control included: a sign bit, 4 free bits at one end and equal ones between, so that a solver can finish
  function automatic logic Few(input logic [31:0] X);
    Few = X[30:4] == '0 | X[30:4] == '1 | X[26:0] == '0 | X[26:0] == '1;
  endfunction
  always_comb guide_few: assume (rst_n == Started & Few(op_a_i) & Few(op_b_i));
  `endif

  logic [2:0]  State;
  logic [31:0] A, B, Acc;
  logic [1:0]  Signs;
  logic        Kept, Good;                                   // the conditions have held since the start, and hold now
  assign State = dut.mulh_CS;
  always_ff @(posedge clk) begin
    Acc <= multicycle_o ? result_o : State == 0 ? 32'd0 : Acc;
    if (State == 0) {A, B, Signs, Kept} <= {op_a_i, op_b_i, short_signed_i, enable_i & operator_i == MUL_H & short_signed_i != 2'b10};
    else            Kept <= Kept & Good;
  end
  assign Good = enable_i & operator_i == MUL_H & op_a_i == A & op_b_i == B & short_signed_i == Signs & op_c_i == Acc;

  logic signed [33:0] LL, LH, HL, HH, Sum1, Sum2, CarryRes;
  logic [63:0]        Product, LowProduct;
  mul_split split(.A, .B, .Signs, .LL, .LH, .HL, .HH, .Product);
  mul_product #(32) low(.A(op_a_i), .B(op_b_i), .F(3'd0), .Product(LowProduct));
  low_half #(32)    half(.A(op_a_i), .B(op_b_i));            // the RTL multiplies signed numbers
  assign Sum1     = $signed({18'b0, LL[31:16]}) + LH;
  assign Sum2     = Sum1 + HL;
  assign CarryRes = $signed({dut.mulh_carry_q, Acc});

  always_comb if (rst_n) begin
    step1_state: assert (dut.mulh_CS == model.State & State <= 3'd4);
    step2_thm_ready: assert (ready_o == ReadyM & multicycle_o == MultiM);
    if (State != 3'd3) step2_carry: assert (~dut.mulh_carry_q);
    if (Kept) begin
      step3_signs: assert (Signs != 2'b10);
      if (State == 3'd1) step3_zero: assert (Acc == 0);
      if (State == 3'd2) step3_ll: assert (Acc == {16'b0, LL[31:16]});
      // opt can exchange the factors of a product, which an uninterpreted function does not allow
      if (State == 3'd2 & Good) prod_lh: assert (dut.short_mul == LH);
      if (State == 3'd3) step4_lh: assert (CarryRes == Sum1);
      if (State == 3'd4) step5_hl: assert (Acc == 32'(Sum2 >>> 16));
      if (State == 3'd4 & Good) step6_hh: assert (result_o == Acc + HH[31:0]);
      if (State == 3'd4 & Good) step7_thm: assert (result_o == Product[63:32]);
    end
    if (enable_i & operator_i == MUL_MAC32 & op_c_i == 0) step8_low: assert (result_o == LowProduct[31:0]);
    cov_mulh: cover (State == 3'd4 & Kept & Good & Signs == 2'b11 & A == '1 & B == 32'h80000000);
    cov_mulu: cover (State == 3'd4 & Kept & Good & Signs == 2'b00 & A == '1 & B == '1);
    cov_mul:  cover (enable_i & operator_i == MUL_MAC32 & op_c_i == 0 & result_o == 6);
  end
endmodule
