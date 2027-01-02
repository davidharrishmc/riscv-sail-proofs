// Next-state function of one RV32IMC instruction, transcribed from the ISA manual (combinational).
// SYSTEM instructions are only classified here; cve2_priv.sv gives their effect.
// Origin: cv32e40p-v1/proof/core/cv_spec.sv; only names differ.
// Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

module cve2_expand (               // compressed instruction to its 32-bit form
  input  logic [15:0] C,
  output logic [31:0] I,
  output logic        Bad        // reserved, or an extension that the core does not have
);
  logic [4:0]  RdP, Rs1P;        // the 3-bit register fields
  logic [31:0] Lui;
  assign RdP  = {2'b01, C[4:2]};
  assign Rs1P = {2'b01, C[9:7]};
  assign Lui  = {{15{C[12]}}, C[6:2], C[11:7], 7'h37};
  always_comb begin
    I = '0;
    Bad = 1'b0;
    case ({C[1:0], C[15:13]})
      5'b00_000: begin I = {2'b0, C[10:7], C[12:11], C[5], C[6], 2'b0, 5'd2, 3'b000, RdP, 7'h13}; Bad = C[12:5] == 0; end        // C.ADDI4SPN
      5'b00_010: I = {5'b0, C[5], C[12:10], C[6], 2'b0, Rs1P, 3'b010, RdP, 7'h03};                                                   // C.LW
      5'b00_110: I = {5'b0, C[5], C[12], RdP, Rs1P, 3'b010, C[11:10], C[6], 2'b0, 7'h23};                                            // C.SW
      5'b01_000: I = {{7{C[12]}}, C[6:2], C[11:7], 3'b000, C[11:7], 7'h13};                                                          // C.ADDI, C.NOP
      5'b01_001: I = {C[12], C[8], C[10:9], C[6], C[7], C[2], C[11], C[5:3], C[12], {8{C[12]}}, 5'd1, 7'h6f};                        // C.JAL
      5'b01_010: I = {{7{C[12]}}, C[6:2], 5'd0, 3'b000, C[11:7], 7'h13};                                                             // C.LI
      5'b01_011: begin                                                                                                               // C.ADDI16SP, C.LUI
        I = C[11:7] == 5'd2 ? {{3{C[12]}}, C[4:3], C[5], C[2], C[6], 4'b0, 5'd2, 3'b000, 5'd2, 7'h13} : Lui;
        Bad = {C[12], C[6:2]} == 0;
      end
      5'b01_100:
        case (C[11:10])
          2'b00, 2'b01: begin I = {1'b0, C[10], 5'b0, C[6:2], Rs1P, 3'b101, Rs1P, 7'h13}; Bad = C[12]; end                           // C.SRLI, C.SRAI
          2'b10: I = {{7{C[12]}}, C[6:2], Rs1P, 3'b111, Rs1P, 7'h13};                                                                // C.ANDI
          2'b11: begin
            Bad = C[12];
            case (C[6:5])
              2'b00: I = {7'h20, RdP, Rs1P, 3'b000, Rs1P, 7'h33};                                                                    // C.SUB
              2'b01: I = {7'h00, RdP, Rs1P, 3'b100, Rs1P, 7'h33};                                                                    // C.XOR
              2'b10: I = {7'h00, RdP, Rs1P, 3'b110, Rs1P, 7'h33};                                                                    // C.OR
              2'b11: I = {7'h00, RdP, Rs1P, 3'b111, Rs1P, 7'h33};                                                                    // C.AND
            endcase
          end
        endcase
      5'b01_101: I = {C[12], C[8], C[10:9], C[6], C[7], C[2], C[11], C[5:3], C[12], {8{C[12]}}, 5'd0, 7'h6f};                        // C.J
      5'b01_110, 5'b01_111:                                                                                                          // C.BEQZ, C.BNEZ
        I = {{4{C[12]}}, C[6:5], C[2], 5'd0, Rs1P, 2'b00, C[13], C[11:10], C[4:3], C[12], 7'h63};
      5'b10_000: begin I = {7'b0, C[6:2], C[11:7], 3'b001, C[11:7], 7'h13}; Bad = C[12]; end                                         // C.SLLI
      5'b10_010: begin I = {4'b0, C[3:2], C[12], C[6:4], 2'b0, 5'd2, 3'b010, C[11:7], 7'h03}; Bad = C[11:7] == 0; end                // C.LWSP
      5'b10_100:
        if (C[6:2] != 0)       I = {7'b0, C[6:2], C[12] ? C[11:7] : 5'd0, 3'b000, C[11:7], 7'h33};                                   // C.ADD, C.MV
        else if (C[11:7] != 0) I = {12'b0, C[11:7], 3'b000, 4'b0, C[12], 7'h67};                                                     // C.JALR, C.JR
        else begin             I = 32'h00100073; Bad = ~C[12]; end                                                                   // C.EBREAK
      5'b10_110: I = {4'b0, C[8:7], C[12], C[6:2], 5'd2, 3'b010, C[11:9], 2'b0, 7'h23};                                              // C.SWSP
      default: Bad = 1'b1;
    endcase
  end
endmodule

module cve2_spec (
  input  logic [31:0] Raw,             // instruction as fetched; a compressed one is in the low half
  input  logic [31:0] PC,
  input  logic [31:0] Rs1Val, Rs2Val,  // register operands
  input  logic [31:0] Word0, Word1,    // aligned memory word that contains the load address, and the next one
  input  logic [31:0] MulDivRes,       // result of operation MulDivOp on Rs1Val and Rs2Val
  output logic [31:0] Instr,           // after expansion
  output logic        Compressed,
  output logic        Illegal,         // not an instruction; then no output below holds anything but its default
  output logic        Sys, Csr,        // SYSTEM instruction with funct3 = 0, CSR access
  output logic        Fence, FenceI,
  output logic [31:0] NextPC,
  output logic        Jump, Branch, Taken,
  output logic        RdWrite,         // writes a register other than x0
  output logic [4:0]  Rd,
  output logic [31:0] RdVal,
  output logic        Load, Store,
  output logic        MulDiv,          // M instruction, with operation MulDivOp
  output logic [2:0]  MulDivOp,
  output logic [31:0] MemAdr,
  output logic        Cross,           // the access needs the next word too
  output logic [7:0]  Strb,            // bytes of the two words that are accessed
  output logic [63:0] StoreData
);
  logic [6:0]  Op, F7;
  logic [2:0]  F3;
  logic [31:0] ImmI, ImmS, ImmB, ImmU, ImmJ, SrcB, LoadShift, OpResult, Link, Wide;
  logic [4:0]  Shamt;
  logic        Legal, WritesRd, Alt, Bad;
  logic [3:0]  Bytes;

  assign Compressed = Raw[1:0] != 2'b11;
  cve2_expand expand(.C(Raw[15:0]), .I(Wide), .Bad);
  assign Instr = Compressed ? Wide : Raw;

  assign Link = PC + (Compressed ? 32'd2 : 32'd4);
  assign {F7, F3, Op} = {Instr[31:25], Instr[14:12], Instr[6:0]};
  assign Rd   = Instr[11:7];
  assign ImmI = {{20{Instr[31]}}, Instr[31:20]};
  assign ImmS = {{20{Instr[31]}}, Instr[31:25], Instr[11:7]};
  assign ImmB = {{19{Instr[31]}}, Instr[31], Instr[7], Instr[30:25], Instr[11:8], 1'b0};
  assign ImmU = {Instr[31:12], 12'b0};
  assign ImmJ = {{11{Instr[31]}}, Instr[31], Instr[19:12], Instr[20], Instr[30:21], 1'b0};

  // OP and OP-IMM
  assign SrcB  = (Op == 7'b0110011) ? Rs2Val : ImmI;
  assign Shamt = SrcB[4:0];
  assign Alt   = Instr[30] & (Op == 7'b0110011 | F3 == 3'b101);
  always_comb
    case (F3)
      3'b000: OpResult = Alt ? Rs1Val - SrcB : Rs1Val + SrcB;
      3'b001: OpResult = Rs1Val << Shamt;
      3'b010: OpResult = {31'b0, $signed(Rs1Val) < $signed(SrcB)};
      3'b011: OpResult = {31'b0, Rs1Val < SrcB};
      3'b100: OpResult = Rs1Val ^ SrcB;
      3'b101: if (Alt) OpResult = $signed(Rs1Val) >>> Shamt;
              else     OpResult = Rs1Val >> Shamt;
      3'b110: OpResult = Rs1Val | SrcB;
      3'b111: OpResult = Rs1Val & SrcB;
    endcase

  always_comb
    case (F3)
      3'b000:  Taken = Branch & Rs1Val == Rs2Val;
      3'b001:  Taken = Branch & Rs1Val != Rs2Val;
      3'b100:  Taken = Branch & $signed(Rs1Val) < $signed(Rs2Val);
      3'b101:  Taken = Branch & $signed(Rs1Val) >= $signed(Rs2Val);
      3'b110:  Taken = Branch & Rs1Val < Rs2Val;
      3'b111:  Taken = Branch & Rs1Val >= Rs2Val;
      default: Taken = 1'b0;
    endcase

  // memory: misaligned accesses are supported
  assign MemAdr    = Rs1Val + (Op[5] ? ImmS : ImmI);
  assign Bytes     = F3[1:0] == 2'b00 ? 4'b0001 : F3[1:0] == 2'b01 ? 4'b0011 : 4'b1111;
  assign Strb      = {4'b0, Bytes} << MemAdr[1:0];
  assign Cross     = (Load | Store) & (|Strb[7:4]);
  assign StoreData = {32'b0, Rs2Val} << {MemAdr[1:0], 3'b000};
  assign LoadShift = 32'({Word1, Word0} >> {MemAdr[1:0], 3'b000});

  always_comb begin
    {Legal, WritesRd, Load, Store, Jump, Branch, MulDiv, Sys, Csr, Fence, FenceI} = '0;
    RdVal = '0;
    case (Op)
      7'b0110111: begin {Legal, WritesRd} = 2'b11; RdVal = ImmU; end                    // LUI
      7'b0010111: begin {Legal, WritesRd} = 2'b11; RdVal = PC + ImmU; end               // AUIPC
      7'b1101111: begin {Legal, WritesRd, Jump} = 3'b111; RdVal = Link; end             // JAL
      7'b1100111: begin Legal = F3 == 0; {WritesRd, Jump} = 2'b11; RdVal = Link; end    // JALR
      7'b1100011: begin Legal = F3 != 3'b010 & F3 != 3'b011; Branch = 1'b1; end         // BRANCH
      7'b0000011: begin                                                                 // LOAD
        Legal = F3 != 3'b011 & F3 != 3'b110 & F3 != 3'b111;
        {WritesRd, Load} = 2'b11;
        case (F3)
          3'b000:  RdVal = {{24{LoadShift[7]}},  LoadShift[7:0]};
          3'b001:  RdVal = {{16{LoadShift[15]}}, LoadShift[15:0]};
          3'b100:  RdVal = {24'b0, LoadShift[7:0]};
          3'b101:  RdVal = {16'b0, LoadShift[15:0]};
          default: RdVal = LoadShift;
        endcase
      end
      7'b0100011: begin Legal = F3 == 3'b000 | F3 == 3'b001 | F3 == 3'b010; Store = 1'b1; end
      7'b0010011: begin                                                                 // OP-IMM
        Legal = F3[1:0] != 2'b01 | F7 == 7'b0000000 | (F3 == 3'b101 & F7 == 7'b0100000);
        WritesRd = 1'b1;
        RdVal = OpResult;
      end
      7'b0110011: begin                                                                 // OP
        MulDiv = F7 == 7'b0000001;
        Legal  = MulDiv | F7 == 7'b0000000 | (F7 == 7'b0100000 & (F3 == 3'b000 | F3 == 3'b101));
        WritesRd = 1'b1;
        RdVal = MulDiv ? MulDivRes : OpResult;
      end
      7'b0001111: begin                                                                 // FENCE, FENCE.I
        Legal  = F3 == 3'b000 | F3 == 3'b001;
        Fence  = 1'b1;
        FenceI = F3 == 3'b001;
      end
      7'b1110011: begin                                                                 // SYSTEM
        Sys = F3 == 3'b000;
        Csr = F3[1:0] != 2'b00;
        Legal = Sys | Csr;
        WritesRd = Csr;
      end
      default: ;
    endcase
    if (~Legal | (Compressed & Bad)) {WritesRd, Load, Store, Jump, Branch, MulDiv, Sys, Csr, Fence, FenceI} = '0;
  end

  always_comb
    if (Jump)       NextPC = Op[3] ? PC + ImmJ : (Rs1Val + ImmI) & ~32'd1;
    else if (Taken) NextPC = PC + ImmB;
    else            NextPC = Link;

  assign MulDivOp = F3;
  assign RdWrite  = WritesRd & Rd != 5'd0;
  assign Illegal  = ~Legal | (Compressed & Bad);
endmodule

module cve2_fault (                  // when the bus transfers of a load or store fail
  input  logic        Err0, Err1,    // the transfer of the first word, and of the second one
  input  logic        Cross,
  input  logic [31:0] MemAdr,
  output logic        AccErr,        // the instruction ends in an access fault
  output logic [31:0] AccAdr         // mtval: where the part in the first word that failed starts
);
  assign AccErr = Err0 | (Cross & Err1);
  assign AccAdr = Cross & ~Err0 ? {MemAdr[31:2] + 30'd1, 2'b00} : MemAdr;
endmodule
