// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Helper invariants: each register of the PWM is one of pwm_rules.sv
  always_comb inv_resets: assert (Started ? (reset == (Resets != 6 & Resets != 7)) & Resets != 0 : Resets == 0 & reset);
  always_comb if (~Live) inv_bus0: assert (~Req & ~Second);
  always_comb inv_bus: assert (~(Req & Second) & Offset[1:0] == 0);
  always_comb if (Started & reset) inv_reset: assert (rules.Config == 0 & rules.Count == 0 & rules.Compare == '1);
  logic QuietQ;                                            // the flop behind Hold is not known yet, and the pending bits are 0
`ifdef SIFIVE
`define PT dut.dut.dut.pwm
  always_ff @(posedge clk) QuietQ <= ~ReadyQ;
  always_comb if (Started) begin
    if (reset) inv_start: assert (~ReadyQ & WrittenQ == 0);
    inv_count:   assert ({`PT.large_0, `PT.small_0} == rules.Count);
    inv_enables: assert ({`PT.io_regs_cfg_read_running_oneShot, `PT.io_regs_cfg_read_countAlways_countAlways} == {rules.Config.OneShot, rules.Config.Always});
    inv_extra:   assert ({`PT.extra_3, `PT.extra_2, `PT.extra_1, `PT.extra_0} == 0);
    if (WrittenQ[0]) inv_cmp0: assert (`PT.cmp_0 == rules.Compare[0]);
    if (WrittenQ[1]) inv_cmp1: assert (`PT.cmp_1 == rules.Compare[1]);
    if (WrittenQ[2]) inv_cmp2: assert (`PT.cmp_2 == rules.Compare[2]);
    if (WrittenQ[3]) inv_cmp3: assert (`PT.cmp_3 == rules.Compare[3]);
    if (~ReadyQ) inv_before: assert (rules.Config[27:0] == 0 & rules.Count == 0);
    else begin
      inv_written: assert (WrittenQ == '1);
      inv_config:  assert ({`PT.scale, `PT.countReset_zerocmp, `PT.io_regs_cfg_read_ip_0_ip_doSticky_deglitch, `PT.io_regs_cfg_read_ip_0_ip_doSticky_sticky} ==
                           {rules.Config.Scale, rules.Config.ZeroCmp, rules.Config.Deglitch, rules.Config.Sticky});
      inv_center:  assert ({`PT.elapsed_center_3, `PT.elapsed_center_2, `PT.elapsed_center_1, `PT.elapsed_center_0} == rules.Config.Center);
      inv_gang:    assert ({`PT.gang_3, `PT.gang_2, `PT.gang_1, `PT.gang_0} == rules.Config.Gang);
      inv_ip:      assert ({`PT.io_regs_cfg_read_ip_0_ip_3, `PT.io_regs_cfg_read_ip_0_ip_2, `PT.io_regs_cfg_read_ip_0_ip_1, `PT.io_regs_cfg_read_ip_0_ip_0} == rules.Config.Pending);
      if (QuietQ) inv_quiet: assert (rules.Config.Pending == 0);
      else        inv_hold:  assert (`PT.io_regs_cfg_read_ip_0_ip_doSticky == rules.Hold);
    end
  end
`else
  always_ff @(posedge clk) QuietQ <= reset | ~Started;
  always_comb if (Started) begin
    inv_ready:  assert (reset | ReadyQ | QuietQ);
    inv_config: assert (rules.Config == {dut.dut.PWMCompareIP, dut.dut.PWMConfig[16:13], 4'b0, dut.dut.PWMConfig[12:9], 2'b0, dut.dut.PWMConfig[8:7], 1'b0, dut.dut.PWMConfig[6:4], 4'b0, dut.dut.PWMConfig[3:0]});
    inv_count:  assert (rules.Count == dut.dut.PWMCount & rules.Compare == {dut.dut.PWMCompare3, dut.dut.PWMCompare2, dut.dut.PWMCompare1, dut.dut.PWMCompare0});
    if (QuietQ & ~reset) inv_quiet: assert (rules.Config.Pending == 0);
    if (~QuietQ & ~reset) inv_hold: assert (rules.Hold == dut.dut.PWMHoldOut);
  end
`endif
