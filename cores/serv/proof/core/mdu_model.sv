// Model of mdu_top (https://github.com/zeeshanrafique23/mdu): its control, as written there, and any result.  ../units proves that the RTL has this
// control, and what its result is.
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

module mdu_model (
  input  logic        i_clk, i_rst,
  input  logic [31:0] i_mdu_rs1, i_mdu_rs2,
  input  logic [2:0]  i_mdu_op,
  input  logic        i_mdu_valid,
  output logic        o_mdu_ready,
  output logic [31:0] o_mdu_rd
);
  logic        mul_en, mul_done, div_ready, running;
  logic [31:0] quotient_msk;
  logic        is_mul;
  assign is_mul = ~i_mdu_op[2];
  always_ff @(posedge i_clk) begin
    mul_en   <= i_mdu_valid & is_mul;
    mul_done <= mul_en;
    if (i_rst) running <= 1'b0;                                 // div_ready keeps its value: an error, see ../../bugs
    else if (i_mdu_valid & ~is_mul & ~running & ~div_ready) {running, div_ready, quotient_msk} <= {1'b1, 1'b0, 32'h80000000};
    else if (quotient_msk == 0 & running) {running, div_ready} <= 2'b01;
    else begin
      div_ready    <= 1'b0;
      quotient_msk <= quotient_msk >> 1;
    end
  end
  assign o_mdu_ready = (mul_done & i_mdu_valid) | div_ready;
  fv_any #(32) any_result(.Y(o_mdu_rd));
endmodule
