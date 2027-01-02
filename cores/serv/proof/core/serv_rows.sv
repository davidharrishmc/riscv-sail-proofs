// The table "Steps that are not covered" of ../../README.md, row by row.  serv_refine.sv proves that serv_priv.sv ends the claim at exactly these steps.
// Illegal comes from serv_spec.sv: ../sail/decode_equiv.sv proves that it is what Sail's decoder says.
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

module serv_rows (
  input  logic [31:0] Instr, Rs1Val, EPC,      // 32-bit form of the instruction, its first operand, and mepc before the step
  input  logic        Illegal, TakeInt,        // TakeInt: an interrupt is taken instead of the instruction
  output logic        Inside                   // the step is covered
);
  logic Row1, Row2, Row3, Row4, Row5, Row6;
  always_comb begin
    {Row1, Row2, Row3, Row4, Row5, Row6} = '0;
    Row1 = Illegal;                                                                          // illegal instructions, interrupted or not
    casez (Instr)
      32'b????????????_?????_001_?????_0001111: Row3 = Instr != 32'h0000100F;                // FENCE.I with a field that is not 0
      32'b????????????_?????_000_?????_1110011:
        case (Instr)
          32'h00000073: Row6 = TakeInt;                                                      // ECALL
          32'h00100073: ;                                                                    // EBREAK
          32'h30200073: {Row4, Row6} = {~TakeInt & EPC[1], TakeInt};                         // MRET
          32'h10500073: Row2 = ~TakeInt;                                                     // WFI
          default:      Row1 = 1'b1;                                                         // SRET and others
        endcase
      32'b????????????_?????_???_?????_1110011:                                              // CSR instructions
        case (Instr[31:20])
          12'h305, 12'h340, 12'h342: ;                                                       // mtvec, mscratch, mcause
          12'h300, 12'h341, 12'h343: Row6 = TakeInt;                                         // mstatus, mepc, mtval
          12'h304: case (Instr[14:12])                                                       // mie: only with rd = x0, and if bit 7 is written or in the mask
            3'b001, 3'b101: {Row5, Row6} = {~TakeInt & Instr[11:7] != 0, TakeInt};           // CSRRW, CSRRWI
            3'b010, 3'b011: {Row5, Row6} = {~TakeInt & ~(Instr[11:7] == 0 & Instr[19:15] != 0 & Rs1Val[7]), TakeInt};   // CSRRS, CSRRC
            default:        {Row5, Row6} = {~TakeInt, TakeInt};                              // CSRRSI, CSRRCI: the mask has 5 bits
          endcase
          // CSRs that SERV does not have: bits 6, 2, 1 and 0 of the address pick the one that it takes
          default: casez ({Instr[26], Instr[22:20]})
            4'b0??1, 4'b1??0: ;                                                              // mtvec, mscratch, mcause
            default: Row6 = TakeInt;                                                         // mstatus, mie, mepc, mtval, also together with mcause
          endcase
        endcase
      default: ;
    endcase
  end
  assign Inside = ~(Row1 | Row2 | Row3 | Row4 | Row5 | Row6);
endmodule
