// free.v: Yosys techmap that makes every product any value, for the solver name free_certificate in prove.py
// Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

(* techmap_celltype = "$mul" *)
module free_mul (A, B, Y);
  parameter A_WIDTH = 1, B_WIDTH = 1, Y_WIDTH = 1, A_SIGNED = 0, B_SIGNED = 0;
  input [A_WIDTH-1:0] A;
  input [B_WIDTH-1:0] B;
  output [Y_WIDTH-1:0] Y;
  \$anyseq #(.WIDTH(Y_WIDTH)) any (.Y(Y));
endmodule
