// Purpose: Prove that cve2_spec and cve2_priv call exactly the words illegal that no clause of the official Sail decoder matches
// Adapted from the rv32imc proof of CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Origin: cv32e40p-v1/proof/sail/decode_equiv.sv, adapted to cve2

// Combinational: every instruction word and every PC.  decode.py makes the Sail side and clauses.svh.

import cve2_priv_pkg::*;

module decode_equiv (
  input logic [31:0] Raw, PC, Rs1Val, Rs2Val, AnyW0, AnyW1, AnyRes, AnyHart, AnyIP, AnyHpm, AnyAdr,
  input csrs_t       S
);
  `include "sail_state.svh"
  sail_toplevel sail_globals(.arg0(Raw), .*);
  `include "clauses.svh"

  // Sail: which clauses match, and the one the decoder takes, which is the first
  logic [NCLAUSE-1:0] Match, Mine, First;
  assign Match = AllMatch[NCLAUSE-1:0];
  assign Mine  = Match & (Raw[1:0] == 2'b11 ? WORD : ~WORD);
  assign First = Mine & -Mine;

  logic [31:0] Instr, NextPC, RdVal, MemAdr;
  logic        Compressed, Illegal, Sys, Csr, Fence, FenceI, Jump, Branch, Taken, RdWrite, Load, Store, MulDiv, Cross;
  logic [4:0]  Rd;
  logic [2:0]  MulDivOp;
  logic [7:0]  Strb;
  logic [63:0] StoreData;
  cve2_spec spec(.Word0(AnyW0), .Word1(AnyW1), .MulDivRes(AnyRes), .*);

  // cve2_priv decides which SYSTEM words exist.  That depends on no state.
  csrs_t       N;
  logic        Trap, InstrTrap, EarlyTrap, Mret, IntEnabled, Wfi, CsrWrite, IllegalInstr;
  logic [5:0]  IntCode;
  logic [31:0] PrivPC, CsrVal, CsrNew;
  cve2_priv priv(.S, .ExecNextPC(NextPC), .HpmVal(AnyHpm), .HartId(AnyHart), .IP(AnyIP), .TakeInt(1'b0), .FetchErr(1'b0), .FetchErr2(1'b0),
    .AccErr(1'b0), .AccAdr(AnyAdr), .NextPC(PrivPC), .*);
  assign IllegalInstr = Trap & N.CauseCode == 5'd2;

  // misa is read only here.  This is its reset value, and step_equiv.sv proves that no instruction changes it.
  always_comb misa: assume (in_misa.bits == 32'h40001104);
  // The guards of the vector clauses read vtype and assert that it has a legal element width.  Sail's reset clears that
  // field, and only vector instructions, which never match, can write it.
  always_comb vtype: assume (~in_vtype.bits[5]);

  always_comb begin
    no_change: assert (sail_same & ~sail_have_exception);         // decoding changes nothing
    kept:      assert ((Mine & ~KEPT) == '0);                     // the clauses that extract.py leaves out never match
    begin
      legal:   assert (Illegal == (Mine == '0) | Sys);            // over all words, except the SYSTEM words
      sysword: assert (~Sys | IllegalInstr == ((Mine & ~OP_SRET) == '0));  // SRET decodes, and then Sail's execute traps
      sret:    assert ((First & OP_SRET) == '0 | (Sys & Raw == 32'h10200073));
      muldiv:  assert (MulDiv == |(First & (OP_MUL | OP_DIV | OP_REM)));
      mul:     assert (|(First & OP_MUL) == (MulDiv & ~MulDivOp[2]));
      div:     assert (|(First & OP_DIV) == (MulDiv & MulDivOp[2:1] == 2'b10));
      rem:     assert (|(First & OP_REM) == (MulDiv & MulDivOp[2:1] == 2'b11));
      mem_next: assert (~(Load | Store) | NextPC == PC + (Compressed ? 32'd2 : 32'd4));   // access_equiv.sv has the 32-bit ones
      csr:     assert (Csr == |(First & (OP_CSRReg | OP_CSRImm)));
      if (~Compressed) begin
        memory:  assert (Load == |(First & OP_LOAD) & Store == |(First & OP_STORE));
        fence:   assert (Fence == |(First & (OP_FENCE | OP_FENCE_TSO | OP_FENCEI)) & FenceI == |(First & OP_FENCEI));
      end
    end
    cov_word:  cover (~Compressed & |(Mine & OP_MUL));
    cov_comp:  cover (Compressed & |Mine);
    cov_ill:   cover (~Compressed & Illegal);
    cov_illc:  cover (Compressed & Illegal);
    cov_sys:   cover (Sys & IllegalInstr);
    cov_mret:  cover (|(First & OP_MRET));
  end
endmodule
