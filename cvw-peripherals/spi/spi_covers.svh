// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// For each condition of spi_manual.sv: the ordinary use next to what it excludes still happens.  Included there with +define+COVERS
// A cover counts when all conditions still hold 8 cycles later: a condition may stop a run just after the access
`ifdef VERILATOR
  int Hits [string];
  function automatic void hit(string name); if (!Hits.exists(name)) begin $display("reached %s", name); $fflush; end Hits[name]++; endfunction
  `define COV(name, e) logic [7:0] name``Q = 0; always_ff @(posedge clk) begin name``Q <= Started & ~reset & Kept ? {name``Q[6:0], (e)} : 8'd0; if (name``Q[7] & Kept) hit(`"name`"); end
`else
  `define COV(name, e) logic [7:0] name``Q = 0; always_ff @(posedge clk) name``Q <= Started & ~reset ? {name``Q[6:0], (e)} : 8'd0; always_comb name: cover (name``Q[7]);
`endif
  logic WasFrameQ, WasHeldQ, RestQQ, WasIrqQ;
  always_ff @(posedge clk) begin
    WasFrameQ <= ~reset & Started & (WasFrameQ | Done);
    WasHeldQ  <= ~reset & Started & (WasHeldQ | HeldQ & RestQ);
    WasIrqQ   <= ~reset & Started & (WasIrqQ | irq);
    RestQQ    <= RestQ;
  end
  // settings at rest, each changed after a frame, and as soon as rest has come
  `COV(cov_set_div, Store & Offset == 8'h00 & RestQ & WasFrameQ & Data[11:0] != Div)
  `COV(cov_set_mode, Store & Offset == 8'h04 & RestQ & WasFrameQ & Data[1:0] != {Pol, Pha})
  `COV(cov_set_csid, Store & Offset == 8'h10 & RestQ & WasFrameQ & Data[1:0] != Id)
  `COV(cov_set_csdef, Store & Offset == 8'h14 & RestQ & WasFrameQ & Data[3:0] != Def)
  `COV(cov_set_csmode, Store & Offset == 8'h18 & RestQ & WasFrameQ & Data[1:0] != Mode)
  `COV(cov_set_delay0, Store & Offset == 8'h28 & RestQ & WasFrameQ & Data[23:0] != {SckCs, 8'b0, CsSck})
  `COV(cov_set_delay1, Store & Offset == 8'h2C & RestQ & WasFrameQ & Data[23:0] != {InterXfr, 8'b0, InterCs})
  `COV(cov_set_fmt, Store & Offset == 8'h40 & RestQ & WasFrameQ & Data[19:0] != {Len, 12'b0, Tx, Lsb, 2'b0})
  `COV(cov_set_soon, Setting & RestQ & ~RestQQ)
  `COV(cov_rd_div, Load & Offset == 8'h00 & WasFrameQ)
  `COV(cov_rd_mode, Load & Offset == 8'h04 & WasFrameQ)
  `COV(cov_rd_csid, Load & Offset == 8'h10 & WasFrameQ)
  `COV(cov_rd_csdef, Load & Offset == 8'h14 & WasFrameQ)
  `COV(cov_rd_csmode, Load & Offset == 8'h18 & WasFrameQ)
  `COV(cov_rd_delay0, Load & Offset == 8'h28 & WasFrameQ)
  `COV(cov_rd_delay1, Load & Offset == 8'h2C & WasFrameQ)
  `COV(cov_rd_fmt, Load & Offset == 8'h40 & WasFrameQ)
  `COV(cov_rd_txdata, Load & Offset == 8'h48 & WasFrameQ)
  `COV(cov_rd_rxdata, Load & Offset == 8'h4C & WasFrameQ)
  `COV(cov_rd_txmark, Load & Offset == 8'h50 & WasFrameQ)
  `COV(cov_rd_rxmark, Load & Offset == 8'h54 & WasFrameQ)
  `COV(cov_rd_ie, Load & Offset == 8'h70 & WasFrameQ)
  // the modes of the clock, the lengths, the order of the bits, and the direction
  `COV(cov_clock_0, Done & {FPol, FPha} == 0)
  `COV(cov_clock_1, Done & {FPol, FPha} == 1)
  `COV(cov_clock_2, Done & {FPol, FPha} == 2)
  `COV(cov_clock_3, Done & {FPol, FPha} == 3)
  `COV(cov_len_1, Done & Mine & FLen == 1)
  `COV(cov_len_2, Done & Mine & FLen == 2)
  `COV(cov_len_3, Done & Mine & FLen == 3)
  `COV(cov_len_4, Done & Mine & FLen == 4)
  `COV(cov_len_5, Done & Mine & FLen == 5)
  `COV(cov_len_6, Done & Mine & FLen == 6)
  `COV(cov_len_7, Done & Mine & FLen == 7)
  `COV(cov_len_8, Done & Mine & FLen == 8)
  `COV(cov_lsb, Done & Mine & FLsb)
  `COV(cov_tx_only, Done & Mine & FTx)
  `COV(cov_div_min, Done & FDiv == MIN_DIV)
  `COV(cov_div_large, Done & FDiv > 20)
  // the modes of CS, and the three writes that end a hold at rest
  `COV(cov_auto, Done & Mode == 0)
  `COV(cov_hold, Done & Mode == 2)
  `COV(cov_off, Done & Mode == 3)
  `COV(cov_hold_idle, HeldQ & RestQ)
  `COV(cov_hold_next, First & HeldQ)
  `COV(cov_end_csmode, Store & Offset == 8'h18 & HeldQ & RestQ & Data[1:0] == 0)
  `COV(cov_end_csid, Store & Offset == 8'h10 & HeldQ & RestQ & Data[1:0] != Id)
  `COV(cov_end_csdef, Store & Offset == 8'h14 & HeldQ & RestQ & Data[Id] != Def[Id])
  `COV(cov_other_pin, Store & Offset == 8'h14 & HeldQ & RestQ & Data[Id] == Def[Id] & Data[3:0] != Def)
  `COV(cov_delay_in_hold, Store & Offset == 8'h2C & HeldQ & RestQ)
`ifndef KNOWN_HELD
  `COV(cov_div_in_hold, Store & Offset == 8'h00 & HeldQ & RestQ & Data[11:0] != Div)
  `COV(cov_pol_in_hold, Store & Offset == 8'h04 & HeldQ & RestQ & Data[1] != Pol)
`endif
  `COV(cov_div_after_hold, Store & Offset == 8'h00 & WasHeldQ & Mode == 0 & Data[11:0] != Div)
  `COV(cov_frame_after_hold, First & WasHeldQ & Mode == 0)
  // bytes are written at any time, up to a full FIFO, and answers fill theirs
  `COV(cov_write_rest, Write & RestQ & WasFrameQ)
  `COV(cov_write_frame, Write & InFrame)
  `COV(cov_write_gap, Write & ~InFrame & ~RestQ & PendingQ == 0)
  `COV(cov_write_last, Write & PendingQ == 7)
  `COV(cov_receive_last, Last & ~FTx & RxQ == 7)
  `COV(cov_read_full, Took & RxQ == 8)
  `COV(cov_read_empty, LoadRxQ & Loaded[31])
  `COV(cov_answer_8, Took & DueQ & RxAheadQ == 0 & AnswerLen == 8)
  `COV(cov_answer_3, Took & DueQ & RxAheadQ == 0 & AnswerLen == 3)
  // the times are checked, with a delay of 0 and with others
  `COV(cov_cssck_0, First & Mode != 3 & NewCs & CsSck == 0)
  `COV(cov_sckcs_0, ActiveQ & ~Active & Mode == 0 & CleanQ & ~Setting & SckCs == 0)
  `COV(cov_intercs_0, ~ActiveQ & Active & CleanOffQ & InterCs == 0 & WasFrameQ)
  `COV(cov_interxfr_0, First & ~NewCs & CleanQ & InterXfr == 0)
  `COV(cov_cssck_2, First & Mode != 3 & NewCs & CsSck == 2)
  `COV(cov_sckcs_2, ActiveQ & ~Active & Mode == 0 & CleanQ & ~Setting & SckCs == 2)
  `COV(cov_intercs_2, ~ActiveQ & Active & CleanOffQ & InterCs == 2 & WasFrameQ)
  `COV(cov_interxfr_2, First & ~NewCs & CleanQ & InterXfr == 2)
  `COV(cov_idle_high, WriteQ.Halves > Waits + 11'd4 & ~InFrame & ~Edge & Pol)
  `COV(cov_end, RestQ & WriteQ.Halves > Waits + 11'd4 & Mode == 0 & WasFrameQ)
  `COV(cov_irq_tx, PendingQ == 0 & AgeQ.Halves > 4 & QuietQ.Halves > 4 & SteadyQ > 4 & irq & Enable == 1)
  `COV(cov_irq_rx, PendingQ == 0 & AgeQ.Halves > 4 & QuietQ.Halves > 4 & SteadyQ > 4 & irq & Enable == 2)
  `COV(cov_irq_done, PendingQ == 0 & AgeQ.Halves > 4 & QuietQ.Halves > 4 & SteadyQ > 4 & ~irq & Enable == 2 & WasIrqQ & RxQ != 0)
  // a new sckdiv, and a byte, while the inactive time of CS after a hold still runs
  logic DivInOffQ;
  always_ff @(posedge clk) DivInOffQ <= ~reset & Started & OffQ.Halves < {2'b0, InterCs, 1'b0} & (DivInOffQ | Store & Offset == 8'h00 & Data[11:0] != Div & WasHeldQ & RestQ);
`ifndef KNOWN_RELEASED
  `COV(cov_div_in_off, Write & RestQ & DivInOffQ & OffQ.Halves < {2'b0, InterCs, 1'b0})
`endif
