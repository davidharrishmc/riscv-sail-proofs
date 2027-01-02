// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Comparison with OpenCores uart16550: the rules of the registers of the UART (uart_rules.sv, the same file as for Wally) hold for this core in every run, under the conditions req_* below.
// The register port takes one access in a cycle; wb_check.sv shows what the Wishbone side does with it.  The two serial state machines run as they are, and the line does anything.
// The core answers some cycles later than the rules.  So the comparison is made when nothing has happened for SETTLE cycles, and accesses do not come closer than that to an event.
module uart_oc_compare #(parameter SETTLE = 5) (input logic clk, input logic AnyRead, AnyWrite, input logic [2:0] AnyA, input logic [7:0] AnyDin, input logic [3:0] AnyPins, input logic srx);
  logic        reset = 1, Started = 0, Read, Write, Access, AccessQ = 0;
  logic [2:0]  A;
  logic [7:0]  Din, DinQ = 0, Dout, Dut, TxNext;
  logic [3:0]  Pins = '1;                                  // CTSb, DSRb, RIb, DCDb
  logic        stx, rts, dtr, int_o, RTSb, DTRb, INTR;
  always_ff @(posedge clk) begin {reset, Started} <= 2'b01; Pins <= AnyPins; DinQ <= Din; AccessQ <= Access; end
  assign Read  = AnyRead & ~AnyWrite & ~reset;
  assign Write = AnyWrite & ~reset;
  assign A     = AnyA;
  assign Din   = AccessQ ? DinQ : AnyDin;                  // the data stays for a second cycle: thm_stable of wb_check.sv
  assign Access = Read | Write;
  uart_regs dut(.clk, .wb_rst_i(reset), .wb_addr_i(A), .wb_dat_i(Din), .wb_dat_o(Dut), .wb_we_i(Write), .wb_re_i(Read), .modem_inputs(~Pins), .stx_pad_o(stx), .srx_pad_i(srx),
                .rts_pad_o(rts), .dtr_pad_o(dtr), .int_o);
  // the serial events, as in uart_random.sv
  logic        RxDone, TxLoad, TxBusy, LastStop, LastStopQ = 0, TxLastStop, Pulse;
  logic [7:0]  Lcr;
  assign Lcr        = dut.lcr;
  assign RxDone     = dut.receiver.rf_push_pulse;
  assign TxLoad     = dut.transmitter.tf_pop;
  assign TxBusy     = dut.transmitter.tstate != 0;
  assign Pulse      = dut.enable;
  assign LastStop   = dut.transmitter.tstate == 4 & (~Lcr[2] | (Lcr[1:0] == 0 ? 1'b1 : dut.transmitter.counter inside {[1:13]}));
  assign TxLastStop = LastStop & ~LastStopQ;
  always_ff @(posedge clk) LastStopQ <= LastStop & ~reset;
  uart_rules rules(.clk, .reset, .Read, .Write, .A, .Din, .Dout, .RxDone, .RxData(dut.receiver.rf_data_in[10:3]), .RxError({dut.receiver.rf_data_in[2], dut.receiver.rf_data_in[0], dut.receiver.rf_data_in[1]}),
    .Pulse, .TxLoad, .TxBusy, .TxLastStop, .TxNext, .CTSb(Pins[3]), .DSRb(Pins[2]), .RIb(Pins[1]), .DCDb(Pins[0]), .RTSb, .DTRb, .OUT1b(), .OUT2b(), .INTR, .RXRDYb(), .TXRDYb());

  ///////////////////////////////////////////
  // Events, and the times in which the core and the rules may differ
  ///////////////////////////////////////////
  logic        BlockQ = 0, BusyQ = 0, EndedQ = 0, OverQ = 0, RxEvent, TxEvent, PinEvent, TimeWindow, ThreWindow, InFifo;
  logic        CaseA, CaseB, CaseAQ = 0, CaseBQ = 0, OccurredQ = 0, Leave;
  logic [3:0]  PinsQ = '1;
  logic [2:0]  SinceA = '1, SinceRx = '1, SinceTx = '1, SincePin = '1;       // cycles since the last access and the last events, up to 7
  assign InFifo     = rules.RxCount != 0;
  assign RxEvent    = RxDone | EndedQ != (dut.counter_t == 0) | OverQ != rules.RxTimeout;
  assign TxEvent    = TxLoad | TxLastStop | BusyQ != TxBusy | BlockQ != (dut.block_cnt != 0);
  assign PinEvent   = Pins != PinsQ;
  assign TimeWindow = InFifo & (dut.counter_t == 0) != rules.RxTimeout & ~CaseAQ & ~CaseBQ;            // the timeout comes up to one baud pulse earlier in the core
  assign ThreWindow = rules.TxCount == 0 & (dut.block_cnt != 0) != rules.TxDelay;  // the core ends the delay of THRE by a counter, some baud pulses from the last stop bit
  function automatic logic [2:0] up(logic clear, logic [2:0] n); up = clear ? 3'd0 : n + 3'(~&n); endfunction
  always_ff @(posedge clk) begin
    {BlockQ, BusyQ, EndedQ, OverQ, PinsQ} <= reset ? {4'b0, 4'hf} : {dut.block_cnt != 0, TxBusy, dut.counter_t == 0, rules.RxTimeout, Pins};
    SinceA <= up(reset | Access, SinceA); SinceRx <= up(reset | RxEvent, SinceRx); SinceTx <= up(reset | TxEvent, SinceTx); SincePin <= up(reset | PinEvent, SincePin);
  end

  ///////////////////////////////////////////
  // The FIFO timeout where 16550 designs differ, see README.md, as in uart_random.sv
  ///////////////////////////////////////////
  logic [9:0]  SinceChar = 0;
  assign CaseA = CaseAQ | RxDone & InFifo & rules.RxTimeout & ~rules.IER[0] & ~OccurredQ;
  assign CaseB = CaseBQ | RxDone & InFifo & rules.RxTimeout & OccurredQ;
  assign Leave = reset | ~InFifo | rules.Pop | rules.ClearRx;
  always_ff @(posedge clk) begin
    SinceChar <= RxDone ? 0 : SinceChar + 10'(Pulse & ~&SinceChar);
    OccurredQ <= ~Leave & (OccurredQ | rules.RxTimeout & rules.IER[0]);
    CaseAQ    <= ~Leave & CaseA & (RxDone | dut.counter_t != 0);
    CaseBQ    <= ~Leave & CaseB & (RxDone | dut.counter_t != 0);
  end

  ///////////////////////////////////////////
  // Conditions.  Each req_dep_* stands for one departure of the core
  ///////////////////////////////////////////
  logic        Ready, WrongQ = 0, AloneQ = 0;              // Alone: the byte in the FIFO was written while nothing was being sent
  logic [3:0]  SetQ = 0;                                   // software has written FCR, LCR, DLL, DLM
  assign Ready = &SetQ & ~rules.Dlab;
  always_ff @(posedge clk) begin
    SetQ   <= reset ? 0 : SetQ | {4{Write}} & {A == 2, A == 3, A == 0 & rules.Dlab, A == 1 & rules.Dlab};
    WrongQ <= ~reset & (RxDone ? dut.receiver.rf_data_in[2:0] != 0 : WrongQ);
    AloneQ <= ~reset & (rules.WriteTHR ? rules.TxCount == 0 & ~TxBusy & rules.TemtQ : AloneQ & ~TxLoad);
  end
  always_comb if (Started & ~reset) begin
    // the order of the initialization, and accesses that the data sheet does not define
    if (Access & ~&SetQ)  req_setup: assume (Write & (A == 2 | A == 3 | A inside {0, 1} & rules.Dlab));
    if (RxDone)           req_ready: assume (Ready);
    if (Write)            req_test:  assume (~(A inside {5, 6}));                                         // "for test" in the data sheet
    if (rules.ReadRBR)    req_empty: assume (InFifo);
    if (rules.WriteTHR)   req_full:  assume (rules.TxCount != 16);
    if (Write & A == 3)   req_format: assume (rules.TxCount == 0 & ~TxBusy & ~InFifo & dut.block_cnt == 0);
    if (RxDone)           req_overrun: assume (rules.RxCount != 16);
    // the distance of accesses from events
    if (Access) req_apart: assume (SinceA >= SETTLE & SinceRx >= SETTLE & SinceTx >= SETTLE & SincePin >= SETTLE & ~RxEvent & ~TxEvent & ~PinEvent & ~TimeWindow & ~ThreWindow);
    // no event comes soon after an access, other than those that the access itself brings
    if (RxDone | dut.counter_t == 0 & ~EndedQ | rules.RxTimeout & ~OverQ | PinEvent) req_event_rx: assume (SinceA >= SETTLE);
    if (TxLastStop | BusyQ & ~TxBusy | BlockQ & dut.block_cnt == 0 | TxLoad & ~AloneQ) req_event_tx: assume (SinceA >= SETTLE);
    if (RxDone) req_race: assume (SinceRx >= SETTLE & ~TimeWindow & EndedQ == (dut.counter_t == 0) & OverQ == rules.RxTimeout);
    // the departures
    if (Write & A == 2)   req_dep_mode: assume (Din[0] & Din[2:1] == 0 & (Din[7:6] == rules.TriggerSelect | ~InFifo));     // no 16450 mode; interrupts stay after a clear or a higher trigger level
    if (Read & A == 4)    req_dep_mcr: assume (0);                                                       // reads 0
    if (Write & A == 4)   req_dep_loop: assume (~Din[4]);
    if (Read & rules.Dlab) req_dep_dlab: assume (~(A inside {2, 5, 6}));                                  // with DLAB = 1 such a read clears nothing
    if (RxDone & WrongQ)  req_dep_pair: assume (dut.receiver.rf_data_in[2:0] == 0);                       // the second of two errors in a row is lost
    if (Write & A == 1 & ~rules.Dlab & Din[1]) req_dep_ier: assume (~(rules.IER[1] & rules.Squash));
    if (PinEvent)         req_dep_ri: assume (Pins[1] == PinsQ[1]);                                       // TERI comes at both edges
    if (TxLoad & rules.TxCount == 1 & ~rules.HadTwo) req_dep_late: assume (AloneQ);                       // no delay of THRE for a byte written while another one was being sent
    // the case where designs differ, and nothing wider
`ifndef NO_EXCLUDE_A
    if (CaseA & Write & A == 1 & ~rules.Dlab & ~rules.IER[0]) req_case_a: assume (~Din[0]);
`endif
`ifndef NO_EXCLUDE_B
    if (CaseB & Write & A == 1 & ~rules.Dlab & ~rules.IER[0]) req_case_b: assume (~Din[0]);
`endif
  end

  ///////////////////////////////////////////
  // What is compared
  ///////////////////////////////////////////
  logic        Still, StillRx, StillTx, StillPin;
  logic [7:0]  rLsr;
  assign rLsr     = {1'b0, rules.TemtQ, rules.ThreQ, rules.Line, rules.Overrun, InFifo};
  assign StillRx  = SinceA >= SETTLE - 1 & SinceRx >= SETTLE - 1 & ~RxEvent & ~TimeWindow;
  assign StillTx  = SinceA >= SETTLE - 1 & SinceTx >= SETTLE - 1 & ~TxEvent & ~ThreWindow;
  assign StillPin = SinceA >= SETTLE - 1 & SincePin >= SETTLE - 1 & ~PinEvent;
  logic        StillLsr;                                   // the timeout has no part in the line status
  logic [2:0]  SinceDone = 0;
  always_ff @(posedge clk) SinceDone <= up(reset | RxDone, SinceDone);
  assign StillLsr = SinceA >= SETTLE - 1 & SinceDone >= SETTLE - 1 & ~RxDone;
  assign Still    = StillRx & StillTx & StillPin;
  always_comb if (Started & ~reset & &SetQ) begin
    if (Read & ~(A == 5)) thm_read: assert (Dut == Dout);
    if (Read & A == 5)    thm_read_lsr: assert (Dut[6:0] == Dout[6:0]);     // departure: bit 7
    if (StillLsr) thm_lsr_rx: assert (dut.lsr[4:0] == rLsr[4:0]);
    if (StillTx)  thm_lsr_tx: assert (dut.lsr[6:5] == rLsr[6:5]);
    if (StillPin) thm_msr:    assert (dut.msr == {~Pins[0], ~Pins[1], ~Pins[2], ~Pins[3], rules.Delta});
    if (Still & ~Write) thm_id:     assert (dut.iir == rules.Id);
    if (Still)    thm_intr:   assert (int_o == INTR);
    thm_pins: assert ({~rts, ~dtr} == {RTSb, DTRb});
    if (TxLoad)   thm_next:   assert (rules.TxCount != 0 & {dut.transmitter.shift_out, dut.transmitter.bit_out} == TxNext);
  end

  ///////////////////////////////////////////
  // Helper invariants
  ///////////////////////////////////////////
  logic        PopQ = 0, PushQ = 0, FcrQ = 0;              // the core acts one cycle later
  logic [9:0]  Toc, Sum;
  logic [4:0]  rxn, txn;
  logic [3:0]  rxb, txb;
  logic        FreshQ = 1;                                 // the first cycle after the reset
  always_ff @(posedge clk) FreshQ <= reset;
  logic        WaitQ = 0;                                  // the byte that started block_cnt has not been loaded
  logic [9:0]  StopExtra, CharPulses, BlockValue, Rem, BlockMax, ToLast;     // in baud pulses.  Rem: until the stop bits begin.  ToLast: until the last one
  logic [2:0]  ts;
  assign ts         = dut.transmitter.tstate;
  assign StopExtra  = ~Lcr[2] ? 10'd0 : Lcr[1:0] == 0 ? 10'd8 : 10'd16;
  assign CharPulses = 10'd16 * (10'd6 + 10'(Lcr[1:0]) + 10'(Lcr[3]));         // without the stop bits
  assign BlockValue = CharPulses + StopExtra - 10'd1;
  assign Rem        = (dut.transmitter.counter == 0 ? 10'd16 : 10'(dut.transmitter.counter)) +
                      (ts == 1 ? 10'd16 * (10'(dut.transmitter.bit_counter) + 10'd1 + 10'(Lcr[3])) : ts == 2 ? 10'd16 * (10'(dut.transmitter.bit_counter) + 10'(Lcr[3])) : 10'd0);
  assign BlockMax   = ts inside {1, 2, 3} ? Rem + StopExtra - 10'd1 : ts != 4 ? 10'd0 : dut.transmitter.counter == 0 ? (StopExtra == 0 ? 10'd0 : StopExtra - 10'd1) :
                      dut.transmitter.counter > 15 ? 10'(dut.transmitter.counter) - 10'd15 : 10'd0;
  assign ToLast     = ts inside {1, 2, 3} ? Rem + (StopExtra == 16 ? 10'd16 : 10'd0) : StopExtra != 16 ? 10'd0 : dut.transmitter.counter == 0 ? 10'd17 : 10'(dut.transmitter.counter) - 10'd13;
  always_ff @(posedge clk) WaitQ <= ~reset & (rules.WriteTHR & dut.lsr5r | WaitQ & ~TxLoad);
  always_ff @(posedge clk) {PopQ, PushQ, FcrQ} <= reset ? 3'b0 : {rules.Pop, rules.WriteTHR, rules.WriteFCR};
  assign Toc = rules.FourTimes - 10'd1;
  assign Sum = dut.counter_t + (CaseAQ | CaseBQ ? SinceChar : rules.Quiet);
  assign {rxn, rxb} = {dut.receiver.fifo_rx.count, dut.receiver.fifo_rx.bottom};
  assign {txn, txb} = {dut.transmitter.fifo_tx.count, dut.transmitter.fifo_tx.bottom};
  always_comb if (Started & ~reset) begin
    // both end within 8 baud pulses: ThreWindow
    if (ThreWindow) thm_window: assert (rules.TxDelay ? ToLast <= 5 : dut.block_cnt <= 8);
    // the timeout: the core ends its wait at most one baud pulse before the rules: TimeWindow
    if (TimeWindow & ~PopQ & rxn == rules.RxCount) thm_time: assert (dut.counter_t == 0 & rules.Quiet >= Toc);
  end
`ifndef NO_INV                                             // without them, a simulation shows which rule fails
  always_comb if (Started & ~reset) begin
    inv_regs:   assert (dut.lcr == rules.LCR & dut.ier == rules.IER & dut.mcr == rules.MCR & ~dut.mcr[4] & dut.scratch == rules.SCR & (~SetQ[1] | dut.dl[7:0] == rules.DLL) & (~SetQ[0] | dut.dl[15:8] == rules.DLM));
    inv_mode:   assert (rules.FifoMode == SetQ[3] & ~rules.Overrun & (~SetQ[3] | dut.fcr == rules.TriggerSelect) & dut.rx_reset == 0 & dut.tx_reset == 0);
    inv_before: assert (&SetQ | rules.RxCount == 0 & rules.TxCount == 0 & ~TxBusy & rules.IER == 0 & ~rules.Squash & rules.Line == 0 & dut.lsr[4:2] == 0 & {dut.lsr2_d, dut.lsr3_d, dut.lsr4_d, dut.rls_int_pnd, dut.rda_int_pnd, dut.ti_int_pnd, dut.ms_int_pnd, dut.thre_int_pnd} == 0);
    inv_since:  assert ((~AccessQ | SinceA == 0) & (~PopQ & ~PushQ & ~FcrQ | AccessQ));
    // the FIFOs
    inv_rx:     assert (rxn == rules.RxCount + 5'(PopQ) & rxn <= 16 & dut.rf_pop == PopQ & dut.receiver.fifo_rx.top == 4'(rxb + rxn) & ~dut.receiver.fifo_rx.overrun & dut.lsr0r == (rxn != 0) & ~dut.lsr1r & ~dut.lsr1_d);
    inv_tx:     assert (rules.TxCount == txn + 5'(PushQ) & rules.TxCount <= 16 & dut.tf_push == PushQ & dut.transmitter.fifo_tx.top == 4'(txb + txn));
  end
  for (genvar i = 0; i < 16; i++) begin : entries
    always_comb if (Started & ~reset) begin
      if (i < rules.RxCount) inv_rx_data:  assert (dut.receiver.fifo_rx.rfifo.ram[4'(rxb + 4'(PopQ) + i)] == rules.Rx[i]);
      if (i < txn)           inv_tx_data:  assert (dut.transmitter.fifo_tx.tfifo.ram[4'(txb + i)] == rules.Tx[i]);
      if (i >= rxn)          inv_rx_clean: assert (dut.receiver.fifo_rx.fifo[4'(rxb + i)] == 0);
      // no two errors in a row: req_dep_pair
      if (i + 1 < rxn) inv_pair: assert (dut.receiver.fifo_rx.fifo[4'(rxb + i)] == 0 | dut.receiver.fifo_rx.fifo[4'(rxb + i + 1)] == 0);
      if (i + 1 == rxn) inv_pair_last: assert (dut.receiver.fifo_rx.fifo[4'(rxb + i)] == 0 | WrongQ);
      if (i != 0 & i < rules.RxCount) inv_rx_flags: assert ({dut.receiver.fifo_rx.fifo[4'(rxb + 4'(PopQ) + i)][2], dut.receiver.fifo_rx.fifo[4'(rxb + 4'(PopQ) + i)][0], dut.receiver.fifo_rx.fifo[4'(rxb + 4'(PopQ) + i)][1]} == rules.RxFlags[i]);
    end
  end
  always_comb if (Started & ~reset) begin
    if (PushQ) inv_push: assert (rules.Tx[4'(txn)] == Din);
    // the transmitter
    inv_state:  assert (dut.transmitter.tstate <= 5 & (dut.transmitter.tstate != 5 | txn != 0) & (~TxLoad | txn != 0 & dut.transmitter.tstate == 1 & dut.transmitter.counter == 0) &
                        (dut.transmitter.tstate inside {1, 2, 3} ? dut.transmitter.counter <= 15 : dut.transmitter.tstate == 4 ? dut.transmitter.counter <= 29 : dut.transmitter.counter == 0) &
                        (dut.transmitter.tstate != 1 | dut.transmitter.bit_counter == 3'd4 + 3'(Lcr[1:0])) & (dut.transmitter.tstate != 2 | dut.transmitter.bit_counter <= 3'd4 + 3'(Lcr[1:0])));
    if (TxLoad) inv_shift: assert ({dut.transmitter.shift_out, dut.transmitter.bit_out} == rules.Tx[0]);
    // the delay of THRE: a counter in the core, the last stop bit in the rules
    inv_block:  assert (dut.block_cnt <= BlockValue & (~WaitQ | rules.TxCount != 0) & (WaitQ | dut.block_cnt <= BlockMax));
    inv_delay:  assert (~rules.TxDelay | dut.transmitter.tstate inside {1, 2, 3, 4} & ~LastStopQ & 10'(dut.block_cnt) + 10'd3 >= BlockMax & ~WaitQ);
    if (AloneQ) inv_alone: assert (WaitQ & rules.TxCount != 0 & (TxLoad | dut.transmitter.tstate inside {0, 5}) & 10'(dut.block_cnt) + (TxLoad ? 10'd3 : ts == 5 ? 10'd2 : 10'd1) >= BlockValue);
    inv_lsr5:   assert (dut.lsr5r == (dut.lsr5_d & ~PushQ) & dut.lsr6r == (dut.lsr6_d & ~PushQ));
    inv_cause:  assert (~dut.thre_int_pnd | dut.lsr5r);
    if (WaitQ & rules.TxCount == 1) inv_one: assert (~rules.HadTwo);
    inv_squash: assert (~rules.Squash | rules.Thre & dut.lsr5r & dut.block_cnt == 0);
    // the modem status
    inv_pins:   assert (PinsQ == {rules.CTSbQ, rules.DSRbQ, rules.RIbQ, rules.DCDbQ} & dut.msr[7:4] == ~{PinsQ[0], PinsQ[1], PinsQ[2], PinsQ[3]} & (FreshQ | dut.delayed_modem_signals == ~dut.msr[7:4]));
    inv_delta:  assert (dut.msi_reset ? rules.Delta == 0 & SinceA <= 1 : dut.msr[3:0] == rules.Delta);
    // the interrupts that wait
    if (SinceA >= 3) inv_rise: assert ({dut.rls_int_pnd, dut.rda_int_pnd, dut.ti_int_pnd, dut.ms_int_pnd, dut.thre_int_pnd} == {dut.rls_int_d, dut.rda_int_d, CaseBQ ? rules.IER[0] : dut.ti_int_d, dut.ms_int_d, dut.thre_int_d & ~rules.Squash});
    if (StillLsr) inv_pend_lsr: assert ({dut.rls_int_pnd, dut.rda_int_pnd} == {rules.IER[2] & rules.Line != 0, rules.IER[0] & rules.RxCount >= 5'(rules.Trigger)});
    if (StillRx)  inv_pend_rx: assert (dut.ti_int_pnd == (rules.IER[0] & rules.RxTimeout));
    if (StillTx)  inv_pend_tx: assert (dut.thre_int_pnd == (rules.IER[1] & rules.Thre & ~rules.Squash));
    if (StillPin) inv_pend_pin: assert (dut.ms_int_pnd == (rules.IER[3] & rules.Delta != 0));
    // the timeout
    if (InFifo & ~PopQ & rxn == rules.RxCount) inv_quiet: assert (rules.RxTimeout & ~CaseAQ & ~CaseBQ ? dut.counter_t == 0 : Sum == Toc | Sum == Toc + 10'd1);
    inv_case:   assert (~(CaseAQ | CaseBQ) | InFifo & rules.RxTimeout);
    if (InFifo) inv_range: assert (dut.counter_t <= Toc & (~(CaseAQ | CaseBQ) | SinceChar <= rules.FourTimes));
    if (CaseAQ) inv_case_a: assert (~rules.IER[0]);
    if (InFifo) inv_over: assert (rules.Quiet <= rules.FourTimes);
  end
`endif

`ifndef COVERS
  always_comb if (Started & ~reset) begin
    cov_case_a:  cover (CaseAQ & SinceA >= SETTLE & StillRx & ~rules.IER[0]);
    cov_timeout: cover (Read & A == 2 & Dout == 8'hCC);
    cov_error:   cover (Read & A == 5 & Dout[3]);
    cov_thre:    cover (Read & A == 2 & Dout[3:0] == 2);
    cov_eight:   cover (Read & A == 2 & Dout[3:0] == 4 & rules.TriggerSelect == 1);
  end
`else
  `include "uart_oc_covers.svh"
`endif
endmodule
