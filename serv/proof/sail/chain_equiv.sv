// Purpose: Prove that every CSR that the statement covers exists in Sail, with the official is_CSR_accessible in one piece
// Adapted from cv32e40p-v1/proof/sail/chain_equiv.sv
// Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

// Combinational: all 4096 CSR addresses
import serv_priv_pkg::*;

module chain_equiv (
  input csrs_t          S,
  input logic [11:0]    Adr,
  input t_CSRAccessType Kind,
  input logic [31:0]    AnyPC, AnyRs1, AnyNext, AnyMem, AnyTval
);
  logic Exists, Covered;
  logic Silent;            // no claim about a CSR that the statement does not cover.  For ../common/determined.py
  assign Silent = ~Covered;

  `include "sail_state.svh"
  sail_toplevel sail_globals(.arg0(Adr), .arg1(Machine), .arg2(Kind), .sail_return(Exists), .*);
  // CSRRW x0, csr, x0: covered exactly if serv_priv has the CSR
  serv_priv priv(.S, .Instr({Adr, 20'h01073}), .PC(AnyPC), .Rs1Val(AnyRs1), .Illegal(1'b0), .Sys(1'b0), .Csr(1'b1), .Store(1'b0), .Misaligned(1'b0),
    .MemAdr(AnyMem), .ExecNextPC(AnyNext), .IntTval(AnyTval), .TakeInt(1'b0), .Covered);

  always_comb begin
    inv: assume ((in_mstatus.bits & ~64'h1888) == 0);     // step_equiv.sv proves that this holds in every state
    exists:    assert (Exists | ~Covered);
    same:      assert (sail_same);                        // asking changes nothing
    list:      assert (Covered == (Adr inside {12'h300, 12'h304, 12'h305, 12'h340, 12'h341, 12'h342, 12'h343}));
    cov_yes:   cover (Exists & Covered);
    cov_sail:  cover (Exists & ~Covered);                  // such as misa and mip
  end
endmodule
