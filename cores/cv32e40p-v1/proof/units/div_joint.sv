// Under the rule that ../core proves (../core/mdu_rule.sv), cv32e40p_alu gives the quotient or remainder that ../sail and mdu_sail.sv compare with Sail.
// div_equiv has the claims of the unit alone, which check.sh proves first.
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

module div_joint import cv32e40p_pkg::*; (
  input logic        clk, rst_n, enable_i, is_clpx_i, is_subrot_i, ex_ready_i,
  input alu_opcode_e operator_i,
  input logic [31:0] operand_a_i, operand_b_i, operand_c_i,
  input logic [1:0]  vector_mode_i, imm_vec_ext_i, clpx_shift_i,
  input logic [4:0]  bmask_a_i, bmask_b_i,
  input logic        Valid,
  input logic [2:0]  F3,
  input logic [31:0] A, B
);
  logic        Rule, Done;
  logic [31:0] Result;
  div_equiv equiv(.*);
  div_rule rule(.*, .State(equiv.model.alu_div_i.State));
  mdu_result #(32) result(.F(F3), .A, .B, .Result);
  always_comb if (rst_n & Valid & F3[2]) joint_rule: assume (Rule);

  logic ValidQ;
  logic [2:0] FQ;
  assign ValidQ = rule.same.ValidQ;
  assign FQ     = rule.same.F3Q;
  always_comb if (rst_n) begin
    if (equiv.State != 0 & ValidQ & FQ[2]) joint1_kept: assert (equiv.Kept & equiv.A == rule.same.AQ & equiv.B == rule.same.BQ & equiv.Signed == ~FQ[0] & equiv.Rem == FQ[1]);
    if (Done & F3[2]) joint2_thm: assert (equiv.result_o == Result);
    cov_joint: cover (Done & F3 == 3'd6 & A == -32'd23 & B == 32'd7);
  end
endmodule
