// Machine-mode CSRs, traps and interrupts: the state and its next-state function (combinational).
// Text: Sail check_CSR, doCSR, read_CSR, write_CSR, trap_handler, MRET, try_step.
// "Choice" marks where the ISA allows several results and the core's differs from the one Sail takes.
// Parts from the formal proofs of CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

package cv_priv_pkg;
  typedef struct packed {
    logic        MIE, MPIE;
    logic [31:0] IE;                // mie: 31:16 custom, 11 external, 7 timer, 3 software
    logic [23:0] TvecBase;          // Choice: 256-byte alignment
    logic        TvecMode;
    logic [31:0] Scratch, EPC;
    logic        CauseInt;          // Choice: mcause keeps bit 31 and bits 4:0
    logic [4:0]  CauseCode;
    logic [3:0]  Inhibit;           // mcountinhibit; bit 1 is 0
    logic [15:0] Event3;            // mhpmevent3
    logic [63:0] Instret;
  } csrs_t;
  localparam logic [31:0] IRQS = 32'hFFFF0888;
endpackage

module cv_priv import cv_priv_pkg::*; (
  input  csrs_t       S,            // state before the instruction
  input  logic [31:0] PC, Instr, Rs1Val,
  input  logic        Illegal, Sys, Csr,
  input  logic [31:0] ExecNextPC,   // where the program continues without a trap or MRET
  input  logic [63:0] Cycle, Count3,// present values of mcycle and mhpmcounter3
  input  logic [31:0] HartId,
  input  logic [31:0] IPInt, IPRead,// interrupts that decide on a trap now, and value of mip for a CSR access
  input  logic        TakeInt,      // an interrupt is taken instead of the instruction
  output csrs_t       N,            // state after it
  output logic [31:0] NextPC,
  output logic        Trap,         // the instruction or the interrupt traps
  output logic        InstrTrap, Mret, Wfi,  // of the instruction alone
  output logic        IntEnabled,   // an interrupt is pending and enabled
  output logic [4:0]  IntCode,
  output logic        Status,       // CSR access after which the core flushes its pipeline
  output logic        CsrWrite,     // a legal CSR write, of CsrNew
  output logic [31:0] CsrVal, CsrNew
);
  logic [11:0] Adr;
  logic [6:0]  Bank;
  logic [4:0]  Num;
  logic        Exists, CsrLegal, WriteReq, Ecall, Ebreak, IllegalInstr;
  logic [31:0] Operand, Pending;
  logic [63:0] Counter;
  logic [4:0]  Code;

  assign Adr = Instr[31:20];
  assign {Bank, Num} = Adr;
  assign Counter = Num == 5'd0 ? Cycle : Num == 5'd2 ? S.Instret : Num == 5'd3 ? Count3 : '0;

  always_comb begin
    Exists = 1'b1;
    Status = 1'b0;
    CsrVal = '0;
    case (Adr)
      12'h300: begin CsrVal = {19'b0, 2'b11, 3'b0, S.MPIE, 3'b0, S.MIE, 3'b0}; Status = 1'b1; end   // mstatus: MPP is always M
      12'h301: CsrVal = 32'h40001104;                          // misa: RV32 I M C, read only
      12'h304: CsrVal = S.IE;
      12'h305: begin CsrVal = {S.TvecBase, 7'b0, S.TvecMode}; Status = 1'b1; end
      12'h320: begin CsrVal = {28'b0, S.Inhibit}; Status = 1'b1; end
      12'h340: CsrVal = S.Scratch;
      12'h341: begin CsrVal = S.EPC; Status = 1'b1; end
      12'h342: begin CsrVal = {S.CauseInt, 26'b0, S.CauseCode}; Status = 1'b1; end
      12'h343: ;                                               // mtval: Choice: always 0
      12'h344: CsrVal = IPRead;
      12'h7A0, 12'h7A2, 12'h7A3, 12'h7A8, 12'h7AA: ;           // tselect, tdata2, tdata3, mcontext, scontext: writable only in debug mode
      12'h7A1: CsrVal = 32'h28001040;                          // tdata1: mcontrol, dmode = 1, action = 1, m = 1, execute = 0
      12'h7A4: CsrVal = 32'h00000004;                          // tinfo: only type 2
      12'hF11: CsrVal = 32'h602;                               // mvendorid, marchid, mimpid, mhartid
      12'hF12: CsrVal = 32'h4;
      12'hF13: ;
      12'hF14: CsrVal = HartId;
      default:
        case (Bank)
          7'b0011001: begin                                    // mhpmevent3-31
            Exists = Num >= 5'd3;
            Status = 1'b1;
            if (Num == 5'd3) CsrVal = {16'b0, S.Event3};
          end
          7'b1011000, 7'b1100000: begin Exists = Num != 5'd1; Status = 1'b1; CsrVal = Counter[31:0];  end  // mcycle.. and cycle..
          7'b1011100, 7'b1100100: begin Exists = Num != 5'd1; Status = 1'b1; CsrVal = Counter[63:32]; end
          default: Exists = 1'b0;
        endcase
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
  assign Pending    = IPInt & S.IE;
  assign IntEnabled = Pending != 0 & S.MIE;
  always_comb begin
    IntCode = Pending[11] ? 5'd11 : Pending[3] ? 5'd3 : 5'd7;
    for (int i = 16; i < 32; i++) if (Pending[i]) IntCode = 5'(i);
  end

  assign IllegalInstr = Illegal | (Csr & ~CsrLegal) | (Sys & ~(Ecall | Ebreak | Mret | Wfi));
  assign InstrTrap = IllegalInstr | Ecall | Ebreak;
  assign Trap     = TakeInt | InstrTrap;
  assign CsrWrite = Csr & WriteReq & ~Trap;
  assign Code     = IllegalInstr ? 5'd2 : Ebreak ? 5'd3 : 5'd11;
  assign NextPC   = Trap ? {S.TvecBase, 1'b0, (TakeInt & S.TvecMode) ? IntCode : 5'd0, 2'b00} : Mret ? S.EPC : ExecNextPC;

  always_comb begin
    N = S;
    if (Trap) begin
      N.CauseInt  = TakeInt;
      N.CauseCode = TakeInt ? IntCode : Code;
      N.EPC       = PC;
      {N.MPIE, N.MIE} = {S.MIE, 1'b0};
    end else begin
      if (~S.Inhibit[2]) N.Instret = S.Instret + 64'd1;
      if (Mret) {N.MIE, N.MPIE} = {S.MPIE, 1'b1};
      if (CsrWrite)
        case (Adr)
          12'h300: {N.MPIE, N.MIE} = {CsrNew[7], CsrNew[3]};
          12'h304: N.IE = CsrNew & IRQS;
          12'h305: {N.TvecBase, N.TvecMode} = {CsrNew[31:8], CsrNew[0]};
          12'h320: N.Inhibit = CsrNew[3:0] & 4'b1101;
          12'h323: N.Event3 = CsrNew[15:0];
          12'h340: N.Scratch = CsrNew;
          12'h341: N.EPC = {CsrNew[31:1], 1'b0};
          12'h342: {N.CauseInt, N.CauseCode} = {CsrNew[31], CsrNew[4:0]};
          12'hB02: N.Instret = {S.Instret[63:32], CsrNew};     // the write replaces the increment
          12'hB82: N.Instret = {CsrNew, S.Instret[31:0]};
          default: ;
        endcase
    end
  end
endmodule
