// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// The ordinary use next to each condition
  logic [31:0] GotQ, LastQ;                                // the source of the claim in the last cycle, and the last one that was claimed
  logic [1:0]  ClaimsQ;
  logic        CompletedQ, ContextQ;
  always_ff @(posedge clk)
    if (~Live) {GotQ, LastQ, ClaimsQ, CompletedQ, ContextQ} <= '0;
    else begin
      GotQ <= rules.Claim ? LoadData : 0; ContextQ <= rules.Context;
      if (rules.Claim & LoadData != 0) begin LastQ <= LoadData; if (ClaimsQ != 3) ClaimsQ <= ClaimsQ + 1; CompletedQ <= 0; end
      if (rules.Complete & ClaimsQ != 0 & Data == LastQ & rules.Waiting[LastQ[3:0]] & rules.Enable[rules.Context][LastQ[3:0]]) CompletedQ <= 1;
    end
  for (genvar i = 1; i <= 14; i++) if (LATE || i inside {3, 6, 9, 10, 11, 12, 13, 14}) begin : sources
    `COV(cov_claim,    GotQ == i)
    `COV(cov_priority, Load & Offset == 4 * i & LoadData == 5)
    `COV(cov_complete, rules.Complete & Data == i & rules.Waiting[i] & rules.Enable[rules.Context][i])
    `COV(cov_again,    GotQ == i & LastQ == i & ClaimsQ > 1)
  end
  for (genvar c = 0; c < 2; c++) begin : contexts
    `COV(cov_notify,    RuleNotify[c] & ~RuleNotify[1-c] & ReadyQ)
    `COV(cov_enable,    Load & Offset == 26'h2000 + 26'h80 * c & LoadData != 0)
    `COV(cov_threshold, Load & Offset == 26'h200000 + 26'h1000 * c & LoadData == 7)
    `COV(cov_masked,    ReadyQ & ~RuleNotify[c] & rules.Best[c] != 0 & rules.BestPriority[c] == rules.Threshold[c])
    `COV(cov_below,     GotQ != 0 & ContextQ == c & rules.Threshold[c] == 7)     // a claim below the threshold
    `COV(cov_none,      ClaimQ & GotQ == 0 & ContextQ == c)
    `COV(cov_ignored,   rules.Complete & Data inside {[1:14]} & rules.Context == c & rules.Waiting[Data[3:0]] & ~rules.Enable[c][Data[3:0]])     // a completion of a source that is not enabled
  end
  `COV(cov_pending,  Load & Offset == 26'h1000 & LoadData != 0)
  `COV(cov_tie,      rules.Claim & LoadData == 9 & rules.Pending[10] & rules.Enable[rules.Context][10] & rules.Priority[10] == rules.Priority[9])
  `COV(cov_over,     rules.Claim & LoadData == 14 & rules.Pending[10] & rules.Enable[rules.Context][10] & rules.Priority[10] != 0)
  `COV(cov_zero,     rules.Claim & LoadData == 0 & (rules.Pending & rules.Enable[rules.Context]) != 0)     // priority 0 means never
  `COV(cov_level,    |(rules.Pending & ~Request))                                // a request is kept when the source is at 0 again
  `COV(cov_waits,    |(rules.Waiting & Request) & ClaimsQ == 1)                  // no new request before the completion
  `COV(cov_id0,      rules.Complete & Data == 0)
  `COV(cov_reserved, Load & ~Exists)
  `COV(cov_twoheld,  rules.Waiting[9] & rules.Waiting[10])
