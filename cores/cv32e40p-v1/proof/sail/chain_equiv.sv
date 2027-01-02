// Purpose: Prove which CSRs exist, with the official is_CSR_accessible in one piece
// Adapted from the rv32imc proof of CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

// Combinational: all 4096 CSR addresses
import cv_priv_pkg::*;

module chain_equiv (
  input csrs_t          S,
  input logic [11:0]    Adr,
  input t_CSRAccessType Kind,
  input logic [31:0]    AnyPC, AnyRs1, AnyNext, AnyHart, AnyIP, AnyIPRead,
  input logic [63:0]    AnyCycle, AnyCount3
);
  logic Exists, Trap, SailOnly, CoreOnly;

  `include "sail_state.svh"
  sail_toplevel sail_globals(.arg0(Adr), .arg1(Machine), .arg2(Kind), .sail_return(Exists), .*);
  // CSRRS with x0 only reads, so it traps exactly if the CSR does not exist
  cv_priv priv(.S, .Instr({Adr, 20'h02073}), .PC(AnyPC), .Rs1Val(AnyRs1), .Illegal(1'b0), .Sys(1'b0), .Csr(1'b1), .ExecNextPC(AnyNext),
    .Cycle(AnyCycle), .Count3(AnyCount3), .HartId(AnyHart), .IPInt(AnyIP), .IPRead(AnyIPRead), .TakeInt(1'b0), .Trap);

  // The only differences: Sail has time and timeh; the core has the trigger registers of the debug specification
  assign SailOnly = Adr == 12'hC01 | Adr == 12'hC81;
  assign CoreOnly = Adr inside {12'h7A0, 12'h7A1, 12'h7A2, 12'h7A3, 12'h7A4, 12'h7A8, 12'h7AA};
  always_comb begin
    inv: assume ((in_mstatus.bits & ~64'h1888) == 0);     // step_equiv.sv proves that this holds in every state
    exists:    assert (Exists == ((~Trap | SailOnly) & ~CoreOnly));
    same:      assert (sail_same);                               // asking changes nothing
    cov_yes:   cover (Exists & ~SailOnly);
    cov_no:    cover (~Exists & Adr[11:8] == 4'hC);
    cov_core:  cover (CoreOnly & ~Trap);
    cov_sail:  cover (SailOnly & Trap);
  end
endmodule
