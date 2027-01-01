// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// For each condition of uart_oc_compare.sv: the ordinary use next to what it excludes still happens.  Included there with +define+COVERS
// A cover counts when all conditions still hold 8 cycles later: a condition may stop a run just after the access.  In simulation the run ends at the first broken condition
`ifdef VERILATOR
  int Hits [string];
  function automatic void hit(string name); if (!Hits.exists(name)) begin $display("reached %s", name); $fflush; end Hits[name]++; endfunction
  `define COV(name, e) logic [7:0] name``Q = 0; always_ff @(posedge clk) begin name``Q <= {name``Q[6:0], Started & ~reset & (e)}; if (name``Q[7]) hit(`"name`"); end
`else
  `define COV(name, e) logic [7:0] name``Q = 0; always_ff @(posedge clk) name``Q <= {name``Q[6:0], Started & ~reset & (e)}; always_comb name: cover (name``Q[7]);
`endif
  logic SawTimeoutQ = 0, SawErrorQ = 0, SawDeltaQ = 0, SawThreQ = 0, WasAQ = 0, WasBQ = 0, WasWrongQ = 0, HereAQ = 0, HereBQ = 0, SetIer0;     // Was: at any time before.  Here: since the FIFO was read or empty
  assign SetIer0 = Write & A == 1 & ~rules.Dlab & ~rules.IER[0] & Din[0];
  always_ff @(posedge clk) begin
    SawTimeoutQ <= ~reset & (Read & A == 2 ? Dout == 8'hCC : SawTimeoutQ);                 // the last read of IIR showed it
    SawThreQ    <= ~reset & (Read & A == 2 ? Dout[3:0] == 2 : SawThreQ & ~rules.WriteTHR);
    SawErrorQ   <= ~reset & (Read & A == 5 ? Dout[4:2] != 0 : SawErrorQ);
    SawDeltaQ   <= ~reset & (Read & A == 6 ? Dout[3:0] != 0 : SawDeltaQ);
    WasAQ       <= ~reset & (WasAQ | CaseAQ);
    WasBQ       <= ~reset & (WasBQ | CaseBQ);
    WasWrongQ   <= ~reset & (WasWrongQ | WrongQ);
    HereAQ      <= ~Leave & (HereAQ | CaseA);
    HereBQ      <= ~Leave & (HereBQ | CaseB);
  end
  // req_setup, req_ready, req_format: the format is set, and set again after traffic
  `COV(cov_ready, Ready)
  `COV(cov_format_again, Write & A == 3 & &SetQ & Din[5:0] != rules.LCR[5:0] & WasWrongQ)
  `COV(cov_divisor_again, Write & A == 0 & rules.Dlab & &SetQ & Din != rules.DLL)
  // req_empty, req_full, req_overrun
  `COV(cov_read_last, rules.ReadRBR & rules.RxCount == 1)
  `COV(cov_read_full, rules.ReadRBR & rules.RxCount == 16)
  `COV(cov_write_idle, rules.WriteTHR & rules.TxCount == 0 & ~TxBusy & rules.TemtQ)
  `COV(cov_write_busy, rules.WriteTHR & rules.TxCount != 0 & TxBusy)
  `COV(cov_write_last, rules.WriteTHR & rules.TxCount == 15)
  `COV(cov_receive_last, RxDone & rules.RxCount == 15)
  // req_test, req_dep_mcr, req_dep_dlab: every other register is read and written
  `COV(cov_rd_ier, Read & A == 1 & ~rules.Dlab)
  `COV(cov_rd_iir, Read & A == 2)
  `COV(cov_rd_lcr, Read & A == 3)
  `COV(cov_rd_lsr, Read & A == 5)
  `COV(cov_rd_msr, Read & A == 6)
  `COV(cov_rd_scr, Read & A == 7 & Dout != 0)
  `COV(cov_rd_dll, Read & A == 0 & rules.Dlab)
  `COV(cov_rd_dlm, Read & A == 1 & rules.Dlab)
  `COV(cov_wr_mcr, Write & A == 4 & Din[1:0] == 2)
  `COV(cov_rd_dlab_scr, Read & A == 7 & rules.Dlab)
  // req_apart, req_event_*, req_race: accesses and events at the least distance, in both orders
  `COV(cov_near_access, Access & SinceA == SETTLE)
  `COV(cov_near_after_rx, Access & SinceRx == SETTLE)
  `COV(cov_near_after_tx, Access & SinceTx == SETTLE)
  `COV(cov_near_after_pin, Access & SincePin == SETTLE)
  `COV(cov_near_rx, RxDone & SinceA == SETTLE)
  `COV(cov_near_pin, PinEvent & SinceA == SETTLE)
  `COV(cov_load_alone, TxLoad & AloneQ & SinceA < SETTLE)
  `COV(cov_load_next, TxLoad & ~AloneQ & rules.TxCount > 1)
  // req_dep_late: THRE with its delay, and without it after two bytes
  `COV(cov_delay, rules.TxDelay & StillTx & SinceA == SETTLE)
  `COV(cov_had_two, TxLoad & rules.TxCount == 1 & rules.HadTwo)
  // req_dep_mode: the four trigger levels, each with its interrupt
  `COV(cov_level_1,  Read & A == 2 & Dout == 8'hC4 & rules.TriggerSelect == 0)
  `COV(cov_level_4,  Read & A == 2 & Dout == 8'hC4 & rules.TriggerSelect == 1)
  `COV(cov_level_8,  Read & A == 2 & Dout == 8'hC4 & rules.TriggerSelect == 2)
  `COV(cov_level_14, Read & A == 2 & Dout == 8'hC4 & rules.TriggerSelect == 3)
  `COV(cov_below,    Read & A == 2 & Dout == 8'hC1 & InFifo & rules.IER[0])
  // req_dep_pair: an error is read and cleared, and two errors come with a good character between them
  `COV(cov_parity,  Read & A == 5 & Dout[2])
  `COV(cov_framing, Read & A == 5 & Dout[3] & ~Dout[4])
  `COV(cov_break,   Read & A == 5 & Dout[4])
  `COV(cov_error_cleared, SawErrorQ & Read & A == 5 & Dout[4:2] == 0)
  `COV(cov_error_again, RxDone & ~WrongQ & WasWrongQ & dut.receiver.rf_data_in[2:0] != 0)
  `COV(cov_line_intr, Read & A == 2 & Dout == 8'hC6)
  // req_dep_ier: the THRE interrupt comes when it is enabled, and a read of IIR ends it
  `COV(cov_thre_enable, Write & A == 1 & ~rules.Dlab & Din[1] & ~rules.IER[1] & rules.Thre)
  `COV(cov_ier_same, Write & A == 1 & ~rules.Dlab & Din[1] & rules.IER[1])
  `COV(cov_thre, Read & A == 2 & Dout == 8'hC2)
  `COV(cov_thre_cleared, SawThreQ & Read & A == 2 & Dout[3:0] != 2 & rules.IER[1] & rules.Thre)
  // req_dep_ri: the other modem inputs
  `COV(cov_modem, Read & A == 2 & Dout == 8'hC0)
  `COV(cov_delta, Read & A == 6 & Dout[0] & Dout[1] & Dout[3])
  `COV(cov_delta_cleared, SawDeltaQ & Read & A == 6 & Dout[3:0] == 0)
  // req_case_a, req_case_b: the excluded case is reached, and everything beside it
  `COV(cov_case_a, CaseAQ & SinceA >= SETTLE & StillRx & ~rules.IER[0])
  `COV(cov_case_b, CaseBQ & SinceA >= SETTLE & StillRx)
  `COV(cov_timeout, Read & A == 2 & Dout == 8'hCC)
  `COV(cov_timeout_cleared, SawTimeoutQ & Read & A == 2 & Dout == 8'hC1 & InFifo & rules.IER[0])
  `COV(cov_timeout_restart, RxDone & InFifo & ~rules.RxTimeout & rules.IER[0] & rules.Quiet > rules.FourTimes - 10'd100)
  `COV(cov_enable_after_timeout, SetIer0 & InFifo & rules.RxTimeout & ~CaseA & ~CaseB & ~HereAQ & ~HereBQ)
  `COV(cov_enable_after_case_a, SetIer0 & WasAQ & ~HereAQ & InFifo)
  `COV(cov_enable_late_case_a, SetIer0 & HereAQ & ~CaseA & InFifo & rules.RxTimeout)
  `COV(cov_char_in_timeout, RxDone & InFifo & rules.RxTimeout & rules.IER[0])
  `COV(cov_enable_after_case_b, SetIer0 & WasBQ & ~HereBQ & InFifo)
  `COV(cov_disable_in_case_b, CaseBQ & Write & A == 1 & ~rules.Dlab & rules.IER[0] & ~Din[0])
