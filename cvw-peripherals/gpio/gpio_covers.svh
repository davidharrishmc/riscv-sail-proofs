// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// The ordinary uses next to each condition.  A cover counts only while all conditions hold
  logic [31:0] ValueQ;
  logic [3:0][31:0] PendingQ;
  always_ff @(posedge clk) {ValueQ, PendingQ} <= {rules.Value, rules.Pending};
  for (genvar i = 0; i <= 16; i++) if (i != 4 & i != 5) begin : regs
      `COV(cov_read,  Second & ~Write & Offset == 8'(4*i) & Loaded != 0)
      `COV(cov_write, Store & Offset == 8'(4*i) & Data != 0)
  end
  for (genvar k = 0; k < 4; k++) begin : kinds
      `COV(cov_irq,       Interrupt & rules.Enable == 128'h40 << 32*k)
      `COV(cov_clear,     PendingQ[k][6] & ~rules.Pending[k][6])
      `COV(cov_set_again, Store & Offset == 8'(8'h1C + 8*k) & Data[6] & rules.Condition[k][6] & rules.Pending[k][6])
      `COV(cov_kept,      Interrupt & rules.Enable == 128'h40 << 32*k & ~rules.Condition[k][6])
  end
    `COV(cov_input,      Second & ~Write & Offset == 0 & Loaded == 32'hA5 & rules.OutputEnable == 0)
  logic [2:0] LowQ;
  always_ff @(posedge clk) LowQ <= In[20] ? 0 : LowQ + 3'(LowQ != 7);       // the level from outside has been 0 for 7 cycles
    `COV(cov_loopback,   Second & ~Write & Offset == 0 & Loaded[20] & LowQ == 7)
    `COV(cov_invert,     Out == 32'hF0 & rules.OutputValue == 0 & OutEnable == '1)
    `COV(cov_function,   Out == 32'h5 & rules.OutputValue == 0 & rules.Invert == 0 & rules.FunctionEnable == 32'hf)
    `COV(cov_software,   Out[3:0] == 4'h5 & Function == 4'hA & rules.FunctionEnable == 0)
    `COV(cov_no_function, Out == 32'h50 & rules.FunctionEnable == '1 & rules.FunctionSelect == '1)
