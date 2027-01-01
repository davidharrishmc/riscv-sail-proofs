// The contract between the core and its multiplier and divider, in one text for both sides:
// cv_refine.sv proves Rule and takes the result when Done, and ../units assumes Rule and proves the result of the RTL when Done.
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

// Valid: the instruction in EX is the operation F3 (funct3) on A and B.  State is that of the unit, 0 when it is idle.
module mdu_same (
  input  logic        clk, rst_n, Valid, Busy,
  input  logic [2:0]  F3,
  input  logic [31:0] A, B,
  output logic        Same       // a busy unit works on the same operation as in the cycle before
);
  logic        ValidQ;
  logic [2:0]  F3Q;
  logic [31:0] AQ, BQ;
  always_ff @(posedge clk) {ValidQ, F3Q, AQ, BQ} <= {Valid & rst_n, F3, A, B};
  assign Same = ~Busy | (ValidQ & {F3, A, B} == {F3Q, AQ, BQ});
endmodule

module mul_rule import cv32e40p_pkg::*; (
  input  logic        clk, rst_n, Valid,
  input  logic [2:0]  F3, State,
  input  logic [31:0] A, B,
  // the ports of cv32e40p_mult
  input  logic        enable_i, multicycle_o,
  input  mul_opcode_e operator_i,
  input  logic [1:0]  short_signed_i,
  input  logic [31:0] op_a_i, op_b_i, op_c_i, result_o,
  output logic        Rule, Done
);
  logic [31:0] Acc;              // operand c starts at 0 and takes the result of each step
  logic        Same;
  mdu_same same(.clk, .rst_n, .Valid, .Busy(State != 3'd0), .F3, .A, .B, .Same);
  always_ff @(posedge clk) Acc <= multicycle_o ? result_o : State == 3'd0 ? 32'd0 : Acc;
  assign Rule = ~Valid | (Same & enable_i & operator_i == (F3 == 3'd0 ? MUL_MAC32 : MUL_H) & op_a_i == A & op_b_i == B & op_c_i == (State == 3'd0 ? 32'd0 : Acc) &
                          (F3 == 3'd0 | short_signed_i == {F3 == 3'd1, F3 != 3'd3}));
  assign Done = Valid & (F3 == 3'd0 | State == 3'd4);
endmodule

module div_rule import cv32e40p_pkg::*; (
  input  logic        clk, rst_n, Valid,
  input  logic [2:0]  F3,
  input  logic [1:0]  State,
  input  logic [31:0] A, B,
  // the ports of cv32e40p_alu
  input  logic        enable_i,
  input  alu_opcode_e operator_i,
  input  logic [1:0]  vector_mode_i,
  input  logic [31:0] operand_a_i, operand_b_i,
  output logic        Rule, Done
);
  logic Same;
  mdu_same same(.clk, .rst_n, .Valid, .Busy(State != 2'd0), .F3, .A, .B, .Same);
  assign Rule = ~Valid | (Same & enable_i & vector_mode_i == VEC_MODE32 & operator_i == alu_opcode_e'({5'b01100, F3[1], ~F3[0]}) & operand_a_i == B & operand_b_i == A);
  assign Done = Valid & State == 2'd2;
endmodule
