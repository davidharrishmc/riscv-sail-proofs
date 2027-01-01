// Model of cve2_multdiv_fast: any result, after any number of cycles up to the limit in md_count.sv.
// Contract that units/ proves for the RTL.  From the first cycle with mult_en_i or div_en_i until valid_o, md_protocol.sv says what the
// core gives to the unit, and core.sby proves it.  Under this condition
//   1. valid_o comes in cycle 36 at the latest, counted from 0,
//   2. in the cycle of valid_o, multdiv_result_o is the result of the M instruction on op_a_i and op_b_i,
//   3. in the next cycle the unit is ready for a new operation, whatever it did before.
// All other outputs are arbitrary here, so nothing is claimed about them; the unit shares the adder and imd_val_q with the ALU.
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

module cve2_multdiv_fast #(parameter cve2_pkg::rv32m_e RV32M = cve2_pkg::RV32MFast) (
  input  logic             clk_i, rst_ni,
  input  logic             mult_en_i, div_en_i, mult_sel_i, div_sel_i,
  input  cve2_pkg::md_op_e operator_i,
  input  logic [1:0]       signed_mode_i,
  input  logic [31:0]      op_a_i, op_b_i,
  input  logic [33:0]      alu_adder_ext_i,
  input  logic [31:0]      alu_adder_i,
  input  logic             equal_to_zero_i,
  output logic [32:0]      alu_operand_a_o, alu_operand_b_o,
  input  logic [33:0]      imd_val_q_i[2],
  output logic [33:0]      imd_val_d_o[2],
  output logic [1:0]       imd_val_we_o,
  output logic [31:0]      multdiv_result_o,
  output logic             valid_o
);
  logic AnyValid, Last;
  fv_any #(1)  any_valid(.Y(AnyValid));  // free in every cycle, as the others
  fv_any #(32) any_result(.Y(multdiv_result_o));
  fv_any #(33) any_a(.Y(alu_operand_a_o));
  fv_any #(33) any_b(.Y(alu_operand_b_o));
  fv_any #(34) any_d0(.Y(imd_val_d_o[0]));
  fv_any #(34) any_d1(.Y(imd_val_d_o[1]));
  fv_any #(2)  any_we(.Y(imd_val_we_o));
  assign valid_o = AnyValid | Last;
  md_count count(.clk_i, .rst_ni, .En(mult_en_i | div_en_i), .Valid(valid_o), .Last);
endmodule
