// Machine-mode CSRs, traps and interrupts: the state and its next-state function (combinational).
// Text: privileged ISA manual.  "Choice" marks where the ISA allows several results and the core has this one.
// Origin: cv32e40p-v1/proof/core/cv_priv.sv, rewritten for the CSRs, faults and interrupts of cve2.
// Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

package cve2_priv_pkg;
  typedef struct packed {
    logic        MIE, MPIE;         // MPP is always M
    logic [31:0] IE;                // mie: 31:16 custom, 11 external, 7 timer, 3 software
    logic [23:0] TvecBase;          // Choice: 256-byte alignment, always vectored
    logic [31:0] Scratch, EPC, Tval;
    logic        CauseInt;          // Choice: mcause keeps bit 31 and bits 5:0
    logic [5:0]  CauseCode;
    logic [12:0] Inhibit;           // mcountinhibit; bit 1 is 0, bits 31:13 read 1
    logic [63:0] Cycle, Instret;
  } csrs_t;
  localparam logic [31:0] IRQS = 32'hFFFF0888;
endpackage

module cve2_priv import cve2_priv_pkg::*; (
  input  csrs_t       S,            // state before the instruction
  input  logic [31:0] PC, Raw, Instr, Rs1Val,
  input  logic        Compressed, Illegal, Sys, Csr, Store,
  input  logic        FetchErr, FetchErr2,   // the fetch failed; its second half failed and not its first
  input  logic        AccErr,       // a bus transfer of the load or store failed, at address AccAdr
  input  logic [31:0] AccAdr,
  input  logic [31:0] ExecNextPC,   // where the program continues without a trap or MRET
  input  logic [31:0] HpmVal,       // value of mhpmcounter3-31 and mhpmevent3-31, which are not specified
  input  logic [31:0] HartId,
  input  logic [31:0] IP,           // interrupt lines, which are mip
  input  logic        TakeInt,      // an interrupt is taken instead of the instruction
  output csrs_t       N,            // state after it, without the increment of mcycle
  output logic [31:0] NextPC,
  output logic        Trap,         // the instruction or the interrupt traps
  output logic        InstrTrap, EarlyTrap, Mret, Wfi,  // of the instruction alone; EarlyTrap: a trap that is no bus error of a load or store
  output logic        IntEnabled,   // an interrupt is pending and enabled
  output logic [5:0]  IntCode,
  output logic        CsrWrite,     // a legal CSR write, of CsrNew
  output logic [31:0] CsrVal, CsrNew
);
  logic [11:0] Adr;
  logic [6:0]  Bank;
  logic [4:0]  Num;
  logic        Exists, CsrLegal, WriteReq, Ecall, Ebreak, IllegalInstr;
  logic [31:0] Operand, Pending, Tval;
  logic [5:0]  Code;

  assign Adr = Instr[31:20];
  assign {Bank, Num} = Adr;

  always_comb begin
    Exists = 1'b1;
    CsrVal = '0;
    case (Adr)
      12'h300: CsrVal = {19'b0, 2'b11, 3'b0, S.MPIE, 3'b0, S.MIE, 3'b0};          // mstatus
      12'h301: CsrVal = 32'h40001104;                          // misa: RV32 I M C, read only
      12'h304: CsrVal = S.IE;
      12'h305: CsrVal = {S.TvecBase, 8'h01};
      12'h310: ;                                               // mstatush
      12'h320: CsrVal = {19'h7ffff, S.Inhibit};
      12'h340: CsrVal = S.Scratch;
      12'h341: CsrVal = S.EPC;
      12'h342: CsrVal = {S.CauseInt, 25'b0, S.CauseCode};
      12'h343: CsrVal = S.Tval;
      12'h344: CsrVal = IP & IRQS;
      12'h7A0, 12'h7A2, 12'h7A3, 12'h7A8, 12'h7AA: ;           // custom here: tselect, tdata2, tdata3, mcontext, scontext, writable only in debug mode
      12'h7A1: CsrVal = 32'h28001040;                          // custom here: tdata1
      12'h7C1: ;                                               // custom: secureseed
      12'hB00: CsrVal = S.Cycle[31:0];
      12'hB02: CsrVal = S.Instret[31:0];
      12'hB80: CsrVal = S.Cycle[63:32];
      12'hB82: CsrVal = S.Instret[63:32];
      12'hF11: CsrVal = 32'h602;                               // mvendorid, marchid, mimpid, mhartid, mconfigptr
      12'hF12: CsrVal = 32'd35;
      12'hF13, 12'hF15: ;
      12'hF14: CsrVal = HartId;
      default: begin
        Exists = Bank inside {7'b0011001, 7'b1011000, 7'b1011100} & Num >= 5'd3;  // mhpmevent3-31, mhpmcounter3-31 and their high halves
        CsrVal = HpmVal;
      end
    endcase
  end

  assign Operand  = Instr[14] ? {27'b0, Instr[19:15]} : Rs1Val;
  assign WriteReq = Instr[13:12] == 2'b01 | Instr[19:15] != 5'd0;
  assign CsrLegal = Exists & ~(WriteReq & Adr[11:10] == 2'b11);
  assign CsrNew   = Instr[13:12] == 2'b01 ? Operand : Instr[13:12] == 2'b10 ? CsrVal | Operand : CsrVal & ~Operand;

  // SYSTEM instructions other than CSR access
  assign Ecall  = Sys & Instr[31:7] == {12'h000, 13'b0};
  assign Ebreak = Sys & Instr[31:7] == {12'h001, 13'b0};
  assign Mret   = Sys & Instr[31:7] == {12'h302, 13'b0};
  assign Wfi    = Sys & Instr[31:7] == {12'h105, 13'b0};

  // interrupts: taken before the instruction
  assign Pending    = IP & IRQS & S.IE;
  assign IntEnabled = Pending != 0 & S.MIE;
  always_comb begin
    IntCode = Pending[11] ? 6'd11 : Pending[3] ? 6'd3 : 6'd7;
    for (int i = 31; i >= 16; i--) if (Pending[i]) IntCode = 6'(i);               // Choice: custom interrupts first, the lowest of them
  end

  assign IllegalInstr = Illegal | (Csr & ~CsrLegal) | (Sys & ~(Ecall | Ebreak | Mret | Wfi));
  assign EarlyTrap = FetchErr | IllegalInstr | Ecall | Ebreak;
  assign InstrTrap = EarlyTrap | AccErr;
  assign Trap     = TakeInt | InstrTrap;
  assign CsrWrite = Csr & WriteReq & ~Trap;
  assign NextPC   = Trap ? {S.TvecBase, TakeInt ? IntCode : 6'd0, 2'b00} : Mret ? S.EPC : ExecNextPC;

  always_comb begin
    if (TakeInt)           {Code, Tval} = {IntCode, 32'b0};
    else if (FetchErr)     {Code, Tval} = {6'd1, PC + (FetchErr2 ? 32'd2 : 32'd0)};
    else if (IllegalInstr) {Code, Tval} = {6'd2, Compressed ? {16'b0, Raw[15:0]} : Raw};
    else if (Ebreak)       {Code, Tval} = {6'd3, 32'b0};                           // Choice: mtval is 0 for EBREAK
    else if (Ecall)        {Code, Tval} = {6'd11, 32'b0};
    else                   {Code, Tval} = {Store ? 6'd7 : 6'd5, AccAdr};
    N = S;
    if (Trap) begin
      {N.CauseInt, N.CauseCode, N.Tval, N.EPC} = {TakeInt, Code, Tval, PC};
      {N.MPIE, N.MIE} = {S.MIE, 1'b0};
    end else begin
      if (~S.Inhibit[2]) N.Instret = S.Instret + 64'd1;
      if (Mret) {N.MIE, N.MPIE} = {S.MPIE, 1'b1};
      if (CsrWrite)
        case (Adr)
          12'h300: {N.MPIE, N.MIE} = {CsrNew[7], CsrNew[3]};
          12'h304: N.IE = CsrNew & IRQS;
          12'h305: N.TvecBase = CsrNew[31:8];
          12'h320: N.Inhibit = {CsrNew[12:2], 1'b0, CsrNew[0]};
          12'h340: N.Scratch = CsrNew;
          12'h341: N.EPC = {CsrNew[31:1], 1'b0};
          12'h342: {N.CauseInt, N.CauseCode} = {CsrNew[31], CsrNew[5:0]};
          12'h343: N.Tval = CsrNew;
          12'hB00: N.Cycle = {S.Cycle[63:32], CsrNew};
          12'hB80: N.Cycle = {CsrNew, S.Cycle[31:0]};
          12'hB02: N.Instret = {S.Instret[63:32], CsrNew};     // the write replaces the increment
          12'hB82: N.Instret = {CsrNew, S.Instret[31:0]};
          default: ;
        endcase
    end
  end
endmodule
