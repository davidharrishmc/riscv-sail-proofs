// Clock gate cell of the integrator, as a box: ungate.py turns the flops behind it into flops with an enable.
// units/gate_equiv.sv proves that this is what a latch-based gate does.
// Parts from the formal proofs of CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
(* blackbox *)
module cv32e40p_clock_gate (
  input  logic clk_i, en_i, scan_cg_en_i,
  output logic clk_o
);
endmodule
