// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
module tb;
  logic [7:0] x, y;
  top dut(x, y);
  initial begin
    x = 8'h00; #1; $display("top(0x00) = 0x%h", y);
    x = 8'h05; #1; $display("top(0x05) = 0x%h", y);
    $finish;
  end
endmodule
