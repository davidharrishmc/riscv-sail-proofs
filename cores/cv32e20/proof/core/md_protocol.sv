// What cve2_core promises to its multiplier and divider.  The same file is used twice: core.sby proves the thm_* statements for the signals
// of the core, and units/ assumes them for the proof of the RTL of the unit.  common/solver_files.py checks that the two agree.
// Only cycles with Tick count, in which the clock behind the clock gate ticks.
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

module md_protocol import cve2_pkg::*; (
  input logic        clk_i, rst_ni, Live, Tick,
  input logic        mult_en, div_en, mult_sel, div_sel, valid,
  input md_op_e      operator,
  input logic [1:0]  signed_mode,
  input alu_op_e     alu_operator,
  input logic [2:0]  F,                                      // funct3 of the instruction
  input logic [31:0] A, B,
  output logic       Busy                                    // an operation has started and is not finished
);
  logic        En;
  logic [2:0]  FQ;
  logic [31:0] AQ, BQ;
  assign En = mult_en | div_en;
  always_ff @(posedge clk_i)
    if (~rst_ni)   Busy <= 1'b0;
    else if (Tick) Busy <= En & ~valid;
  always_ff @(posedge clk_i) if (Tick) {FQ, AQ, BQ} <= {F, A, B};
  always_comb if (Live) begin
    if (Tick & Busy) thm_mdhold: assert (En);                // an operation is not given up
    if (Busy & En)   thm_mdsame: assert ({F, A, B} == {FQ, AQ, BQ});
    if (En)          thm_mdsel:  assert ({mult_en, div_en, mult_sel, div_sel} == {~F[2], F[2], ~F[2], F[2]});
    if (En)          thm_mdop:   assert (operator == (F[2] ? (F[1] ? MD_OP_REM : MD_OP_DIV) : F == 3'd0 ? MD_OP_MULL : MD_OP_MULH) &
                                         signed_mode == (F[2] ? {2{~F[0]}} : {F == 3'd1, F == 3'd1 | F == 3'd2}));
  end
  // the operand muxes of the adder in the ALU are unique cases, in which the ALU operator may not match while the unit has the adder; also in reset
  always_comb if (mult_sel | div_sel) thm_mdalu: assert (alu_operator == ALU_ADD);
endmodule
