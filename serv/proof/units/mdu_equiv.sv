// The RTL of mdu_top has the control of ../core/mdu_model.sv and gives the results of mdu_result.sv, if the core follows ../core/mdu_rule.sv.
// The quotient bits are related to div_long.sv, a long division that is proved by itself.
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

module mdu_equiv (
  input logic        clk, rst, valid,
  input logic [31:0] A, B,
  input logic [2:0]  Op
);
  logic        Ready, ReadyM, Rule;
  logic [31:0] Rd, RdM, Result;
  mdu_top   dut(.i_clk(clk), .i_rst(rst), .i_mdu_rs1(A), .i_mdu_rs2(B), .i_mdu_op(Op), .i_mdu_valid(valid), .o_mdu_ready(Ready), .o_mdu_rd(Rd));
  mdu_model model(.i_clk(clk), .i_rst(rst), .i_mdu_rs1(A), .i_mdu_rs2(B), .i_mdu_op(Op), .i_mdu_valid(valid), .o_mdu_ready(ReadyM), .o_mdu_rd(RdM));
  mdu_rule  rule(.clk, .rst, .Valid(valid), .Ready, .Op, .A, .B, .Rule);
  mdu_result #(32) result(.F(Op), .A, .B, .Result);

  // The model's registers start with any value, and so with those of the RTL.
  logic Started = 1'b0;
  always_ff @(posedge clk) Started <= 1'b1;
  always_comb begin
    start_in_reset: assume (Started | rst);
    start_same: assume (Started | (dut.mul_en == model.mul_en & dut.mul_done == model.mul_done & dut.div_ready == model.div_ready & dut.quotient_msk == model.quotient_msk));
    start_divreset: assume (~rst | ~dut.div_ready);
    follow_rule: assume (Rule);
  end

  // long division of the absolute values
  logic        Signed, Prep, Active;
  logic [31:0] AbsA, AbsB, Dividend, Divisor, Rest;
  logic [63:0] Quot;
  logic [5:0]  Left;
  assign Signed = ~Op[0];
  assign AbsA   = Signed & A[31] ? -A : A;
  assign AbsB   = Signed & B[31] ? -B : B;
  assign Prep   = valid & Op[2] & ~dut.running & ~dut.div_ready & ~rst;
  div_long long(.clk, .Start(Prep), .Advance(dut.running), .DividendIn(AbsA), .DivisorIn(AbsB), .LeftIn(6'd32), .Dividend, .Divisor, .Rest, .Quot, .Left, .Active);

  logic [63:0] Product;
  mul_product #(32) product(.A, .B, .F(Op), .Product);

  logic Dividing;
  assign Dividing = dut.running | dut.div_ready;
  always_comb begin
    step1_control: assert (~Started | (dut.mul_en == model.mul_en & dut.mul_done == model.mul_done & dut.div_ready == model.div_ready & dut.running == model.running & dut.quotient_msk == model.quotient_msk));
    if (~Started) step1_first: assert (rule.Quiet == 0 & ~rule.Asked);
    if (Started) step1_quiet: assert ((rule.Quiet == 0 | ~dut.mul_en) & (rule.Quiet != 2'd2 | ~dut.mul_done) & rule.Quiet != 2'd3);
    if (Started) step1_thm_ready: assert (Ready == ReadyM);
    if (~rst & Started) begin
      step1_asked: assert ((~Dividing | (rule.Asked & rule.Last[66])) & ~(dut.running & dut.div_ready));
      step1_mul:   assert (~(rule.Asked & rule.Last[66]) | (~dut.mul_en & ~dut.mul_done));
      step1_kind:  assert (~(rule.Asked & dut.mul_done) | dut.mul_en);
      if (Dividing) begin
        step2_long: assert (Active & Dividend == AbsA & Divisor == AbsB & Left <= 6'd32 & Quot[63:32] == 0);
        step2_rest: assert (B == 0 | 64'(Rest) < (64'(AbsB) << Left));
        step2_low:  assert ((Quot & ((64'd1 << Left) - 64'd1)) == 0);
        step2_sign: assert (dut.outsign == (Signed & (Op[1] ? A[31] : (A[31] ^ B[31]) & B != 0)));
      end
      if (dut.running) begin
        step2_msk:   assert (dut.quotient_msk == (Left == 0 ? 32'd0 : 32'd1 << (Left - 6'd1)));
        step2_regs:  assert (dut.dividend == Rest & dut.quotient == Quot[31:0]);
        if (Left != 0) step2_divisor: assert (dut.divisor == 63'(64'(AbsB) << (Left - 6'd1)));
        step2_zero:  assert (B != 0 | (Rest == (Left == 6'd32 ? AbsA : Rest) & Rest == AbsA & Quot[31:0] == ~32'((64'd1 << Left) - 64'd1)));
      end
      if (dut.div_ready) begin
        step2_left: assert (Left == 0);
        step2_rd:   assert (dut.div_rd == (Op[1] ? (Signed & A[31] ? -Rest : Rest) : (Signed & (A[31] ^ B[31]) & B != 0 ? -Quot[31:0] : Quot[31:0])));
        step2_rdz:  assert (B != 0 | dut.div_rd == (Op[1] ? A : 32'hffffffff));
      end
      // multiplier: the operands are registered, then the product
      if (dut.mul_en) step3_a: assert (~rule.Asked | Op[2] | (dut.rdata_a == {(Op[1:0] == 2'b01 | Op[1:0] == 2'b10 | Op[1:0] == 2'b00) & A[31], A} & dut.rdata_b == {~Op[1] & B[31], B}));
    end
  end
  logic [63:0] PA, PB;                                       // the same product in the form of the RTL
  assign PA = {{32{(Op[1:0] != 2'b11) & A[31]}}, A};
  assign PB = {{32{~Op[1] & B[31]}}, B};
  always_comb if (~rst & Started) begin
    if (rule.Asked & dut.mul_done & ~Op[2]) step4_rd: assert (dut.rd == PA * PB);
    if (valid & Ready) step6_thm: assert (Rd == Result);
    cov_mul:  cover (valid & Ready & Op == 3'd2 & A == -32'd23 & B == 32'd7);
    cov_neg:  cover (valid & Ready & Op == 3'd6 & A == -32'd23 & B == 32'd7);
    cov_over: cover (valid & Ready & Op == 3'd4 & A == 32'h80000000 & B == '1);
    cov_zero: cover (valid & Ready & Op == 3'd5 & B == 0 & A == 5);
  end
  low_half #(32) low(.A, .B);
endmodule
