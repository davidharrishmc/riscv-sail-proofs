// The RTL of cv32e40p_alu with its divider behaves like the same ALU with ../core/div_model.sv for all inputs, except for the
// result of a division, and that is the quotient or remainder when the operands stay (Kept and Good).  div_joint.sv shows that ../core/mdu_rule.sv implies this.
// alu_with_model is the RTL of cv32e40p_alu with the divider replaced by the model.
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

module div_equiv import cv32e40p_pkg::*; (
  input logic        clk, rst_n, enable_i, is_clpx_i, is_subrot_i, ex_ready_i,
  input alu_opcode_e operator_i,
  input logic [31:0] operand_a_i, operand_b_i, operand_c_i,
  input logic [1:0]  vector_mode_i, imm_vec_ext_i, clpx_shift_i,
  input logic [4:0]  bmask_a_i, bmask_b_i
);
  logic [31:0] result_o, ResultM;
  logic        comparison_result_o, ready_o, CompM, ReadyM, IsDiv;
  cv32e40p_alu   dut(.*);
  alu_with_model model(.*, .result_o(ResultM), .comparison_result_o(CompM), .ready_o(ReadyM));

  logic Started = 1'b0;
  always_ff @(posedge clk) Started <= 1'b1;
  always_comb if (~Started) start_in_reset: assume (~rst_n);
  `ifdef GUIDE
  // only for the searches of mutants.sh, the control included: a sign bit, 4 free bits at one end and equal ones between, so that a solver can finish
  function automatic logic Few(input logic [31:0] X);
    Few = X[30:4] == '0 | X[30:4] == '1 | X[26:0] == '0 | X[26:0] == '1;
  endfunction
  always_comb if (Started) guide_few: assume (rst_n & Few(operand_a_i) & Few(operand_b_i) & enable_i & IsDiv & vector_mode_i == VEC_MODE32);
  `endif

  logic [1:0]  State;
  logic [5:0]  Cnt;
  logic        Start, Signed, SA, SB, Rem, Kept, Good;
  logic [31:0] A, B, AbsA, AbsB, AReg, BReg, Rev, Dividend, Divisor, Rest, QuotR, RemR;
  logic [63:0] Quot;
  logic [5:0]  Left;
  logic        Active;
  assign State = dut.alu_div_i.State_SP;
  assign Cnt   = dut.alu_div_i.Cnt_DP;
  assign AReg  = dut.alu_div_i.AReg_DP;
  assign BReg  = dut.alu_div_i.BReg_DP;
  assign Rev   = dut.alu_div_i.ResReg_DP_rev;
  assign IsDiv = operator_i inside {ALU_DIV, ALU_DIVU, ALU_REM, ALU_REMU};
  assign Start = State == 2'd0 & enable_i & IsDiv & rst_n;
  // operand a is the divisor and operand b the dividend
  always_ff @(posedge clk)
    if (Start)           {A, B, Signed, Rem, Kept} <= {operand_b_i, operand_a_i, operator_i[0], operator_i[1], vector_mode_i == VEC_MODE32};
    else if (State != 0) Kept <= Kept & Good;
  assign Good = enable_i & IsDiv & operator_i[1:0] == {Rem, Signed} & operand_a_i == B & operand_b_i == A & vector_mode_i == VEC_MODE32;
  assign SA   = Signed & A[31];
  assign SB   = Signed & B[31];
  assign AbsA = SA ? -A : A;
  assign AbsB = SB ? -B : B;

  logic [31:0] AbsAIn, AbsBIn;
  assign AbsAIn = operator_i[0] & operand_b_i[31] ? -operand_b_i : operand_b_i;
  assign AbsBIn = operator_i[0] & operand_a_i[31] ? -operand_a_i : operand_a_i;
  div_long long(.clk, .Start(Start & operand_a_i != 0), .Advance(State == 2'd1), .DividendIn(AbsAIn), .DivisorIn(AbsBIn), .LeftIn(dut.div_shift + 6'd1),
    .Dividend, .Divisor, .Rest, .Quot, .Left, .Active);
  div_result #(32) result(.Signed, .A, .B, .Quot(QuotR), .Rem(RemR));

  always_comb if (rst_n) begin
    step1_state:  assert (State == model.alu_div_i.State & Cnt == model.alu_div_i.Cnt & State != 2'd3);
    if (State != 2'd1) step1_count: assert (Cnt == 0);
    step2_thm_ready: assert (ready_o == ReadyM & comparison_result_o == CompM);
    if (~IsDiv) step2_thm_other: assert (result_o == ResultM);
    if (IsDiv)  step2_pass:      assert (ResultM == model.alu_div_i.AnyResult);          // so env_div of ../core is about the result of the ALU
    if (State != 0 & Kept) begin
      step3_flags: assert (dut.alu_div_i.RemSel_SP == Rem & dut.alu_div_i.CompInv_SP == SB & dut.alu_div_i.ResInv_SP == ((B != 0 | Rem) & Signed & (A[31] ^ SB)));
      if (B != 0) begin
        step3_long: assert (Active & Dividend == AbsA & Divisor == AbsB);
        step3_left: assert (Left == (State == 2'd1 ? Cnt + 6'd1 : 6'd0) & Cnt <= 6'd31);
        step3_rest: assert (64'(Rest) < (64'(AbsB) << Left));
        step3_low:  assert ((Quot & ((64'd1 << Left) - 64'd1)) == 0 & Quot[63:32] == 0);
        if (State == 2'd1) step3_b: assert ((64'(AbsB) << Cnt) < (64'd1 << 32) & BReg == (SB ? -(AbsB << Cnt) : AbsB << Cnt));
        step3_a:    assert (AReg == (SB ? -Rest : Rest));
        step3_q:    assert (Rev == 32'(Quot >> Left));
      end else begin
        step3_zero: assert (AReg == AbsA & Cnt <= 6'd32 & (State != 2'd1 | BReg == 0) & (Rev & ~(32'hffffffff << (State == 2'd1 ? 6'd32 - Cnt : 6'd32))) == ~(32'hffffffff << (State == 2'd1 ? 6'd32 - Cnt : 6'd32)));
      end
      if (State == 2'd2 & Good) begin
        if (B == 0) step4_byzero: assert (result_o == (Rem ? A : 32'hffffffff));
        else        step4_sign:   assert (result_o == (Rem ? (SA ? -Rest : Rest) : (SA ^ SB) ? -Quot[31:0] : Quot[31:0]) & Left == 0 & Active & Dividend == AbsA & Divisor == AbsB);
        step5_thm: assert (result_o == (Rem ? RemR : QuotR));
      end
    end
    cov_neg:  cover (State == 2'd2 & Kept & Good & Signed & ~Rem & A == -32'd23 & B == 32'd7);
    cov_over: cover (State == 2'd2 & Kept & Good & Signed & ~Rem & A == 32'h80000000 & B == '1);
    cov_zero: cover (State == 2'd2 & Kept & Good & Rem & B == 0 & A == 5);
  end
endmodule
