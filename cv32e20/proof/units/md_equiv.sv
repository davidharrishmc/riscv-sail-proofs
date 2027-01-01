// cve2_ex_block with the RTL of cve2_multdiv_fast, the adder of the ALU and the intermediate registers meets the contract in the header
// of ../core/multdiv_model.sv, for all operands, if the core keeps the promises of ../core/md_protocol.sv.
// Every other input of the block is free in every cycle.  Statements with "thm" in the name are the contract; the others lead to it.
// Origin of the method: cv32e40p-v1/proof/units/{mul,div}_equiv.sv
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

`define MDU ex.gen_multdiv_fast.multdiv_i
module md_equiv import cve2_pkg::*; (
  input logic        clk_i, rst_ni, clock_en, test_en_i,
  input alu_op_e     alu_operator_i,
  input logic [31:0] alu_operand_a_i, alu_operand_b_i,
  input logic        alu_instr_first_cycle_i,
  input md_op_e      operator,
  input logic        mult_en, div_en, mult_sel, div_sel,
  input logic [1:0]  signed_mode,
  input logic [31:0] A, B,
  input logic [2:0]  F                                       // funct3 of the instruction
);
  logic        clk, Tick, Valid, Last, Busy, En, Live;
  logic [1:0]  ImdWe;
  logic [33:0] ImdD[2], ImdQ[2];
  assign Tick = clock_en | test_en_i;
  assign En   = mult_en | div_en;
  cve2_clock_gate gate(.clk_i, .en_i(clock_en), .scan_cg_en_i(test_en_i), .clk_o(clk));
  cve2_ex_block #(.RV32M(RV32MFast), .RV32B(RV32BNone)) ex(.clk_i(clk), .rst_ni, .alu_operator_i, .alu_operand_a_i, .alu_operand_b_i, .alu_instr_first_cycle_i,
    .multdiv_operator_i(operator), .mult_en_i(mult_en), .div_en_i(div_en), .mult_sel_i(mult_sel), .div_sel_i(div_sel), .multdiv_signed_mode_i(signed_mode),
    .multdiv_operand_a_i(A), .multdiv_operand_b_i(B), .imd_val_we_o(ImdWe), .imd_val_d_o(ImdD), .imd_val_q_i(ImdQ),
    .alu_adder_result_ex_o(), .result_ex_o(), .branch_target_o(), .branch_decision_o(), .ex_valid_o());
  assign Valid = `MDU.valid_o;
  imd_regs    imd(.clk_i, .rst_ni, .Tick, .we(ImdWe), .d(ImdD), .q(ImdQ));
  md_count    count(.clk_i(clk), .rst_ni, .En, .Valid, .Last);
  md_protocol prot(.clk_i, .rst_ni, .Live, .Tick, .mult_en, .div_en, .mult_sel, .div_sel, .valid(Valid), .operator, .signed_mode, .alu_operator(alu_operator_i), .F, .A, .B, .Busy);

  logic Started = 1'b0;
  always_ff @(posedge clk_i) Started <= 1'b1;
  always_comb if (~Started) start_in_reset: assume (~rst_ni);
  assign Live = rst_ni & Started;

  ///////////////////////////////////////////
  // Taps, and the operation that has started
  ///////////////////////////////////////////
  localparam logic [1:0] ALBL = 2'd0, ALBH = 2'd1, AHBL = 2'd2, AHBH = 2'd3;
  localparam logic [2:0] MD_IDLE = 3'd0, MD_ABS_A = 3'd1, MD_ABS_B = 3'd2, MD_COMP = 3'd3, MD_LAST = 3'd4, MD_CHANGE_SIGN = 3'd5, MD_FINISH = 3'd6;
  logic [1:0]  MS;
  logic [2:0]  DS, FQ;
  logic [4:0]  Bits;
  logic [5:0]  Cnt;
  logic [31:0] AQ, BQ, Numer, Denom, QuotR;
  logic [33:0] IQ;
  logic        Mul, Div, Rem;
  assign MS    = `MDU.gen_mult_fast.mult_state_q;
  assign DS    = `MDU.md_state_q;
  assign Bits  = `MDU.div_counter_q;
  assign Numer = `MDU.op_numerator_q;
  assign QuotR = `MDU.op_quotient_q;
  assign IQ    = ImdQ[0];
  assign Denom = ImdQ[1][31:0];
  assign Cnt   = count.Cnt;
  assign {FQ, AQ, BQ} = {prot.FQ, prot.AQ, prot.BQ};
  assign Mul   = Busy & ~FQ[2];
  assign Div   = Busy & FQ[2];
  assign Rem   = FQ[1];

  ///////////////////////////////////////////
  // The contract
  ///////////////////////////////////////////
  logic [31:0] Result;
  mdu_result #(32) result(.F, .A, .B, .Result);
  always_comb if (Live) begin
    step1_thm_bound: assert (~Last | Valid);
    if (~Busy) step1_thm_ready: assert (MS == ALBL & DS == MD_IDLE & ~Valid);
    if (En & Valid) step9_thm_result: assert (`MDU.multdiv_result_o == Result);
  end

  ///////////////////////////////////////////
  // Control: the state fits the operation and the number of its cycles
  ///////////////////////////////////////////
  always_comb if (Live) begin
    if (~Busy) step1_idle: assert (Cnt == 0);
    if (Mul)   step1_mul:  assert (DS == MD_IDLE & MS != ALBL & (FQ != 0 | MS != AHBH) & Cnt == {4'b0, MS});
    if (Div)   step1_div:  assert (MS == ALBL & DS != MD_IDLE & DS <= MD_FINISH);
    if (Div & BQ == 0) step1_byzero: assert (DS == MD_FINISH & Cnt == 6'd1);
    if (Div & BQ != 0)
      case (DS)
        MD_ABS_A:       step1_absa: assert (Cnt == 6'd1);
        MD_ABS_B:       step1_absb: assert (Cnt == 6'd2);
        MD_COMP:        step1_comp: assert (Bits != 0 & Cnt == 6'd34 - {1'b0, Bits});
        MD_LAST:        step1_last: assert (Bits == 0 & Cnt == 6'd34);
        MD_CHANGE_SIGN: step1_sign: assert (Cnt == 6'd35);
        default:        step1_fin:  assert (Cnt == 6'd36);
      endcase
  end

  ///////////////////////////////////////////
  // Multiplication: IQ adds up the products of the halves
  ///////////////////////////////////////////
  logic [1:0]         Signs;
  logic signed [33:0] LL, LH, HL, HH, Sum1, Sum2, High;
  logic [63:0]        Product;
  assign Signs = {FQ == 3'd1, FQ == 3'd1 | FQ == 3'd2};
  mul_split split(.A(AQ), .B(BQ), .Signs, .LL, .LH, .HL, .HH, .Product);
  assign Sum1 = $signed({18'b0, LL[31:16]}) + LH;
  assign Sum2 = Sum1 + HL;
  assign High = (Sum2 >>> 16) + HH;
  // The one multiplier of the RTL forms these products, one in each state.  prod1_ needs real products, because Yosys knows that two bits of LL are 0
  // and leaves them out, which the uninterpreted function in the later steps does not see.
  logic signed [33:0] Kernel, LLN, LHN, HLN, HHN;
  assign Kernel = $signed({`MDU.sign_a, `MDU.gen_mult_fast.mult_op_a}) * $signed({`MDU.sign_b, `MDU.gen_mult_fast.mult_op_b});
  mul_split now(.A, .B, .Signs({F == 3'd1, F == 3'd1 | F == 3'd2}), .LL(LLN), .LH(LHN), .HL(HLN), .HH(HHN), .Product());
  always_comb if (Live & En & ~F[2]) begin
    if (MS == ALBL) prod1_ll: assert (Kernel == LLN);
    if (MS == ALBH) prod2_lh: assert (Kernel == LHN);
    if (MS == AHBL) prod3_hl: assert (Kernel == HLN);
    if (MS == AHBH) prod4_hh: assert (Kernel == HHN);
  end
  always_comb if (Live & Mul) begin
    if (MS == ALBH)           mul1_ll: assert (IQ == LL);
    if (MS == AHBL & FQ != 0) mul2_lh: assert (IQ == Sum1);
    if (MS == AHBL & FQ == 0) mul2_lo: assert (IQ == {2'b0, Sum1[15:0], LL[15:0]});
    if (MS == AHBH)           mul3_hl: assert (IQ == Sum2);
    if (En & Valid) begin
      if (FQ == 0) mul4_low:  assert (`MDU.multdiv_result_o == {Sum2[15:0], LL[15:0]});
      else         mul4_high: assert (`MDU.multdiv_result_o == High[31:0]);
      if (FQ == 0) mul5_low:  assert (`MDU.multdiv_result_o == Product[31:0]);
      else         mul5_high: assert (`MDU.multdiv_result_o == Product[63:32]);
    end
  end

  ///////////////////////////////////////////
  // Division: IQ is the part of the remainder that long division has reached, with the next bit of the dividend
  ///////////////////////////////////////////
  logic        SA, SB, Active, Steps;
  logic [31:0] AbsA, AbsB, Dividend, Divisor, Rest, Below;
  logic [63:0] Quot;
  logic [5:0]  Left;
  assign SA    = ~FQ[0] & AQ[31];
  assign SB    = ~FQ[0] & BQ[31];
  assign AbsA  = SA ? -AQ : AQ;
  assign AbsB  = SB ? -BQ : BQ;
  assign Steps = DS inside {MD_COMP, MD_LAST};
  assign Below = ~(32'hffffffff << Bits);                    // the bits of the dividend that are not used yet
  div_long long(.clk(clk_i), .Start(Live & Tick & Div & DS == MD_ABS_B), .Advance(Tick & Steps), .DividendIn(Numer), .DivisorIn(ImdD[1][31:0]), .LeftIn(6'd32),
    .Dividend, .Divisor, .Rest, .Quot, .Left, .Active);
  always_comb if (Live & Div) begin
    if (~Rem) div1_zero: assert (`MDU.div_by_zero_q == (BQ == 0));
    if (BQ == 0) div1_byzero: assert (IQ[31:0] == (Rem ? AQ : 32'hffffffff));
    else begin
      if (DS == MD_ABS_B) div1_abs: assert (Numer == AbsA & QuotR == 0 & Bits == 5'd31);
      if (Steps)          div1_ops: assert (Numer == AbsA & Denom == AbsB);
      if (DS >= MD_COMP)  div2_long: assert (Active & Dividend == AbsA & Divisor == AbsB);
      if (Steps) begin
        div2_left: assert (Left == {1'b0, Bits} + 6'd1);
        div2_low:  assert ((Quot & ((64'd1 << Left) - 64'd1)) == 0 & Quot[63:32] == 0 & QuotR == Quot[31:0]);
        div2_rest: assert (64'(Rest) < (64'(AbsB) << Left) & ((Rest ^ AbsA) & Below) == 0);
        div2_part: assert (IQ[31:0] == Rest >> Bits);
      end
      if (DS >= MD_CHANGE_SIGN) div2_done: assert (Left == 0 & Quot[63:32] == 0);
      if (DS == MD_CHANGE_SIGN) div2_mag:  assert (IQ[31:0] == (Rem ? Rest : Quot[31:0]));
      if (DS == MD_FINISH)      div2_sign: assert (IQ[31:0] == (Rem ? (SA ? -Rest : Rest) : (SA ^ SB) ? -Quot[31:0] : Quot[31:0]));
    end
  end

  ///////////////////////////////////////////
  // Covers
  ///////////////////////////////////////////
  logic Done, Direct;                                        // the last tick ended an operation; this operation started right after another
  always_ff @(posedge clk_i)
    if (~rst_ni) {Done, Direct} <= 2'b0;
    else if (Tick) begin
      Done <= En & Valid;
      if (~Busy) Direct <= Done;
    end
  logic End;
  assign End = Live & Tick & En & Valid;
  always_comb begin
    cov_mul:     cover (End & F == 3'd0 & A == 32'd6 & B == 32'hfffffff9);
    cov_mulh:    cover (End & F == 3'd1 & A == 32'h80000000 & B == 32'h80000000);
    cov_mulhsu:  cover (End & F == 3'd2 & A == '1 & B == '1);
    cov_mulhu:   cover (End & F == 3'd3 & A == '1 & B == '1);
    cov_div:     cover (End & F == 3'd4 & A == -32'd23 & B == 32'd7);
    cov_divu:    cover (End & F == 3'd5 & A == '1 & B == 32'd1);
    cov_rem:     cover (End & F == 3'd6 & A == -32'd23 & B == 32'd7);
    cov_remu:    cover (End & F == 3'd7 & A == 32'd23 & B == '1);
    cov_div0:    cover (End & F == 3'd4 & B == 0);
    cov_rem0:    cover (End & F == 3'd6 & B == 0);
    cov_divover: cover (End & F == 3'd4 & A == 32'h80000000 & B == '1);
    cov_remover: cover (End & F == 3'd6 & A == 32'h80000000 & B == '1);
    cov_divdiv:  cover (End & Direct & F == 3'd4 & B != 0);
    cov_mulmul:  cover (End & Direct & F == 3'd1);
    cov_paused:  cover (Live & Busy & ~Tick);
    cov_rereset: cover (~rst_ni & Busy);
    cov_limit:   cover (End & Last);
  end

  // Only for searches from reset (mutants.sh): a narrow environment, which leaves runs out.  No proof is built with it.
  // Each operand has a sign bit, 4 free bits at one end and equal ones between, so that a solver can finish.  Bit F of GUIDE allows funct3 F.
  `ifdef GUIDE
  localparam logic [7:0] G = `GUIDE;
  logic FewA, FewB;
  assign FewA = A[30:4] == '0 | A[30:4] == '1 | A[26:0] == '0 | A[26:0] == '1;
  assign FewB = B[30:4] == '0 | B[30:4] == '1 | B[26:0] == '0 | B[26:0] == '1;
  always_comb if (Started) guide_few: assume (rst_ni & Tick & FewA & FewB & (~En | G[F]));
  `endif
endmodule
