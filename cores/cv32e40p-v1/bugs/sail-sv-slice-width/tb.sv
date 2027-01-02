// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
module tb;
  logic [63:0] y;
  top dut(.x_0(8'h84), .wide_0(1'b1), .sail_return_1(y));    // sail_toplevel would call $finish at time 0
  initial begin #1; $display("top(0x84, true) = %0d", y); $finish; end
endmodule
