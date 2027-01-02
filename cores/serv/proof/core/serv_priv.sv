// Machine-mode CSRs, traps and the timer interrupt: the state and its next-state function (combinational), and which steps the statement covers.
// Text: Sail doCSR, read_CSR, write_CSR, trap_handler, MRET, try_step.  "Choice" marks where SERV differs from Sail; ../../README.md lists them.
// Adapted from cv32e40p-v1/proof/core/cv_priv.sv
// Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

package serv_priv_pkg;
  typedef struct packed {
    logic        MIE, MPIE;         // Choice: software can neither read nor write MPIE, and MRET keeps it
    logic        MTIE;
    logic [31:0] Tvec;              // Choice: bits 1:0 are stored, and ignored by a trap
    logic [31:0] Scratch;
    logic [31:0] EPC;               // Choice: bit 0 is stored
    logic [31:0] Tval;
    logic        CauseInt;          // Choice: mcause keeps bit 31 and bits 3:0
    logic [3:0]  CauseCode;
  } csrs_t;
endpackage

module serv_priv import serv_priv_pkg::*; (
  input  csrs_t       S,            // state before the instruction
  input  logic [31:0] PC, Instr, Rs1Val,
  input  logic        Illegal, Sys, Csr, Store,
  input  logic        Misaligned,   // a load or store that traps
  input  logic [31:0] MemAdr,
  input  logic [31:0] ExecNextPC,   // where the program continues without a trap or MRET
  input  logic [31:0] IntTval,      // Choice: after an interrupt mtval has any value
  input  logic        TakeInt,      // the interrupt is taken instead of the instruction
  output csrs_t       N,            // state after it
  output logic [31:0] NextPC,
  output logic        Trap, Mret,
  output logic [31:0] CsrVal, CsrNew,
  output logic        Covered       // the statement covers this step
);
  logic [11:0] Adr;
  logic [31:0] Operand;
  logic        Write, Exists, Ecall, Ebreak, Wfi, BlindMie;

  assign Adr = Instr[31:20];
  always_comb begin
    Exists = 1'b1;
    CsrVal = '0;
    case (Adr)
      12'h300: CsrVal = {19'b0, 2'b11, 7'b0, S.MIE, 3'b0};      // mstatus.  Choice: MPIE reads 0
      12'h304: CsrVal = {24'b0, S.MTIE, 7'b0};                  // mie.  SERV reads 0, an error: Covered leaves out where that matters
      12'h305: CsrVal = S.Tvec;
      12'h340: CsrVal = S.Scratch;
      12'h341: CsrVal = S.EPC;
      12'h342: CsrVal = {S.CauseInt, 27'b0, S.CauseCode};
      12'h343: CsrVal = S.Tval;
      default: Exists = 1'b0;
    endcase
  end
  assign Operand = Instr[14] ? {27'b0, Instr[19:15]} : Rs1Val;
  assign Write   = Instr[13:12] == 2'b01;
  assign CsrNew  = Write ? Operand : Instr[13:12] == 2'b10 ? CsrVal | Operand : CsrVal & ~Operand;

  assign Ecall  = Sys & Instr[31:7] == {12'h000, 13'b0};
  assign Ebreak = Sys & Instr[31:7] == {12'h001, 13'b0};
  assign Mret   = Sys & Instr[31:7] == {12'h302, 13'b0};
  assign Wfi    = Sys & Instr[31:7] == {12'h105, 13'b0};

  assign Trap   = TakeInt | Ecall | Ebreak | Misaligned;
  assign NextPC = Trap ? {S.Tvec[31:2], 2'b00} : Mret ? {S.EPC[31:1], 1'b0} : ExecNextPC;

  always_comb begin
    N = S;
    if (Trap) begin
      N.CauseInt  = TakeInt;
      N.CauseCode = TakeInt ? 4'd7 : Ecall ? 4'd11 : Ebreak ? 4'd3 : Store ? 4'd6 : 4'd4;
      N.Tval      = TakeInt ? IntTval : Ecall ? 32'd0 : Ebreak ? PC : MemAdr;
      N.EPC       = PC;
      {N.MPIE, N.MIE} = {S.MIE, 1'b0};
    end else if (Mret) N.MIE = S.MPIE;
    else if (Csr)
      case (Adr)
        12'h300: N.MIE     = CsrNew[3];
        12'h304: N.MTIE    = CsrNew[7];
        12'h305: N.Tvec    = CsrNew;
        12'h340: N.Scratch = CsrNew;
        12'h341: N.EPC     = CsrNew;
        12'h342: {N.CauseInt, N.CauseCode} = {CsrNew[31], CsrNew[3:0]};
        12'h343: N.Tval    = CsrNew;
        default: ;
      endcase
  end

  // What the statement covers.  At every other step the claim ends.  serv_rows.sv has the same in another form.
  // The interrupt is taken before the instruction has any effect, so it could be covered on every word.  But on many words that SERV does not know it goes wrong too,
  // because SERV looks at a few bits only: on SRET and 0xffffffff as on MRET, and on "csrr cycle" as on mstatus (errors 2 and 3).
  assign BlindMie = Instr[11:7] == 5'd0 & (Write | Operand[7]);  // the result does not depend on the old value of mie
  always_comb begin
    Covered = ~Illegal & (~Sys | Ecall | Ebreak | Mret | (Wfi & TakeInt)) & (~Csr | Exists);
    if (TakeInt) begin                                           // errors of SERV: an interrupt on one of these does something else
      if (Ecall | Mret | (Csr & Adr inside {12'h300, 12'h304, 12'h341, 12'h343})) Covered = 1'b0;
    end else begin
      if (Mret & S.EPC[1]) Covered = 1'b0;                       // error: MRET clears bit 1
      if (Csr & Adr == 12'h304 & ~BlindMie) Covered = 1'b0;      // error: mie reads 0
    end
  end
endmodule
