// A value that the proof treats as arbitrary in every cycle; build.sh turns the undriven net into $anyseq.
// Parts from the formal proofs of CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

module fv_any #(parameter WIDTH = 1) (output logic [WIDTH-1:0] Y);
  logic [WIDTH-1:0] Undriven;
  assign Y = Undriven;
endmodule
