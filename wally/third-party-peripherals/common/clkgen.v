// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// A clock that is 0 in the first step of the solver and changes in every step.  Yosys reads this file itself, because yosys-slang has no
// global clock
module clkgen(output reg clk);
  (* gclk *) wire gclk;
  initial clk = 0;
  always @(posedge gclk) clk <= ~clk;
endmodule
