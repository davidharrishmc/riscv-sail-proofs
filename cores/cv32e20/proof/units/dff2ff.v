// Yosys techmap: a flop without a clock, written in every step.  gate.sh applies it to the registers of global_flop.
// Origin: cv32e40p-v1/proof/units/dff2ff.v, unchanged except this line.
// Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
(* techmap_celltype = "$dff" *)
module dff2ff (CLK, D, Q);
  parameter WIDTH = 1;
  parameter CLK_POLARITY = 1'b1;
  input CLK;
  input [WIDTH-1:0] D;
  output [WIDTH-1:0] Q;
  \$ff #(.WIDTH(WIDTH)) _TECHMAP_REPLACE_ (.D(D), .Q(Q));
endmodule
