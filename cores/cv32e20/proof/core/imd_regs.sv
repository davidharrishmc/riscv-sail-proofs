// The two intermediate registers of cve2_id_stage, written as the multiplier and divider or the ALU ask.
// core.sby proves that these are always equal to the registers of the RTL (thm_imd), so units/ can use them in place of the ID stage.
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

module imd_regs (
  input  logic        clk_i, rst_ni, Tick,
  input  logic [1:0]  we,
  input  logic [33:0] d[2],
  output logic [33:0] q[2]
);
  for (genvar i = 0; i < 2; i++) begin : regs
    always_ff @(posedge clk_i, negedge rst_ni)
      if (~rst_ni)           q[i] <= '0;
      else if (Tick & we[i]) q[i] <= d[i];
  end
endmodule
