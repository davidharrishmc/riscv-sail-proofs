// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Both edges of the clock, exactly, without copies of past values.  clkgen.v changes clk in every step of the solver, so a flop changes in the step after the one in
// which clk has the level before its edge
module \$dff (CLK, D, Q);
  parameter WIDTH = 1;
  parameter CLK_POLARITY = 1;
  input CLK;
  input [WIDTH-1:0] D;
  output [WIDTH-1:0] Q;
  \$ff #(.WIDTH(WIDTH)) _TECHMAP_REPLACE_ (.D(CLK != CLK_POLARITY ? D : Q), .Q(Q));
endmodule
// A latch follows D while it is open, and keeps the value of the step before while it is closed
module \$dlatch (EN, D, Q);
  parameter WIDTH = 1;
  parameter EN_POLARITY = 1;
  input EN;
  input [WIDTH-1:0] D;
  output [WIDTH-1:0] Q;
  wire [WIDTH-1:0] Last;
  \$ff #(.WIDTH(WIDTH)) last (.D(Q), .Q(Last));
  assign Q = EN == EN_POLARITY ? D : Last;
endmodule
