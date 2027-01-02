// Purpose: Prove that serv_spec calls exactly the words illegal that no clause of the official Sail decoder matches, except for FENCE.I
// Adapted from the rv32imc proof of CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

// Combinational: every instruction word and every PC.  decode.py makes the Sail side and clauses.svh.

module decode_equiv (
  input logic [31:0] Raw, PC, Rs1Val, Rs2Val, AnyW0, AnyRes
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
  logic        Compressed, Illegal, Sys, Csr, Fence, FenceI, Jump, Branch, Taken, RdWrite, Load, Store, MulDiv, Misaligned;
  logic [4:0]  Rd;
  logic [2:0]  MulDivOp;
  logic [3:0]  Strb;
  logic [31:0] StoreData;
  serv_spec spec(.Word(AnyW0), .MulDivRes(AnyRes), .*);

  // FENCE.I with a field that is not 0: reserved for future use, Sail ignores the field, and SERV takes an address from it.  The claim ends there.
  logic OddFenceI;
  assign OddFenceI = Raw[14:12] == 3'b001 & Raw[6:0] == 7'b0001111 & Raw != 32'h0000100F;

  // misa is read only here.  This is its reset value, and step_equiv.sv proves that no instruction changes it.
  always_comb misa: assume (in_misa.bits == 32'h40001104);
  // The guards of the vector clauses read vtype and assert that it has a legal element width.  Sail's reset clears that
  // field, and only vector instructions, which never match, can write it.
  always_comb vtype: assume (~in_vtype.bits[5]);

  always_comb begin
    no_change: assert (sail_same & ~sail_have_exception);         // decoding changes nothing
    kept:      assert ((Mine & ~KEPT) == '0);                     // the clauses that extract.py leaves out never match
    begin
      legal:   assert (Illegal == (Mine == '0 | OddFenceI) | Sys); // over all words, except the SYSTEM words; step_equiv.sv has those that the statement covers
      muldiv:  assert (MulDiv == |(First & (OP_MUL | OP_DIV | OP_REM)));
      mul:     assert (|(First & OP_MUL) == (MulDiv & ~MulDivOp[2]));
      div:     assert (|(First & OP_DIV) == (MulDiv & MulDivOp[2:1] == 2'b10));
      rem:     assert (|(First & OP_REM) == (MulDiv & MulDivOp[2:1] == 2'b11));
      mem_next: assert (~(Load | Store) | NextPC == PC + (Compressed ? 32'd2 : 32'd4));   // access_equiv.sv has the 32-bit ones
      csr:     assert (Csr == |(First & (OP_CSRReg | OP_CSRImm)));
      if (~Compressed) begin
        memory:  assert (Load == |(First & OP_LOAD) & Store == |(First & OP_STORE));
        if (~OddFenceI) fence: assert (Fence == |(First & (OP_FENCE | OP_FENCE_TSO | OP_FENCEI)) & FenceI == |(First & OP_FENCEI));
      end
    end
    cov_word:  cover (~Compressed & |(Mine & OP_MUL));
    cov_comp:  cover (Compressed & |Mine);
    cov_ill:   cover (~Compressed & Illegal);
    cov_illc:  cover (Compressed & Illegal);
    cov_sys:   cover (Sys & |(First & OP_MRET));
    cov_odd:   cover (OddFenceI & ~Compressed);
  end
endmodule
