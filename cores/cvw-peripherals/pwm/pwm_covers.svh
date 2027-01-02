// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// The ordinary uses next to each condition.  A cover counts only while all conditions hold
  logic [3:0] PendingQ;
  always_ff @(posedge clk) PendingQ <= rules.Config.Pending;
  for (genvar i = 0; i < 16; i++) begin : regs
      if (!(CARRY && i == 15)) begin : s                   // with KNOWN_CARRY the count has no carry for the largest scale
        `COV(cov_scale, rules.Config.Scale == i & rules.CarryOut & rules.Enabled)
      end
      if (i == 0 | i == 2 | i == 4 | i >= 8 & i < 12) begin
        `COV(cov_read,  Second & ~Write & Offset == 8'(4*i) & Loaded != 0)
        if (i != 4) begin : w
          `COV(cov_write, Store & Offset == 8'(4*i) & Data != 0)
        end
      end
  end
  for (genvar i = 0; i < 4; i++) begin : compares
      `COV(cov_irq,      Interrupt[i] & rules.Config.Always)
      `COV(cov_falls,    PendingQ[i] & ~rules.Config.Pending[i] & rules.Config.Always & ~rules.Config.Center[i])
      `COV(cov_deglitch, rules.Config.Pending[i] & ~rules.High[i] & rules.Config.Deglitch & ~rules.Config.Sticky & rules.Hold)
      `COV(cov_sticky,   rules.Config.Pending[i] & ~rules.High[i] & rules.Config.Sticky & ~rules.Config.Deglitch)
      `COV(cov_cleared,  Store & Offset == 0 & rules.Config.Pending[i] & ~Data[28+i])
      `COV(cov_gang,     rules.Config.Gang[i] & rules.Config.Pending[i] & ~Gpio[i])
      `COV(cov_center,   PendingQ[i] & ~rules.Config.Pending[i] & rules.Falling[i] & rules.Config.Deglitch & rules.Config.Always)
  end
    `COV(cov_zerocmp,    rules.Config.ZeroCmp & rules.High[0] & rules.Compare[0] == 2 & rules.Enabled & rules.Config.Scale == 0)
    `COV(cov_zero_center, rules.Config.ZeroCmp & rules.High[0] & rules.Falling[0])
    `COV(cov_zero_stopped, rules.Config.ZeroCmp & rules.High[0] & ~rules.Enabled & rules.Count != 0)
    `COV(cov_oneshot,    rules.CycleEnd & rules.Config.OneShot & ~rules.Config.Always)
    `COV(cov_oneshot_again, Store & Offset == 0 & Data[13] & rules.CycleEnd)
    `COV(cov_write_end,  Store & Offset == 8 & rules.CycleEnd)
    `COV(cov_write_count, Store & Offset == 8 & rules.Enabled)
