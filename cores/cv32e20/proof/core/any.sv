// A value that the proof treats as arbitrary in every cycle; core.sby turns the undriven net into $anyseq.
// Origin: cv32e40p-v1/proof/core/any.sv, unchanged but for this line and core.sby in place of build.sh.
// Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

module fv_any #(parameter WIDTH = 1) (output logic [WIDTH-1:0] Y);
  logic [WIDTH-1:0] Undriven;
  assign Y = Undriven;
endmodule
