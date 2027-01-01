// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Helper invariants: each register of the GPIO is one of gpio_rules.sv
  always_comb inv_resets: assert (Started ? (reset == (Resets != 6 & Resets != 7)) & Resets != 0 : Resets == 0 & reset);
  always_comb if (~Live) inv_bus0: assert (~Req & ~Second);
  always_comb inv_bus: assert (~(Req & Second) & Offset[1:0] == 0);
  always_comb if (Started & reset) begin                   // the synchronizer fills with the 0 of a pin whose input is off
    if (Resets >= 2) inv_fill0: assert (rules.PinQ == 0);
    if (Resets >= 3) inv_fill1: assert (rules.Sync1 == 0);
    if (Resets >= 4) inv_fill2: assert (rules.Sync2 == 0);
    if (Resets >= 5) inv_fill3: assert (rules.Value == 0);
  end
`ifdef SIFIVE
`define GP   dut.dut.dut
`define SYNC dut.dut.dut.inSyncReg_inSyncReg
  logic [31:0] First, Middle, Final;
  assign First  = {`SYNC.output_chain_31.sync_2, `SYNC.output_chain_30.sync_2, `SYNC.output_chain_29.sync_2, `SYNC.output_chain_28.sync_2, `SYNC.output_chain_27.sync_2, `SYNC.output_chain_26.sync_2, `SYNC.output_chain_25.sync_2, `SYNC.output_chain_24.sync_2, `SYNC.output_chain_23.sync_2, `SYNC.output_chain_22.sync_2, `SYNC.output_chain_21.sync_2, `SYNC.output_chain_20.sync_2, `SYNC.output_chain_19.sync_2, `SYNC.output_chain_18.sync_2, `SYNC.output_chain_17.sync_2, `SYNC.output_chain_16.sync_2, `SYNC.output_chain_15.sync_2, `SYNC.output_chain_14.sync_2, `SYNC.output_chain_13.sync_2, `SYNC.output_chain_12.sync_2, `SYNC.output_chain_11.sync_2, `SYNC.output_chain_10.sync_2, `SYNC.output_chain_9.sync_2, `SYNC.output_chain_8.sync_2, `SYNC.output_chain_7.sync_2, `SYNC.output_chain_6.sync_2, `SYNC.output_chain_5.sync_2, `SYNC.output_chain_4.sync_2, `SYNC.output_chain_3.sync_2, `SYNC.output_chain_2.sync_2, `SYNC.output_chain_1.sync_2, `SYNC.output_chain.sync_2};
  assign Middle = {`SYNC.output_chain_31.sync_1, `SYNC.output_chain_30.sync_1, `SYNC.output_chain_29.sync_1, `SYNC.output_chain_28.sync_1, `SYNC.output_chain_27.sync_1, `SYNC.output_chain_26.sync_1, `SYNC.output_chain_25.sync_1, `SYNC.output_chain_24.sync_1, `SYNC.output_chain_23.sync_1, `SYNC.output_chain_22.sync_1, `SYNC.output_chain_21.sync_1, `SYNC.output_chain_20.sync_1, `SYNC.output_chain_19.sync_1, `SYNC.output_chain_18.sync_1, `SYNC.output_chain_17.sync_1, `SYNC.output_chain_16.sync_1, `SYNC.output_chain_15.sync_1, `SYNC.output_chain_14.sync_1, `SYNC.output_chain_13.sync_1, `SYNC.output_chain_12.sync_1, `SYNC.output_chain_11.sync_1, `SYNC.output_chain_10.sync_1, `SYNC.output_chain_9.sync_1, `SYNC.output_chain_8.sync_1, `SYNC.output_chain_7.sync_1, `SYNC.output_chain_6.sync_1, `SYNC.output_chain_5.sync_1, `SYNC.output_chain_4.sync_1, `SYNC.output_chain_3.sync_1, `SYNC.output_chain_2.sync_1, `SYNC.output_chain_1.sync_1, `SYNC.output_chain.sync_1};
  assign Final  = {`SYNC.output_chain_31.sync_0, `SYNC.output_chain_30.sync_0, `SYNC.output_chain_29.sync_0, `SYNC.output_chain_28.sync_0, `SYNC.output_chain_27.sync_0, `SYNC.output_chain_26.sync_0, `SYNC.output_chain_25.sync_0, `SYNC.output_chain_24.sync_0, `SYNC.output_chain_23.sync_0, `SYNC.output_chain_22.sync_0, `SYNC.output_chain_21.sync_0, `SYNC.output_chain_20.sync_0, `SYNC.output_chain_19.sync_0, `SYNC.output_chain_18.sync_0, `SYNC.output_chain_17.sync_0, `SYNC.output_chain_16.sync_0, `SYNC.output_chain_15.sync_0, `SYNC.output_chain_14.sync_0, `SYNC.output_chain_13.sync_0, `SYNC.output_chain_12.sync_0, `SYNC.output_chain_11.sync_0, `SYNC.output_chain_10.sync_0, `SYNC.output_chain_9.sync_0, `SYNC.output_chain_8.sync_0, `SYNC.output_chain_7.sync_0, `SYNC.output_chain_6.sync_0, `SYNC.output_chain_5.sync_0, `SYNC.output_chain_4.sync_0, `SYNC.output_chain_3.sync_0, `SYNC.output_chain_2.sync_0, `SYNC.output_chain_1.sync_0, `SYNC.output_chain.sync_0};
  always_comb if (Started) begin
    inv_regs: assert ({`GP.ieReg.reg_0, `GP.oeReg.reg_0, `GP.portReg, `GP.iofEnReg.reg_0, `GP.iofSelReg, `GP.xorReg} == {rules.InputEnable, rules.OutputEnable, rules.OutputValue, rules.FunctionEnable, rules.FunctionSelect, rules.Invert});
    inv_ie:   assert ({`GP.lowIeReg, `GP.highIeReg, `GP.fallIeReg, `GP.riseIeReg} == rules.Enable);
    inv_ip:   assert ({`GP.lowIpReg, `GP.highIpReg, `GP.fallIpReg, `GP.riseIpReg} == rules.Pending);
    inv_pass: assert (`GP.passthruHighIeReg == 0 & `GP.passthruLowIeReg == 0);       // not in the manual, and never written
    if (Resets >= 2) inv_sync0: assert (First == rules.PinQ);
    if (Resets >= 3) inv_sync1: assert (Middle == rules.Sync1);
    if (Resets >= 4) inv_sync2: assert (Final == rules.Sync2);
    if (reset)       inv_value0: assert (`GP.valueReg == 0);
    else             inv_value:  assert (`GP.valueReg == rules.Value);
  end
`else
  always_comb if (Started) begin
    inv_regs: assert ({dut.dut.input_en, dut.dut.output_en, dut.dut.output_val, dut.dut.iof_en, dut.dut.iof_sel, dut.dut.out_xor} == {rules.InputEnable, rules.OutputEnable, rules.OutputValue, rules.FunctionEnable, rules.FunctionSelect, rules.Invert});
    inv_ie:   assert ({dut.dut.low_ie, dut.dut.high_ie, dut.dut.fall_ie, dut.dut.rise_ie} == rules.Enable);
    inv_ip:   assert ({dut.dut.low_ip, dut.dut.high_ip, dut.dut.fall_ip, dut.dut.rise_ip} == rules.Pending);
    if (Resets >= 2) inv_sync1: assert (dut.dut.inputsync.mid == rules.Sync1);
    if (Resets >= 3) inv_sync2: assert (dut.dut.input2d == rules.Sync2);
    if (Resets >= 4) inv_value: assert (dut.dut.input3d == rules.Value);
  end
`endif
