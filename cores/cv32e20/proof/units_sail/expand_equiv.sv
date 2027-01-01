// Purpose: Prove that cve2_expand agrees with the Sail decoder of compressed instructions, for one class of words
// Adapted from the rv32imc proof of CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Origin: cv32e40p-v1/proof/units, adapted to cve2

// Combinational: one SAT query covers every 16-bit word, whatever follows it in memory, and every state of the registers.
// sail_pair runs Sail's step function twice from the same state: on the 16-bit word, where Sail replaces the compressed
// instruction by the one it stands for (ExecuteAs), and on the 32-bit instruction that cve2_expand gives.  The two must
// write the same values to the registers, the PC and memory, and end in the same way.

module expand_equiv #(parameter logic [63:0] CLASS = "addi") (   // the names of the classes in extract.py
  input logic [31:0] InstrRaw
);
  logic [31:0] Instr, NextPC;
  logic [2:0]  Code16, Code32;       // 0 illegal, 1 retires, 2 breakpoint, 3 and 4 misaligned load and store, 7 anything else
  logic        Bad, Illegal, Same, Exception, PC0, MisaC, Load, Store, RegChange;
  logic [15:0] h;
  logic [63:0] Class;

  cve2_expand dut(.C(InstrRaw[15:0]), .I(Instr), .Bad);
  assign Illegal = Bad;
  sail_pair sail(.Word(InstrRaw), .Instr, .Code16, .Code32, .Same, .Exception, .PC0, .MisaC, .Load, .Store, .NextPC, .RegChange);
  assign h = InstrRaw[15:0];
  localparam logic [63:0] NONE = '0;

  // which class holds the word, written independently of the RTL and of Sail
  always_comb
    case ({h[1:0], h[15:13]})
      5'b00_000: Class = "addi4spn";
      5'b00_010, 5'b10_010: Class = "load";
      5'b00_110, 5'b10_110: Class = "store";
      5'b01_000: Class = "addi";                            // and c.nop
      5'b01_001, 5'b01_101: Class = "jal";                  // and c.j
      5'b01_010: Class = "li";
      5'b01_011: Class = h[11:7] == 5'd2 ? "li" : "lui";    // c.addi16sp is with c.li
      5'b01_100: case (h[11:10])
                   2'b00, 2'b01: Class = "shiftr";
                   2'b10:        Class = "addi4spn";        // c.andi
                   default:      Class = h[12] ? NONE : h[6] ? "orand" : "subxor";
                 endcase
      5'b01_110, 5'b01_111: Class = "branch";
      5'b10_000: Class = "shiftl";
      5'b10_100: if      (h[6:2] != 0)      Class = "move"; // c.mv, c.add
                 else if (h[11:7] != 0)     Class = "jalr"; // and c.jr
                 else                       Class = h[12] ? "ebreak" : NONE;
      default:   Class = NONE;
    endcase

  // The only assumptions.  misa.C is always 1, as ../sail proves,, and the PC is always even.
  always_comb begin
    misa_c:  assume (MisaC);
    pc_even: assume (~PC0);
  end

  always_comb begin
    if (h[1:0] != 2'b11) begin
      eq_only:    assert (Code16 == 0 | Class == CLASS);                        // Sail decodes a word only in its own class
      eq_none:    assert (Class != NONE | Illegal);                            // cve2_expand accepts only words that have a class
      if (Class == CLASS) begin
        eq_legal: assert (Illegal == (Code16 == 0));                           // illegal exactly when Sail's decoder says so
        if (~Illegal) begin
          eq_code:  assert (Code32 == Code16 & Code16 != 7 & ~Exception);
          eq_state: assert (Same);
        end
      end
    end
    // the statement is not empty
    if (CLASS == "mem64" | CLASS == "addiw" | CLASS == "rtypew") begin
      cov_rv64:  cover (h == 16'h6000 & Illegal);                              // c.ld
    end else begin
      cov_legal: cover (h[1:0] != 2'b11 & Class == CLASS & ~Illegal & Code16 == (CLASS == "ebreak" ? 2 : 1));
    end
    if (CLASS == "addi4spn" | CLASS == "li" | CLASS == "lui" | CLASS == "shiftr" | CLASS == "shiftl" | CLASS == "load")
      cov_illegal: cover (h[1:0] != 2'b11 & Class == CLASS & Illegal);
    if (CLASS != "ebreak" & CLASS != "branch" & CLASS != "store" & CLASS != "mem64" & CLASS != "addiw" &
        CLASS != "rtypew")
      cov_reg:   cover (Class == CLASS & Code16 == 1 & RegChange);
    if (CLASS == "branch" | CLASS == "jal" | CLASS == "jalr")
      cov_jump:  cover (Class == CLASS & Code16 == 1 & NextPC == 32'd100);
    if (CLASS == "load" | CLASS == "store")
      cov_mem:   cover (Class == CLASS & Code16 == 1 & (Load | Store));
  end
endmodule
