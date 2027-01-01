  // Copyright (C) 2026 David_Harris@hmc.edu
  // SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
  // Not part of the proof: search.sh puts this into a copy of cv_refine.sv, for searches from reset whose first instructions are constants.
  // Use with GUIDE, which starts at 0x80 and answers each fetch in the next cycle, so that at most one fetch is open.
  // START0 to START3 are the words at 0x80, 0x84, 0x88 and 0x8c.  All other words, and irq_i if GUIDE allows interrupts, stay free.
  `ifdef START0
  logic [31:0] StartAdr;                                     // address of the open fetch
  always_ff @(posedge clk_i) if (GrantI) StartAdr <= instr_addr_o;
  always_comb if (Started & instr_rvalid_i) begin
    start_0: assume (StartAdr != 32'h80 | instr_rdata_i == `START0);
    `ifdef START1
    start_1: assume (StartAdr != 32'h84 | instr_rdata_i == `START1);
    `endif
    `ifdef START2
    start_2: assume (StartAdr != 32'h88 | instr_rdata_i == `START2);
    `endif
    `ifdef START3
    start_3: assume (StartAdr != 32'h8c | instr_rdata_i == `START3);
    `endif
  end
  `endif
