// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
  // Covers from reset: each event happens, and an instruction is issued after it.
  logic [15:0] Saw, Event;
  logic        GateShut;
  assign Event = {
    Tick & BrTaken,                                                         // 15 branch taken
    StepIssue & Jump & SInstr[6:0] == 7'b1100111 & Rs1V != 0,               // 14 jalr with a base
    StepIssue & MulDiv & SInstr[14:12] == 3'd1,                             // 13 mulh
    StepIssue & MulDiv & SInstr[14:12] == 3'd4,                             // 12 div
    StepTrap & ~IrqNow & SInstr == 32'h00000073,                            // 11 ecall
    StepTrap & ~IrqNow & dut.id_stage_i.controller_i.illegal_insn_q,        // 10 illegal instruction
    StepMret,                                                               // 9
    StepFence & FenceI,                                                     // 8
    StepWfi & GateShut,                                                     // 7 wfi, after the clock has stopped
    StepTrap & IrqNow & Fsm == DECODE,                                      // 6
    StepTrap & IrqNow & Fsm == FIRST_FETCH,                                 // 5
    Tick & ValidE & E.Csr & E.CsrWrite & E.CsrAdr == 12'h300 & E.CsrNew[3], // 4 interrupts enabled
    LoadW & data_rvalid_i & W2nd & W.RdWrite,                               // 3 load across words
    GrantD & SecondE & E.Store,                                             // 2 store across words
    LsuCnt == 2'd2 & E.Store & W.Load,                                      // 1 two data transfers open
    Tick & Issue & Comp & Fsm == DECODE & SpecPC[31:1] == {T, Half} & RawD[15:0] == V & ~IsV(SpecMem)};  // 0 stale instruction, allowed before FENCE.I
  always_ff @(posedge clk_i)
    if (~rst_ni) {Saw, GateShut} <= '0;
    else begin
      Saw <= Saw | Event;
      GateShut <= GateShut | ~Tick;
    end
  for (genvar i = 0; i < 16; i++) begin : cov
    always_comb if (Live) cov_event: cover (Saw[i] & StepIssue);
  end
  always_comb if (Live) begin
    cov_two:   cover (IN == 2'd2 & ValidE & LsuCnt == 2'd1);
    cov_deep:  cover (FCnt == 2'd2 & AState == 3'd1 & ValidD);
  end
