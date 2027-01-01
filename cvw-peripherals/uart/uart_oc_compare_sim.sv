// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// uart_oc_compare.sv with random software and a random line that keep its conditions: they do not exclude everything, and its covers are reached.
// The simulator checks the assumptions, the theorem and the helper invariants in every cycle
module uart_oc_compare_sim #(parameter EPISODES = 200, LENGTH = 60000) (input logic clk);
  logic       AnyRead = 0, AnyWrite = 0, srx = 1;
  logic [2:0] AnyA = 0;
  logic [7:0] AnyDin = 0;
  logic [3:0] AnyPins = '1;
  uart_oc_compare c(.*);
  int         Step = 0, Gap = 20, Kind, Accesses = 0, Chars = 0, Errors = 0, Timeouts = 0, CasesA = 0, CasesB = 0, Thres = 0, Modems = 0, LineErrors = 0, RxGap = 2000, RxTime = 0, RxBits = 0, PinGap = 3000, Div = 1, Cycle = 0;
  logic       RxOn = 0, Wrong = 0, Force = 0, Quiet = 0, Soon, Clear, CaseQ = 0, CaseBQ = 0;
  logic [11:0] Frame = '1;
  logic [7:0] Char, Format = 8'h1b;
  logic [3:0] Bits;
  logic       Burst = 0, Fill = 0;                         // many writes; no reads, so that the receive FIFO fills
  int         Again = 0, Near, Fault, NewDiv = 1;           // Again: steps of a new format and divisor, when all is at rest
  logic       AtRest;
  assign AtRest = c.rules.TxCount == 0 & ~c.TxBusy & ~c.InFifo & c.dut.block_cnt == 0 & c.rules.TemtQ & ~RxOn & c.dut.receiver.rstate == 0 & srx;
  assign Bits = 4'd5 + 4'(c.Lcr[1:0]);
  // an event may come within the next cycles
  assign Soon = c.dut.receiver.rstate == 10 | c.dut.receiver.rstate == 4 & c.dut.receiver.rcounter16 < 12 | c.dut.receiver.rstate inside {3, 9} | c.dut.receiver.rf_push | c.RxDone | AnyRead | AnyWrite | c.dut.transmitter.tstate inside {4, 5} | c.dut.transmitter.tstate == 0 & (c.rules.TxCount != 0) | c.dut.block_cnt inside {[1:12]} |
                c.dut.receiver.counter_t inside {[1:12]} & c.InFifo | c.dut.transmitter.tstate inside {1, 2, 3} & c.dut.transmitter.counter inside {[0:12]} & c.dut.transmitter.bit_counter == 0 |
                c.dut.receiver.rstate == 2 & c.dut.receiver.rbit_counter == 0 & 1'b0;
  assign Clear = c.SinceA >= 4 & c.SinceRx >= 4 & c.SinceTx >= 4 & c.SincePin >= 4 & ~c.RxEvent & ~c.TxEvent & ~c.PinEvent & ~c.TimeWindow & ~c.ThreWindow & ~Soon;
  always_ff @(posedge clk) begin
    Cycle <= Cycle + 1; AnyRead <= 0; AnyWrite <= 0; Gap <= Gap == 0 ? 0 : Gap - 1;
    if (Cycle == EPISODES * LENGTH) begin
      $display("accesses %0d, characters %0d with an error %0d; reads with a timeout %0d, THRE %0d, modem %0d, line status %0d; case A %0d, case B %0d", Accesses, Chars, Errors, Timeouts, Thres, Modems, LineErrors, CasesA, CasesB); $finish;
    end
    if (Cycle % 4000 == 0) Quiet <= $urandom_range(1) == 0 | Fill;                          // long times without a read
    if (Cycle % 16000 == 0) begin Burst <= $urandom_range(3) == 0; Fill <= $urandom_range(5) == 0; end
    if (Cycle > 4 & Gap == 0 & ~AnyRead & ~AnyWrite & Clear) begin
      Gap <= 8; Accesses <= Accesses + 1; AnyDin <= 8'($urandom);
      if (Step < 6) begin
        AnyWrite <= 1; Step <= Step + 1;
        case (Step)
          0: begin AnyA <= 2; AnyDin <= 8'h41; end      1: begin AnyA <= 3; AnyDin <= 8'h83; end      2: begin AnyA <= 1; AnyDin <= 0; end
          3: begin AnyA <= 0; AnyDin <= 8'(Div); end    4: begin AnyA <= 3; AnyDin <= Format; end     5: begin AnyA <= 1; AnyDin <= 8'h07; end
        endcase
      end else if (Again != 0) begin                        // 1: wait for rest; then DLAB = 1, reads, the new divisor and format
        if (Again == 1 & c.InFifo) begin AnyRead <= 1; AnyA <= 0; end
        else if (Again > 1 | AtRest) begin
          Again <= Again == 9 ? 0 : Again + 1; AnyRead <= Again inside {2, 3, 4, 5}; AnyWrite <= Again inside {1, 6, 7, 8, 9};
          case (Again)
            1: begin AnyA <= 3; AnyDin <= {2'b10, Format[5:0]}; end   2: AnyA <= 0;   3: AnyA <= 1;   4: AnyA <= 3;   5: AnyA <= 7;
            6: begin AnyA <= 0; NewDiv = $urandom_range(3, 1); AnyDin <= 8'(NewDiv); end
            7: begin AnyA <= 1; AnyDin <= 0; end
            8: begin AnyA <= 3; Format = {3'b000, 5'($urandom)}; AnyDin <= Format; end
            9: begin AnyA <= 7; Div <= NewDiv; end
          endcase
        end
      end else if (Force) begin AnyWrite <= 1; AnyA <= 0; Force <= 0;
      end else begin
        Gap <= Burst | $urandom_range(3) == 0 ? $urandom_range(8, 4) : 8 + (Quiet ? $urandom_range(3000) : $urandom_range(200)); Kind = Burst & $urandom_range(3) != 0 ? 0 : $urandom_range(99);
        if ($urandom_range(300) == 0) Again <= 1; AnyA <= 7;
        if      (Kind < 25) begin if (c.rules.TxCount == 0 & ~c.TxBusy & c.rules.TemtQ | c.rules.TxCount > 1 & c.rules.TxCount < 16) begin AnyWrite <= 1; AnyA <= 0; end
                            else if (c.rules.TxCount == 0 & c.dut.transmitter.tstate == 2 & c.dut.transmitter.bit_counter > 2) begin AnyWrite <= 1; AnyA <= 0; Force <= 1; Gap <= 7; end end
        else if (Kind < 50) begin if (c.InFifo & ~Quiet) begin AnyRead <= 1; AnyA <= 0; end end
        else if (Kind < 52) begin AnyRead <= 1; AnyA <= $urandom_range(1) == 0 ? 1 : 3; end
        else if (Kind < 60) begin AnyRead <= 1; AnyA <= 5; end
        else if (Kind < 72) begin AnyRead <= 1; AnyA <= 2; end
        else if (Kind < 78) begin AnyRead <= 1; AnyA <= 6; end
        else if (Kind < 88) begin AnyWrite <= 1; AnyA <= 1; AnyDin[7:4] <= 0; AnyDin[1] <= 1'($urandom) & ~(c.rules.IER[1] & c.rules.Squash);
          if ((c.CaseA | c.CaseB) & ~c.rules.IER[0]) AnyDin[0] <= 0; end
        else if (Kind < 92) begin AnyWrite <= 1; AnyA <= 2; AnyDin <= {c.InFifo ? c.rules.TriggerSelect : 2'($urandom), 6'd1}; end
        else if (Kind < 95) begin AnyWrite <= 1; AnyA <= 4; AnyDin <= {4'b0, 4'($urandom)}; end
        else if (Kind < 98) AnyWrite <= 1;
        else AnyRead <= 1;
      end
    end
    // the modem pins
    PinGap <= PinGap == 0 & c.SinceA inside {[3:7]} & Gap > 3 ? $urandom_range(5000) : PinGap == 0 ? 0 : PinGap - 1;
    if (PinGap == 0 & Step == 6 & c.SinceA == 3'($urandom_range(7, 3)) & Gap > 3 & ~AnyRead & ~AnyWrite) case ($urandom_range(2)) 0: AnyPins[3] <= ~AnyPins[3]; 1: AnyPins[2] <= ~AnyPins[2]; 2: AnyPins[0] <= ~AnyPins[0]; endcase
    // the line
    if (RxOn) begin
      srx <= Frame[RxTime / (16 * Div)]; RxTime <= RxTime + 1;
      if (RxTime == 16 * Div * RxBits - 1) begin RxOn <= 0; RxGap <= $urandom_range(3) == 0 ? $urandom_range(4000) : $urandom_range(300); end
    end else if (RxGap != 0) RxGap <= RxGap - 1;
    else if (Step == 6 & c.Ready & Again == 0 & c.rules.RxCount < 16) begin
      Char = 8'($urandom) & 8'(9'h1FF >> (9 - Bits));
      Frame = '1; Frame[0] = 0;
      for (int i = 0; i < 8; i++) if (i < Bits) Frame[i+1] = Char[i];
      Wrong = ~Wrong & $urandom_range(5) == 0; Fault = $urandom_range(2);                    // parity, stop bit or break
      if (Wrong & Fault == 0 & ~c.Lcr[3]) Fault = 1;
      if (c.Lcr[3]) Frame[Bits+1] = ^Char ^ ~c.Lcr[4] ^ (Wrong & Fault == 0);
      if (Wrong & Fault == 1) Frame[Bits + 1 + 32'(c.Lcr[3])] = 0;
      if (Wrong & Fault == 2) Frame = 12'hFFF << (32'(Bits) + 2 + 32'(c.Lcr[3]));
      RxBits <= int'(Bits) + 3 + int'(c.Lcr[3]); RxTime <= 0; RxOn <= 1; Chars <= Chars + 1; Errors <= Errors + int'(Wrong);
    end
    if ($test$plusargs("why") & c.Started & ~c.reset & c.SinceA < 5 & (c.RxDone | c.dut.counter_t == 0 & ~c.EndedQ | c.rules.RxTimeout & ~c.OverQ | c.PinEvent))
      $display("%0d: rxdone %b ended %b over %b pin %b since %0d rxcount %0d rstate %0d counter_t %0d quiet %0d A %0d", Cycle, c.RxDone, c.dut.counter_t == 0 & ~c.EndedQ, c.rules.RxTimeout & ~c.OverQ, c.PinEvent, c.SinceA, c.rules.RxCount, c.dut.receiver.rstate, c.dut.counter_t, c.rules.Quiet, c.A);
    if ($test$plusargs("why")) for (int i = 0; i < 16; i++) if (i >= c.rxn & c.dut.receiver.fifo_rx.fifo[4'(c.rxb + i)] != 0) $display("%0d: unclean %0d: count %0d bottom %0d top %0d flags %b push %b pop %b", Cycle, i, c.rxn, c.rxb, c.dut.receiver.fifo_rx.top, c.dut.receiver.fifo_rx.fifo[4'(c.rxb + i)], c.RxDone, c.dut.rf_pop);
    CaseQ <= c.CaseAQ; CaseBQ <= c.CaseBQ; CasesA <= CasesA + int'(c.CaseAQ & ~CaseQ); CasesB <= CasesB + int'(c.CaseBQ & ~CaseBQ);
    if (c.Read & c.A == 2) begin Timeouts <= Timeouts + int'(c.Dout == 8'hCC); Thres <= Thres + int'(c.Dout == 8'hC2); Modems <= Modems + int'(c.Dout == 8'hC0); LineErrors <= LineErrors + int'(c.Dout == 8'hC6); end
  end
endmodule
