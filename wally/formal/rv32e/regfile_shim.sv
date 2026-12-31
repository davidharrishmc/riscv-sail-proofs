///////////////////////////////////////////
// regfile_shim.sv
//
// Purpose: Takes the place of src/ieu/regfile.sv in the core proof
//
// A component of the CORE-V-WALLY configurable RISC-V project.
// https://github.com/openhwgroup/cvw
//
// Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
//
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
////////////////////////////////////////////////////////////////////////////////////////////////

module regfile #(parameter XLEN, E_SUPPORTED, LATCH_BASED) (
  input  logic            clk, reset,
  input  logic            we3,
  input  logic [4:0]      a1, a2, a3,
  input  logic [XLEN-1:0] wd3,
  output logic [XLEN-1:0] rd1, rd2);

  regfile_model #(XLEN, E_SUPPORTED) model(.*);

  // thm_regs does not see a core that asks for more rows than are proved, because nothing writes them
  always_comb thm_rfsize: assert (XLEN == regfile_size::XLEN & E_SUPPORTED == regfile_size::E_SUPPORTED);
endmodule
