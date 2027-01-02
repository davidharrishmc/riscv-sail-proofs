// Purpose: Prove which CSRs exist, with the official is_CSR_accessible in one piece
// Adapted from the rv32imc proof of CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Origin: cv32e40p-v1/proof/sail/chain_equiv.sv, adapted to cve2

// Combinational: all 4096 CSR addresses
import cve2_priv_pkg::*;

module chain_equiv (
  input csrs_t          S,
  input logic [11:0]    Adr,
  input t_CSRAccessType Kind,
  input logic [31:0]    AnyPC, AnyRaw, AnyRs1, AnyNext, AnyHart, AnyIP, AnyHpm, AnyAdr,
  input logic           AnyComp, AnyStore
);
  logic Exists, Trap, CoreOnly;

  `include "sail_state.svh"
  sail_toplevel sail_globals(.arg0(Adr), .arg1(Machine), .arg2(Kind), .sail_return(Exists), .*);
  // CSRRS with x0 only reads, so it traps exactly if the CSR does not exist
  cve2_priv priv(.S, .Instr({Adr, 20'h02073}), .PC(AnyPC), .Rs1Val(AnyRs1), .Illegal(1'b0), .Sys(1'b0), .Csr(1'b1), .ExecNextPC(AnyNext),
    .Raw(AnyRaw), .Compressed(AnyComp), .Store(AnyStore), .FetchErr(1'b0), .FetchErr2(1'b0), .AccErr(1'b0), .AccAdr(AnyAdr), .HpmVal(AnyHpm),
    .HartId(AnyHart), .IP(AnyIP), .TakeInt(1'b0), .Trap);

  // The only difference: the core has the trigger registers of the debug specification, and secureseed
  assign CoreOnly = Adr inside {12'h7A0, 12'h7A1, 12'h7A2, 12'h7A3, 12'h7A8, 12'h7AA, 12'h7C1};
  always_comb begin
    inv: assume ((in_mstatus.bits & ~64'h1888) == 0);     // step_equiv.sv proves that this holds in every state
    exists:    assert (Exists == (~Trap & ~CoreOnly));
    same:      assert (sail_same);                               // asking changes nothing
    cov_yes:   cover (Exists);
    cov_no:    cover (~Exists & Adr[11:8] == 4'hC);
    cov_core:  cover (CoreOnly & ~Trap);
  end
endmodule
