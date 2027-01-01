// The settings of cve2_ex_block for which ../units proves the multiplier and divider.  The core proof and the unit proof both read this file, and the
// elaboration stops if the block has other settings in one of them.
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
module ex_params import cve2_pkg::*; #(parameter rv32m_e RV32M = RV32MNone, parameter rv32b_e RV32B = RV32BFull) ();
  if (RV32M != RV32MFast || RV32B != RV32BNone) $error("ex_params.sv: cve2_ex_block has other settings than in the proof of its units");
endmodule
bind cve2_ex_block ex_params #(.RV32M(RV32M), .RV32B(RV32B)) params();
