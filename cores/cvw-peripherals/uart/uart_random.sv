// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Our rules for the registers of the UART (uart_rules.sv, without changes) on the registers and the serial side of the OpenCores UART 16550, in simulation.
// The register port of uart_regs takes one access in a cycle; the Wishbone side is not here.  The pads of this core are active high: the inverters of the pins are here.
// Software and the other end of the line are random.  Conditions: the FIFOs are on (this core has no 16450 mode), and the format, loopback and the divisor change only while both
// lines are idle.  No access comes within some cycles of a serial event, so that a different latency is not taken for a difference.
// A status bit or the interrupt counts as different only if it stays different for LIMIT cycles.
// Options for the known differences, see README.md: K_TERI, K_LOOPMODEM, K_LSR7, K_MCR, K_DLAB, and NO_* to leave something out of the random software
`ifdef NO_STOP2
  `define FORMATS 8'hfb
`else
  `define FORMATS 8'hff
`endif
`ifdef RDA_ONLY
  `define IERS 8'h01
`else
  `define IERS 8'h0f
`endif
module uart_random #(parameter EPISODES = 400, LENGTH = 60000, DIVMIN = 1, FORMATS = `FORMATS, IERS = `IERS) (input logic clk);
  // software
  logic        reset = 1, Started = 0, Read = 0, Write = 0;
  logic [2:0]  A = 0;
  logic [7:0]  Din = 0, Dout, Dut;
  int          Episode = 0, Cycle = 0, Gap = 0, Step = 0, Kind, Speed = 0, Chars = 0, Sent = 0, Checks = 0;
  logic [15:0] Div = 1;
  logic [3:0]  Pins = '1;                                  // CTSb, DSRb, RIb, DCDb
  // the core
  logic        stx, srx, rts, dtr, int_o;
  // its events
  logic        RxDone, TxLoad, TxBusy, LastStop, LastStopQ, TxLastStop, Pulse;
  logic [7:0]  TxNext;
  logic [3:0]  Modem;
  logic        RTSb, DTRb, OUT1b, OUT2b, INTR;
  logic [7:0]  cLsr, cMsr;                                 // the registers of the core
  logic [3:0]  cIir, cModem;
  logic [10:0] cData;                                      // the character of RxDone: break, framing, parity, data
  logic        cRxIdle, cPush, cSerial, cSoon, cMark;      // the receiver is idle; a byte is on the way to the FIFO; the line of the transmitter; an event comes soon, or comes now
  logic        ReadR, ReadQ = 0;                           // the read as the rules see it: in the cycle of its answer
  logic [2:0]  AR, AQ = 0;
  always_ff @(posedge clk) {ReadQ, AQ} <= {Read, A};
`ifdef OBI
  // PULP obi_uart: the answer of a read comes one cycle after the request
  assign ReadR = ReadQ;
  assign AR    = ReadQ ? AQ : A;
  obi_uart_pkg::obi_uart_req_t req;
  obi_uart_pkg::obi_uart_rsp_t rsp;
  always_comb begin req = '0; req.req = Read | Write; req.a.addr = {27'b0, A, 2'b00}; req.a.we = Write; req.a.be = 4'h1; req.a.wdata = {24'b0, Din}; end
  logic        rtsn, dtrn;
  obi_uart dut(.clk_i(clk), .rst_ni(~reset), .obi_req_i(req), .obi_rsp_o(rsp), .irq_o(int_o), .irq_no(), .rxd_i(srx), .txd_o(stx), .cts_ni(Pins[3]), .dsr_ni(Pins[2]), .ri_ni(Pins[1]), .cd_ni(Pins[0]),
               .rts_no(rtsn), .dtr_no(dtrn), .out1_no(), .out2_no());
  assign {rts, dtr} = ~{rtsn, dtrn};
  assign Dut      = rsp.r.rdata[7:0];
  assign cLsr     = dut.i_uart_register.reg_q.LSR;
  assign cMsr     = dut.i_uart_register.reg_q.MSR;
  assign cIir     = dut.reg_write.isr[3:0];
  assign cModem   = {dut.i_uart_modem.sync_cts_n_d, dut.i_uart_modem.sync_dsr_n_d, dut.i_uart_modem.sync_ri_n_d, dut.i_uart_modem.sync_cd_n_d};
  assign cData    = {dut.i_uart_rx.break_interrupt, dut.i_uart_rx.framing_err_q, dut.i_uart_rx.parity_err_q, dut.i_uart_rx.rsr_q};
  assign cRxIdle  = dut.i_uart_rx.state_q == obi_uart_pkg::RXIDLE;
  assign cPush    = dut.i_uart_tx.thr_full_q;
  assign cSerial  = dut.txd;
  assign RxDone   = dut.i_uart_rx.write_init;
  assign TxLoad   = dut.i_uart_tx.fifo_pop;
  assign TxBusy   = dut.i_uart_tx.state_q != obi_uart_pkg::TXIDLE;
  assign Pulse    = dut.oversample_rate_edge;
  assign LastStop = dut.i_uart_tx.state_q inside {obi_uart_pkg::TXSTOP1, obi_uart_pkg::TXSTOP2};
  assign cMark    = 0;
  assign cSoon    = dut.i_uart_rx.state_q == obi_uart_pkg::RXSTOP | RxDone | TxLoad | TxLastStop | LastStop | ~TxBusy & (rules.TxCount != 0 | cPush) |
                    rules.RxCount != 0 & dut.i_uart_rx.timeout_count_q + 1 >= dut.i_uart_rx.timeout_level & ~rules.RxTimeout | Since < 8;
`else
  assign {ReadR, AR} = {Read, A};
  uart_regs dut(.clk, .wb_rst_i(reset), .wb_addr_i(A), .wb_dat_i(Din), .wb_dat_o(Dut), .wb_we_i(Write), .wb_re_i(Read), .modem_inputs(~Pins), .stx_pad_o(stx), .srx_pad_i(srx),
                .rts_pad_o(rts), .dtr_pad_o(dtr), .int_o);
  assign RxDone   = dut.receiver.rf_push_pulse;
  assign cLsr     = dut.lsr;
  assign cMsr     = dut.msr;
  assign cIir     = dut.iir;
  // loopback: CTS to RTS, DSR to DTR, RI to OUT 1, DCD to OUT 2
  assign cModem   = rules.MCR[4] ? ~{rules.MCR[1], rules.MCR[0], rules.MCR[2], rules.MCR[3]} : Pins;
  assign cData    = {dut.receiver.rf_data_in[2], dut.receiver.rf_data_in[0], dut.receiver.rf_data_in[1], dut.receiver.rf_data_in[10:3]};
  assign cRxIdle  = dut.receiver.rstate == 0;
  assign cPush    = dut.tf_push;
  assign cSerial  = dut.serial_out;
  assign cMark    = dut.block_cnt == 1 | dut.receiver.counter_t == 1;
  assign cSoon    = dut.receiver.rstate inside {3, 9, 10} | RxDone | TxLoad | TxLastStop | dut.transmitter.tstate inside {4, 5} | dut.transmitter.tstate == 0 & (rules.TxCount != 0 | dut.tf_push) |
                    dut.block_cnt inside {[1:4]} | dut.receiver.counter_t inside {[1:4]} & rules.RxCount != 0 | dut.transmitter.tstate inside {2, 3} & dut.transmitter.counter inside {[0:3]} | Since < 8;
  assign TxLoad   = dut.transmitter.tf_pop;
  assign TxBusy   = dut.transmitter.tstate != 0;
  assign Pulse    = dut.enable;
  assign LastStop = dut.transmitter.tstate == 4 & (~rules.LCR[2] | (rules.LCR[1:0] == 0 ? 1'b1 : dut.transmitter.counter inside {[1:13]}));   // the last stop bit; that of one and a half begins with it
`endif
  assign TxLastStop = LastStop & ~LastStopQ;
  always_ff @(posedge clk) LastStopQ <= LastStop;
  assign Modem = cModem;
  uart_rules rules(.clk, .reset(reset | ~Started), .Read(ReadR), .Write, .A(AR), .Din, .Dout, .RxDone, .RxData(cData[7:0]),
    .RxError(cData[10:8]), .Pulse, .TxLoad, .TxBusy, .TxLastStop, .TxNext,
    .CTSb(Modem[3]), .DSRb(Modem[2]), .RIb(Modem[1]), .DCDb(Modem[0]), .RTSb, .DTRb, .OUT1b, .OUT2b, .INTR, .RXRDYb(), .TXRDYb());

  // the other end of the line: characters with the format of the LCR, some with an error
  int          RxGap = 200, RxTime = 0, RxBits = 0;
  logic [11:0] RxFrame = '1;
  logic        Wrong = 0, RxOn = 0, WrongParity, WrongStop, MakeBreak, LineIdle, TxIdle, Idle, Parity;
  logic [7:0]  RxChar;
  logic [3:0]  Bits;
  assign Bits     = 4'd5 + 4'(rules.LCR[1:0]);
  assign srx      = RxOn ? RxFrame[RxTime / (16 * int'(Div))] : 1'b1;
  // what was sent, and what comes: the characters in order
  logic [10:0] Expected [$];                               // break, framing, parity, data
  int          Settle = 0;
  assign LineIdle = ~RxOn & cRxIdle & Expected.size() == 0;
  assign TxIdle   = rules.TxCount == 0 & ~TxBusy & ~cPush;
  assign Idle     = LineIdle & TxIdle & Settle > 400;
  always_ff @(posedge clk) begin
    Settle <= reset | ~(LineIdle & TxIdle) ? 0 : Settle + 1;
    if (reset) begin RxOn <= 0; RxGap <= 3000; RxTime <= 0; Expected = {}; end
    else if (RxOn) begin
      if (RxTime == 16 * int'(Div) * RxBits - 1) begin RxOn <= 0; RxGap <= (WrongStop | MakeBreak ? 32 * int'(Div) : 0) + ($urandom_range(2) == 0 ? 0 : $urandom_range(3) == 0 ? $urandom_range(16000) : $urandom_range(300)); end
      RxTime <= RxTime + 1;
    end else if (Hold | rules.LCR[7]) RxGap <= RxGap < 100 ? 100 : RxGap;   // software wants the lines idle
    else if (RxGap != 0) RxGap <= RxGap - 1;
    else if (~rules.MCR[4] & ~(Read | Write) & Step == 6 & Gap0
`ifdef NO_OVERRUN
             & rules.RxCount < 14
`endif
             ) begin
      WrongParity = $urandom_range(15) == 0 & rules.LCR[3]; WrongStop = $urandom_range(20) == 0; MakeBreak = 0;
`ifndef NO_BREAK
      if ($urandom_range(30) == 0) MakeBreak = 1;
`endif
`ifdef NO_PAIR                                             // no two characters with an error in a row
      if (Wrong) {WrongParity, WrongStop, MakeBreak} = 0;
      Wrong <= WrongParity | WrongStop | MakeBreak;
`endif
`ifdef NO_FRAMING
      WrongStop = 0;
`endif
      RxChar = 8'($urandom) & 8'(9'h1FF >> (9 - Bits));
      if (WrongStop & RxChar == 0) RxChar = 1;
      Parity = ^RxChar ^ ~rules.LCR[4]; if (rules.LCR[5]) Parity = ~rules.LCR[4];
      Parity = Parity ^ WrongParity;
      RxFrame = '1; RxFrame[0] = 0;
      for (int i = 0; i < 8; i++) if (i < Bits) RxFrame[i+1] = RxChar[i];
      if (rules.LCR[3]) RxFrame[Bits+1] = Parity;
      if (WrongStop) RxFrame[Bits+1+4'(rules.LCR[3])] = 0;
      if (MakeBreak) RxFrame = 0;
      RxBits <= int'(Bits) + 2 + int'(rules.LCR[3]) + int'(rules.LCR[2]) + (MakeBreak ? 1 : 0) > 12 ? 12 : int'(Bits) + 2 + int'(rules.LCR[3]) + int'(rules.LCR[2]) + (MakeBreak ? 1 : 0);
      Expected.push_back(MakeBreak ? 11'h400 : {1'b0, WrongStop, WrongParity, RxChar});
      RxOn <= 1; RxTime <= 0; Chars <= Chars + 1;
    end
  end
  logic Gap0;                                              // the format has been set some time ago
  int   Ready = 0;
  always_ff @(posedge clk) Ready <= reset | Step < 6 ? 0 : Ready + 1;
  assign Gap0 = Ready > 100;
  // in loopback the characters of the transmitter come
  // the line of the transmitter, decoded from the pin alone (in loopback from serial_out, which the receiver gets)
  logic        Line, TxOn = 0;
  int          TxTime = 0;
  logic [7:0]  Loaded [$];                                 // characters that were loaded
  logic [7:0]  Now;
  int          TxLen;
  logic        TxBit;
  assign Line = rules.MCR[4] ? cSerial : stx;
  always_comb begin
    TxBit = 1;
    if (TxTime / (16 * int'(Div)) == 0) TxBit = 0;
    else if (TxTime / (16 * int'(Div)) <= int'(Bits)) TxBit = Now[3'(TxTime / (16 * int'(Div)) - 1)];
    else if (rules.LCR[3] & TxTime / (16 * int'(Div)) == int'(Bits) + 1) begin
      TxBit = ^(Now & 8'(9'h1FF >> (9 - Bits))) ^ ~rules.LCR[4]; if (rules.LCR[5]) TxBit = ~rules.LCR[4];
    end
    TxLen = 16 * int'(Div) * (int'(Bits) + 2 + int'(rules.LCR[3])) + (~rules.LCR[2] ? 0 : rules.LCR[1:0] == 0 ? 8 : 16) * int'(Div);
  end

  logic DelayQ = 0;
  always_ff @(posedge clk) DelayQ <= rules.TxDelay;
  // differences
  int          Limit;
  assign Limit = 6 * int'(Div) + 12;
  localparam   N = 18;
  logic [N-1:0] Bad;
  int          Age [N];
  string       Names [N] = '{"LSR0 data ready", "LSR1 overrun", "LSR2 parity", "LSR3 framing", "LSR4 break", "LSR5 THRE", "LSR6 TEMT", "LSR7 error in FIFO",
                             "MSR0 delta CTS", "MSR1 delta DSR", "MSR2 TERI", "MSR3 delta DCD", "MSR7:4 inputs", "IIR", "interrupt pin", "RTS DTR pins", "line of the transmitter", "line of the receiver"};
  logic [7:0]  rLsr, rMsr;
  logic [3:0]  Delta;
  assign rLsr = {rules.FifoError, rules.TemtQ, rules.ThreQ, rules.Line, rules.Overrun, rules.RxCount != 0};
  // IIR of the rules.  A difference in the line or modem status would show here again, so Id is that of the rules with the status as the core has it
  logic [3:0]  Id;
  always_comb begin
    Delta = rules.Delta;
    Bad = 0;
    Bad[7:0] = cLsr ^ rLsr;
    // rLsr has {break, framing, parity} in bits 4:2, as the data sheet
    Bad[11:8] = cMsr[3:0] ^ Delta;
    Bad[12] = cMsr[7:4] != {~Modem[0], ~Modem[1], ~Modem[2], ~Modem[3]};
    Bad[13] = cIir != rules.Id;
    Bad[14] = int_o != rules.INTR;
    Bad[15] = {~rts, ~dtr} != {RTSb, DTRb};
    Bad[16] = 0; Bad[17] = 0;
`ifdef K_TERI
    Bad[10] = 0;
`endif
`ifdef K_LSR7
    Bad[7] = 0;
`endif
`ifdef K_THRE                                              // THRE and TEMT are not compared
    Bad[6:5] = 0;
`endif
`ifdef K_LINEPE                                            // the error bits are not compared
    Bad[4:2] = 0; Bad[7] = 0;
`endif
`ifdef K_TRIGGER                                           // the trigger level is reached one character later
    if (rules.RxCount == 5'(rules.Trigger)) Bad[14:13] = 0;
`endif
`ifdef K_EARLY                                             // the timeout comes 3 bit times, 48 pulses, too early, counted in whole bits
    if (rules.Quiet < rules.FourTimes & rules.Quiet + 10'd66 >= rules.FourTimes) Bad[14:13] = 0;
`endif
`ifdef K_RESTART                                           // a new character ends a timeout interrupt that has occurred
    if (CaseBQ) Bad[14:13] = 0;
`endif
`ifdef K_NODELAY                                           // the core has no delay of THRE
    if (rules.TxDelay | DelayQ) {Bad[14:13], Bad[6:5]} = 0;
`endif
`ifdef K_LOOPMODEM
    if (rules.MCR[4]) {Bad[15], Bad[11:8]} = 0;
`endif
`ifdef K_MODEMINT
    if (cIir[3:1] == 0 & rules.Id[3:1] == 0) Bad[14:13] = 0;
`endif
  end
  // reads of the status are compared with what the rules answer, if the last event is long ago
  localparam KnownLsr7 =
`ifdef K_LSR7
    1;
`else
    0;
`endif
  localparam KnownLoop =
`ifdef K_LOOPMODEM
    1;
`else
    0;
`endif
  localparam KnownLine =
`ifdef K_LINEPE
    1;
`else
    0;
`endif
  localparam KnownTrigger =
`ifdef K_TRIGGER
    1;
`else
    0;
`endif
  localparam KnownEarly =
`ifdef K_EARLY
    1;
`else
    0;
`endif
  localparam KnownRestart =
`ifdef K_RESTART
    1;
`else
    0;
`endif
  localparam KnownScr =
`ifdef K_SCR
    4;                                                     // the scratch register reads 0
`else
    0;
`endif
  logic Settling;                                          // the divisor has not been set
  assign Settling = reset | Step < 6;
  int Show = -1;
  initial if (!$value$plusargs("show=%d", Show)) Show = -1;
  task automatic diff(input string what, input logic [31:0] core, input logic [31:0] ours);
    $display("DIFF %s%s: core %h rules %h | cycle %0d div %0d lcr %h mcr %h ier %h iir %h/%h lsr %h/%h msr %h/%h rx %0d tx %0d", what, RaceQ ? " after a read in the cycle of a character" : "", core, ours, Cycle, Div, rules.LCR, rules.MCR, rules.IER, cIir, rules.Id, cLsr, rLsr, cMsr, {~Modem[0], ~Modem[1], ~Modem[2], ~Modem[3], rules.Delta}, rules.RxCount, rules.TxCount);
  endtask
  always_ff @(posedge clk) begin
    for (int i = 0; i < N; i++) begin
      Age[i] <= Settling | ~Bad[i] ? 0 : Age[i] + 1;
      if (Age[i] == Limit) diff(Names[i], i < 8 ? cLsr : i < 13 ? cMsr : i == 13 ? cIir : int_o, i < 8 ? rLsr : i < 13 ? rules.Delta : i == 13 ? rules.Id : rules.INTR);
    end
    if (~Settling & ReadR) begin
      Checks <= Checks + 1;
      if (AR inside {2, 5, 6} & Since > Limit & Quiet > Limit & Dut != Dout & ~(AR == 5 & (Dut ^ Dout) == 8'h80 & KnownLsr7) & ~(AR == 5 & KnownLine) & ~(AR == 2 & KnownEarly & rules.Quiet < rules.FourTimes & rules.Quiet + 10'd66 >= rules.FourTimes) & ~(AR == 2 & KnownRestart & CaseBQ) & ~(AR == 2 & KnownTrigger & rules.RxCount == 5'(rules.Trigger)) & ~(AR == 6 & rules.MCR[4] & KnownLoop)) diff($sformatf("read %0d%s", AR, rules.Dlab ? " with DLAB" : ""), Dut, Dout);
`ifdef K_MCR
      if (AR != 4)
`endif
      if (AR inside {1, 3, 4, 7 - KnownScr} | AR == 0 & (rules.Dlab | rules.RxCount != 0)) if (Dut != Dout) diff($sformatf("read %0d%s", AR, rules.Dlab ? " with DLAB" : ""), Dut, Dout);
    end
    // the characters that come: the value, the errors and the order, as sent
    if (~reset & RxDone & ~rules.MCR[4]) begin
      if (Expected.size() == 0) diff("character that was not sent", cData, 0);
      else begin
        // with a framing error or a break the data sheet fixes no more than the error itself;  our rules give a break also the framing error
        if (Expected[0][10]) begin if (~cData[10]) diff("break not seen", cData, Expected[0]); end
        else if ((cData ^ Expected[0])
`ifdef K_STALEPE                                           // without parity the error bit keeps that of an earlier character
          & {2'b11, rules.LCR[3], 8'hff}
`endif
          ) diff("received character", cData, Expected[0]);
`ifndef K_BREAKFE
        if (Expected[0][10] & ~cData[9]) diff("break without framing error", cData, Expected[0]);
`endif
        void'(Expected.pop_front());
      end
    end
    // the characters that go
    if (reset) begin TxOn <= 0; Loaded = {}; end
    else begin
      if (TxLoad) begin Loaded.push_back(TxNext); Sent <= Sent + 1; end
      if (TxOn) begin
        if (TxTime % (16 * int'(Div)) == 8 * int'(Div) & Line != TxBit & ~rules.LCR[6]) diff("line of the transmitter", TxTime, {TxBit, Now});
        TxTime <= TxTime + 1;
        if (TxTime == TxLen - 4 * int'(Div)) TxOn <= 0;    // the length of the stop bits, less a quarter of a bit
      end else if (~Line & ~rules.LCR[6]) begin
        if (Loaded.size() == 0) diff("line without a character", 0, 0);
        else begin Now <= Loaded.pop_front(); TxOn <= 1; TxTime <= 1; end
      end
    end
  end

  // The FIFO timeout where 16550 designs differ: "designs differ" in README.md.
  // CaseA: 4 character times passed while IER0 = 0, and another character came.  No timeout interrupt occurred since the last read of the FIFO.
  // CaseB: a timeout interrupt had occurred, and another character came.  Both end with a read of the FIFO, or when 4 character times have passed after the last character
  // They matter only if software then sets IER0.  EXCLUDE_A, EXCLUDE_B: software does not
  logic       CaseA, CaseB, CaseAQ = 0, CaseBQ = 0, OccurredQ = 0, InFifo;
  logic [9:0] SinceChar = 0;
  int         SetA = 0, SetB = 0;                          // how often software sets IER0 then, or would without the exclusion
  assign InFifo = rules.FifoMode & rules.RxCount != 0;
  assign CaseA  = CaseAQ | RxDone & InFifo & rules.RxTimeout & ~rules.IER[0] & ~OccurredQ;
  assign CaseB  = CaseBQ | RxDone & InFifo & rules.RxTimeout & OccurredQ;
  always_ff @(posedge clk) begin
    SinceChar <= RxDone ? 0 : SinceChar + 10'(Pulse & ~&SinceChar);
    OccurredQ <= ~reset & InFifo & ~rules.Pop & ~rules.ClearRx & (OccurredQ | rules.RxTimeout & rules.IER[0]);
    CaseAQ    <= ~reset & InFifo & ~rules.Pop & ~rules.ClearRx & CaseA & (RxDone | SinceChar < rules.FourTimes);
    CaseBQ    <= ~reset & InFifo & ~rules.Pop & ~rules.ClearRx & CaseB & (RxDone | SinceChar < rules.FourTimes);
  end

  // random software
  logic Hold = 0, Soon;
  logic RaceQ = 0;                                         // this has happened in this episode
  int   Races = 0;
  int   Since = 0, Quiet = 0;                              // cycles since the last serial event, and the last access
  always_ff @(posedge clk) Quiet <= Read | Write ? 0 : Quiet + 1;
  assign Soon = cSoon;
  always_ff @(posedge clk) begin
    Cycle <= Cycle + 1; Started <= 1; reset <= Cycle < 3; Read <= 0; Write <= 0;
    Since <= RxDone | TxLoad | TxLastStop | cMark ? 0 : Since + 1;
    Gap <= Gap == 0 ? 0 : Gap - 1;
    if (Cycle == 0) begin Speed <= $urandom_range(2); Hold <= 0; Step <= 0; Pins <= '1; end
`ifndef NO_MODEM
    else if (Ready > 100 & ~Soon & ~rules.LCR[7] & Gap > 20 & Quiet > 8 & ~(Read | Write) & $urandom_range(3000) == 0) Pins[
`ifdef NO_RI
      $urandom_range(2) == 0 ? 0 : $urandom_range(3, 2)
`else
      $urandom_range(3)
`endif
      ] ^= 1;
`endif
    if (Cycle > 6 & Gap == 0 & ~reset) begin
      Gap <= 8 + (Speed == 0 ? $urandom_range(40) : Speed == 1 ? $urandom_range(400) : $urandom_range(4000));
      if (Step < 6) begin
        Write <= 1; Step <= Step + 1; Gap <= 8;
        case (Step)
          0: begin A <= 2; Din <= {2'($urandom), 6'd1}; end
          1: begin A <= 3; Din <= 8'h83; end
          2: begin A <= 1; Din <= 0; end
          3: begin A <= 0; Div = 16'($urandom_range(4, DIVMIN)); Din <= 8'(Div); end
          4: begin A <= 3; Din <= {3'b000, 5'($urandom)} & FORMATS; end
          5: begin A <= 1; Din <= 8'($urandom_range(15)) & IERS; end
        endcase
      end else if (Hold & rules.LCR[7]) begin                // the divisor latches, and what else is read while DLAB is 1
        Kind = $urandom_range(5); A <= 1; Gap <= 60;
        if      (Kind == 0) begin Write <= 1; Din <= 0; end
        else if (Kind == 1) Read <= 1;
        else if (Kind == 2) begin Read <= 1; A <= 0; end
        else if (Kind == 3) begin Read <= 1; A <= 7; end
`ifndef NO_DLABREAD
        else if (Kind == 4) begin Read <= 1; A <= $urandom_range(1) == 0 ? 2 : $urandom_range(6, 5); end
`endif
        else begin Write <= 1; A <= 3; Din <= {1'b0, rules.LCR[6:0]}; Hold <= 0; end
      end else if (Hold & Idle & $urandom_range(1) == 0) begin Write <= 1; A <= 3; Din <= {1'b1, rules.LCR[6:0]}; Gap <= 60;
      end else if (Hold) begin
        if (Idle) begin Hold <= 0; Write <= 1;
          if ($urandom_range(1) == 0 & rules.RxCount == 0) begin A <= 3; Din <= {2'b00, 6'($urandom)} & FORMATS; end
`ifndef NO_LOOP
          else begin A <= 4; Din <= {3'b000, 1'($urandom_range(2) == 0), 4'($urandom)};
`ifdef NO_LOOPMODEM
            Din[3:0] <= 0;
`endif
          end
`else
          else begin A <= 4; Din <= {4'b0000, 4'($urandom)}; end
`endif
        end else Gap <= 1;
      end else if (Soon) Gap <= 1;
      else begin
        Kind = $urandom_range(99); A <= 0;
        if      (Kind < 25) begin if (rules.TxCount < 15
`ifdef NO_LATE
          & ~(rules.TxCount == 0 & rules.TxDelay)          // no byte while the delay of THRE runs
`endif
          ) begin Write <= 1; Din <= 8'($urandom); end end
        else if (Kind < 50) begin if (rules.RxCount != 0) Read <= 1; end
        else if (Kind < 62) begin Read <= 1; A <= 5; end
        else if (Kind < 74
`ifdef K_NODELAY
          & ~rules.TxDelay
`endif
          ) begin Read <= 1; A <= 2; end
        else if (Kind < 80) begin Read <= 1; A <= 6; end
        else if (Kind < 88) begin Write <= 1; A <= 1; Din = 8'($urandom_range(15)) & IERS;
          if (Din[0] & ~rules.IER[0]) begin
            SetA <= SetA + int'(CaseA); SetB <= SetB + int'(CaseB);
`ifdef EXCLUDE_A
            if (CaseA) Din[0] = 0;
`endif
`ifdef EXCLUDE_B
            if (CaseB) Din[0] = 0;
`endif
          end
`ifdef NO_IER
          if (rules.IER[1] & rules.Squash) Din[1] = 0;    // the THRE interrupt is not enabled again while it is enabled
`endif
        end
        else if (Kind < 92) begin Write <= 1; A <= 2; Din <= {
`ifdef NO_TRIGGER
          rules.RxCount != 0 ? rules.TriggerSelect :       // the trigger level changes only while the FIFO is empty
`endif
          2'($urandom), 3'b000,
`ifndef NO_CLEAR
          2'($urandom_range(7) == 0 ? $urandom_range(3) : 0)
`else
          2'b00
`endif
          , 1'b1}; end
        else if (Kind < 96) begin Read <= 1; A <= 3'($urandom); if (1'($urandom)) A <= 4; end
        else if (Kind < 98) begin Write <= 1; A <= 7; Din <= 8'($urandom); end
        else if (Kind < 99) begin Write <= 1; A <= 4; Din <= {3'b000, rules.MCR[4], 4'($urandom)};
`ifdef NO_LOOPMODEM
          if (rules.MCR[4]) Din[3:0] <= 0;
`endif
        end
        else if ($urandom_range(3) == 0) Hold <= 1;
      end
    end
`ifndef OBI
    // a character arrives in the cycle in which the core takes the last one out of its FIFO.  The core then loses the interrupt, and keeps the error bits of the old character, see README.md
    if (reset) RaceQ <= 0;
    else if (dut.receiver.rf_pop & dut.receiver.rf_push_pulse) begin RaceQ <= 1; if (~RaceQ) Races <= Races + 1; end
`endif
    if (Cycle == LENGTH) begin
      Cycle <= 0; reset <= 1; Read <= 0; Write <= 0; Episode <= Episode + 1;
      $display("episode %0d", Episode + 1);
      if (Episode + 1 == EPISODES) begin $display("characters to the core %0d, from it %0d, reads %0d; IER0 set in case A %0d, in case B %0d; episodes with a read in the cycle of a character %0d", Chars, Sent, Checks, SetA, SetB, Races); $finish; end
    end
    if (Episode == Show & ~reset & (Read | Write | RxDone | TxLoad | TxLastStop))
      $display("%6d %s %0d %h -> %h | %s%s%s | iir %h/%h lsr %h/%h msr %h/%h int %b/%b rx %0d tx %0d delay %0d timeout %0d ier %h fcr %h", Cycle, Write ? "W" : Read ? "R" : "-", A, Din, Dut, RxDone ? "rxdone " : "", TxLoad ? "txload " : "", TxLastStop ? "laststop " : "",
        cIir, rules.Id, cLsr, rLsr, cMsr, rules.Delta, int_o, rules.INTR, rules.RxCount, rules.TxCount, rules.TxDelay, rules.Quiet, rules.IER, rules.TriggerSelect);
  end
endmodule
