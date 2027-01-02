// Purpose: Prove that serv_spec asks for the M result that the instruction needs, and writes it to rd
// Adapted from the rv32imc proof of CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

// Combinational: every instruction word, PC and register value.  ../units compares mdu_result with Sail, and decode_equiv.sv the M decode.
module muldiv_equiv (
  input logic [31:0] Raw, PC, Rs1Val, Rs2Val, AnyW0
);
  logic [31:0] Instr, NextPC, RdVal, MemAdr;
  logic        Compressed, Illegal, Sys, Csr, Fence, FenceI, Jump, Branch, Taken, RdWrite, Load, Store, MulDiv, Misaligned;
  logic [4:0]  Rd;
  logic [2:0]  MulDivOp;
  logic [3:0]  Strb;
  logic [31:0] StoreData;
  logic [31:0] Result;
  mdu_result #(32) result(.F(MulDivOp), .A(Rs1Val), .B(Rs2Val), .Result);
  serv_spec spec(.Word(AnyW0), .MulDivRes(Result), .*);
  always_comb if (MulDiv) begin
    md_value: assert (RdVal == Result & MulDivOp == Instr[14:12]);
    md_rd:    assert (Rd == Instr[11:7] & RdWrite == (Instr[11:7] != 0));
    cov_mulh: cover (MulDivOp == 3'b001 & Rd != 0);
  end
endmodule
