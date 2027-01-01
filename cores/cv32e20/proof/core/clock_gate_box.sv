// Clock gate cell of the integrator, as a box: ungate.py turns the flops behind it into flops with an enable.
// Stage 2 has to prove that this is what the latch-based cve2_clock_gate does.
// Origin: cv32e40p-v1/proof/core/clock_gate_box.sv; only the name differs.
// Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
(* blackbox *)
module cve2_clock_gate (
  input  logic clk_i, en_i, scan_cg_en_i,
  output logic clk_o
);
endmodule
