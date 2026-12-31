// Under the rule that ../core proves (../core/mdu_rule.sv), cv32e40p_mult gives the result that ../sail and mdu_sail.sv compare with Sail.
// mul_equiv has the claims of the unit alone, which check.sh proves first.
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

module mul_joint import cv32e40p_pkg::*; (
  input logic        clk, rst_n, enable_i, short_subword_i, is_clpx_i, clpx_img_i, ex_ready_i,
  input mul_opcode_e operator_i,
  input logic [1:0]  short_signed_i, dot_signed_i, clpx_shift_i,
  input logic [31:0] op_a_i, op_b_i, op_c_i, dot_op_a_i, dot_op_b_i, dot_op_c_i,
  input logic [4:0]  imm_i,
  input logic        Valid,
  input logic [2:0]  F3,
  input logic [31:0] A, B
);
  logic        Rule, Done;
  logic [31:0] Result;
  mul_equiv equiv(.*);
  mul_rule rule(.*, .State(equiv.model.State), .multicycle_o(equiv.multicycle_o), .result_o(equiv.result_o));
  mdu_result #(32) result(.F(F3), .A, .B, .Result);
  always_comb if (rst_n & Valid & ~F3[2]) joint_rule: assume (Rule);

  logic ValidQ;
  logic [2:0] FQ;
  assign ValidQ = rule.same.ValidQ;
  assign FQ     = rule.same.F3Q;
  always_comb if (rst_n) begin
    if (equiv.State != 0 & ValidQ & ~FQ[2]) joint1_kept: assert (equiv.Kept & FQ != 0 & equiv.A == rule.same.AQ & equiv.B == rule.same.BQ & equiv.Signs == {FQ == 3'd1, FQ != 3'd3} & equiv.Acc == rule.Acc);
    if (Done & ~F3[2]) joint2_thm: assert (equiv.result_o == Result);
    cov_joint: cover (Done & F3 == 3'd2 & A == '1 & B == '1);
  end
endmodule
