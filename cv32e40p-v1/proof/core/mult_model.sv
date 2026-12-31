// Model of cv32e40p_mult: the same handshake, any result.  units/ proves the handshake and the result of the RTL.
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

module cv32e40p_mult import cv32e40p_pkg::*; (
  input  logic        clk, rst_n, enable_i,
  input  mul_opcode_e operator_i,
  input  logic        short_subword_i,
  input  logic [1:0]  short_signed_i,
  input  logic [31:0] op_a_i, op_b_i, op_c_i,
  input  logic [4:0]  imm_i,
  input  logic [1:0]  dot_signed_i,
  input  logic [31:0] dot_op_a_i, dot_op_b_i, dot_op_c_i,
  input  logic        is_clpx_i,
  input  logic [1:0]  clpx_shift_i,
  input  logic        clpx_img_i,
  output logic [31:0] result_o,
  output logic        multicycle_o, ready_o,
  input  logic        ex_ready_i
);
  logic [2:0]  State;                    // 0 idle, 1-3 steps, 4 finish
  logic [31:0] AnyResult;                // free every cycle; the refinement binds it when it is used
  fv_any #(32) pick(.Y(AnyResult));
  assign result_o     = AnyResult;
  assign multicycle_o = State inside {3'd1, 3'd2, 3'd3};
  assign ready_o      = State == 3'd4 | (State == 3'd0 & ~(enable_i & operator_i == MUL_H));
  always_ff @(posedge clk, negedge rst_n)
    if (~rst_n)               State <= 3'd0;
    else if (State == 3'd0)   State <= (enable_i & operator_i == MUL_H) ? 3'd1 : 3'd0;
    else if (State == 3'd4)   State <= ex_ready_i ? 3'd0 : 3'd4;
    else                      State <= State + 3'd1;
endmodule
