// The cycle limit of a multiplication or division.  multdiv_model.sv ends an operation when Last is set, and units/ proves that the RTL
// has ended it by then.  The clock is the gated one.
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

module md_count (
  input  logic clk_i, rst_ni, En, Valid,
  output logic Last
);
  localparam logic [5:0] MAX = 6'd36;    // a division takes 37 cycles
  logic [5:0] Cnt;                       // cycles that the operation has taken
  assign Last = Cnt == MAX;
  always_ff @(posedge clk_i, negedge rst_ni)
    if (~rst_ni)          Cnt <= '0;
    else if (En & ~Valid) Cnt <= Cnt + 6'd1;
    else                  Cnt <= '0;
endmodule
