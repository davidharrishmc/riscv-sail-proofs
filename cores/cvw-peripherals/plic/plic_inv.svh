// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Helper invariants: each register of the PLIC is one of plic_rules.sv
  always_comb inv_resets: assert (Started ? (reset == (Resets != 6 & Resets != 7)) & Resets != 0 : Resets == 0 & reset);
  always_comb if (~Live) inv_bus0: assert (~Req & ~Second & ~SetQ & ~ReadyQ & SetupQ == 0);
  always_comb inv_bus: assert (~(Req & Second) & Offset[1:0] == 0);
  always_comb inv_ready: assert (~ReadyQ | SetQ);
  always_comb if (Started) inv_wait: assert ((rules.Pending & rules.Waiting) == 0);
`ifdef SIFIVE
`define PL dut.dut.dut
  logic [14:1]      Flight, Pending;
  logic [14:1][2:0] Priority;
  assign Flight   = {`PL.gateways_gateway_13.inFlight, `PL.gateways_gateway_12.inFlight, `PL.gateways_gateway_11.inFlight, `PL.gateways_gateway_10.inFlight, `PL.gateways_gateway_9.inFlight, `PL.gateways_gateway_8.inFlight, `PL.gateways_gateway_7.inFlight, `PL.gateways_gateway_6.inFlight, `PL.gateways_gateway_5.inFlight, `PL.gateways_gateway_4.inFlight, `PL.gateways_gateway_3.inFlight, `PL.gateways_gateway_2.inFlight, `PL.gateways_gateway_1.inFlight, `PL.gateways_gateway.inFlight};
  assign Pending  = {`PL.pending_13, `PL.pending_12, `PL.pending_11, `PL.pending_10, `PL.pending_9, `PL.pending_8, `PL.pending_7, `PL.pending_6, `PL.pending_5, `PL.pending_4, `PL.pending_3, `PL.pending_2, `PL.pending_1, `PL.pending_0};
  assign Priority = {`PL.priority_13, `PL.priority_12, `PL.priority_11, `PL.priority_10, `PL.priority_9, `PL.priority_8, `PL.priority_7, `PL.priority_6, `PL.priority_5, `PL.priority_4, `PL.priority_3, `PL.priority_2, `PL.priority_1, `PL.priority_0};
  logic [4:0] Done;                                        // the registers of the setup that have their value
  assign Done = SetupQ - 5'(SetupQ != 0 & ~SetQ & (Req | Second));
  always_comb inv_setup: assert (SetupQ <= 18 & (~SetQ | SetupDone));
  always_comb if (SetupDone & ~SetQ) inv_last: assert (Req | Second);
  always_comb if (~SetQ & (Req | Second)) inv_order: assert (Write & SetupQ != 0 & Offset == (SetupQ < 15 ? 26'(4 * SetupQ) : SetupQ == 15 ? 26'h2000 : SetupQ == 16 ? 26'h2080 : SetupQ == 17 ? 26'h200000 : 26'h201000));
  always_comb if (Started) begin
    inv_pending: assert (Pending == rules.Pending);
    inv_flight:  assert (Flight == (rules.Pending | rules.Waiting));
    inv_full:    assert (`PL.out_back_front_q.full == Second);
    if (Second)    inv_queue: assert (`PL.out_back_front_q.ram[56:0] == {4'hf, Data, Offset[21:2], ~Write});
    if (Done > 14) inv_en0: assert ({`PL.enables_0_1, `PL.enables_0_0} == rules.Enable[0]);
    if (Done > 15) inv_en1: assert ({`PL.enables_1_1, `PL.enables_1_0} == rules.Enable[1]);
    if (Done > 16) inv_th0: assert (`PL.threshold_0 == rules.Threshold[0]);
    if (Done > 17) inv_th1: assert (`PL.threshold_1 == rules.Threshold[1]);
    if (ReadyQ)    inv_best: assert ({`PL.maxDevs_1, `PL.maxDevs_0} == {rules.BestQ[1][3:0], rules.BestQ[0][3:0]} & {`PL.intnodeOut_0_REG_1, `PL.intnodeOut_0_REG} == rules.BestPriorityQ);
  end
  for (genvar i = 1; i <= 14; i++) begin : priorities
    always_comb if (Started & Done >= i) inv_priority: assert (Priority[i] == rules.Priority[i]);
  end
  for (genvar c = 0; c < 2; c++) begin : decisions
    always_comb if (Started) inv_id: assert (rules.BestQ[c] <= 14);
  end
`else
  logic [14:1] JustQ;                                      // Wally clears the pending bit one cycle after the claim
  always_comb for (int s = 1; s <= 14; s++) JustQ[s] = ClaimQ & GotQ == s;
  always_comb if (Started) begin
    inv_regs:     assert ({dut.dut.intPriority, dut.dut.intEn, dut.dut.intThreshold} == {rules.Priority, rules.Enable, rules.Threshold});
    inv_progress: assert (dut.dut.intInProgress == rules.Waiting);
    inv_pending:  assert (dut.dut.intPending == (rules.Pending | JustQ));
    inv_just:     assert ((JustQ & ~rules.Waiting) == 0);
  end
`endif
