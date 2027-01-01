// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// The receiver of OpenCores uart16550, by itself, and uart_receiver_rules.sv, on the same line with the same baud pulses, in every format
// The line comes from a sender whose edges may come early or late.  Each character has one result on both sides, and it is what was sent.
// Times are baud pulses since the line fell for the start bit, and the pulses need not be regular.  The limits, which both designs accept:
//   the edge before bit k comes after 16 k - 6 to 16 k + 6 pulses, and the next start bit after at least 16 k - 4, where k is the number of bits with one stop bit;
//   after a stop bit of 0 the line rests for one character: there the rules, as the data sheet, take the 0 for a start bit ("will try to resynchronize"), and OpenCores waits for a 1;
//   a character with a stop bit of 0 has another bit that is 1;  a break is at least as long as a word with all its stop bits;  a false start bit has at most 8 pulses
`include "macros_line.svh"
module uart_oc_receive #(parameter TOL = 6, NEXT = 4, LONGER = 0, FALSE = 8) (
  input logic clk, AnyBegin, AnyMove, AnySet, AnyPulse, AnyWrong, input logic [1:0] AnyKind, input logic [7:0] AnyData);
  typedef enum logic [1:0] {GOOD, STOP0, BREAK, GLITCH} kind_t;
  logic       reset = 1'b1, Started = 1'b0, Live, Pulse;
  logic [5:0] Lcr = 6'h03;
  assign Live  = Started & ~reset;
  assign Pulse = AnyPulse & Live;
`include "covers_line.svh"

  // The sender
  logic        SendQ, WrongQ, Line, Begin, Set, Move, Leave, Rested, May, Must, Parity;
  kind_t       KindQ;
  logic [3:0]  IndexQ, Bits, Last;
  logic [7:0]  CharQ, Data, TimeQ, RestQ, Time, Rest, Word, Edge;     // TimeQ: pulses since the start bit began.  RestQ: pulses since the line is back at 1
  logic [15:0] Frame;
  assign Bits   = 4'd5 + 4'(Lcr[1:0]);
  assign Last   = Bits + 4'(Lcr[3]) + 4'd1;
  assign Data   = CharQ & 8'hff >> (3'd3 - Lcr[1:0]);
  assign Parity = (Lcr[5] ? ~Lcr[4] : ^Data ^ ~Lcr[4]) ^ WrongQ;
  always_comb begin
    Frame = {8'd0, Data} << 1;
    if (Lcr[3]) Frame[4'(Bits + 1)] = Parity;
    Frame[Last] = KindQ == GOOD;
    if (KindQ inside {BREAK, GLITCH}) Frame = '0;
  end
  assign Line = ~SendQ | Frame[IndexQ];
  assign Time = TimeQ + 8'(Pulse & ~&TimeQ);
  assign Rest = RestQ + 8'(Pulse & ~&RestQ);
  assign Word = {Last, 4'd0} + (Lcr[2] ? Lcr[1:0] == 0 ? 8'd24 : 8'd32 : 8'd16);
  assign Edge = {IndexQ + 4'd1, 4'd0};
  always_comb case (KindQ)
    BREAK:   {May, Must} = {Time >= Word + LONGER, 1'b0};
    GLITCH:  {May, Must} = {1'b1, Time >= FALSE};
    default: {May, Must} = {Time >= Edge - TOL, Time >= Edge + TOL};
  endcase
  always_comb case (KindQ)
    GOOD:    Rested = Time >= {Last + 4'd1, 4'd0} - NEXT;
    STOP0:   Rested = Rest >= {Last + 4'd1, 4'd0};
    BREAK:   Rested = Rest >= 1;
    GLITCH:  Rested = Time >= 12;
  endcase
  assign Move  = Live & SendQ & May & (AnyMove | Must);
  assign Leave = KindQ inside {BREAK, GLITCH} | IndexQ + 4'd1 == Last + 4'(KindQ == STOP0);
  assign Begin = Live & ~SendQ & Rested & AnyBegin;
  assign Set   = Live & ~SendQ & Rested & AnySet & ~Begin;                     // the format changes only when the line rests
  always_ff @(posedge clk) begin
    Started <= 1; reset <= ~Started;
    if (~Live) begin {SendQ, WrongQ, IndexQ, CharQ} <= '0; TimeQ <= '1; RestQ <= '1; KindQ <= GLITCH; end
    else begin
      {TimeQ, RestQ} <= {Time, SendQ ? 8'd0 : Rest};
      if (Begin) begin
        {SendQ, IndexQ, TimeQ, CharQ, WrongQ} <= {1'b1, 4'd0, 8'd0, AnyData, AnyWrong & Lcr[3]};
        KindQ <= kind_t'(AnyKind == STOP0 & (AnyData & 8'hff >> (3'd3 - Lcr[1:0])) == 0 ? GOOD : AnyKind);
      end else if (Move) begin if (Leave) SendQ <= 0; else IndexQ <= IndexQ + 4'd1; end
      else if (Set) begin Lcr <= AnyData[5:0]; KindQ <= GLITCH; TimeQ <= '1; end       // GLITCH: nothing more to receive
    end
  end

  // The two receivers
  logic        Push, Done, rBreak, rFraming, rParity, rOn, rWaiting;
  logic [7:0]  rData, rTime;
  logic [10:0] rGot;
  uart_receiver dut(.clk, .wb_rst_i(reset), .lcr({2'b00, Lcr}), .rf_pop(1'b0), .srx_pad_i(Line), .enable(Pulse), .counter_t(), .rf_count(), .rf_data_out(), .rf_error_bit(), .rf_overrun(),
    .rx_reset(1'b0), .lsr_mask(1'b0), .rstate(), .rf_push_pulse(Push));
  uart_receiver_rules rules(.clk, .reset(~Live), .Line, .Pulse, .Lcr, .Forget(1'b0), .Done, .Data(rData), .Break(rBreak), .Framing(rFraming), .Parity(rParity), .On(rOn), .Waiting(rWaiting), .Time(rTime), .Got(rGot));

  // Each character has one result, the same on both sides
  logic PushedQ, DoneQ, AgainQ;                            // AgainQ: the 0 in place of a stop bit has given the rules one more character
  always_ff @(posedge clk)
    if (~Live | Begin | Set) {PushedQ, DoneQ, AgainQ} <= '0;
    else {PushedQ, DoneQ, AgainQ} <= {PushedQ | Push, DoneQ | Done, AgainQ | Done & DoneQ};
  `WHEN if (Live) begin
    if (Push) m_oc:     assert (~PushedQ & KindQ != GLITCH & (KindQ == BREAK ? dut.rf_data_in[10:2] == 9'd1 : dut.rf_data_in == {Data, 1'b0, WrongQ, KindQ == STOP0}));
    if (Done & ~DoneQ) m_rules: assert (KindQ != GLITCH & rData == (KindQ == BREAK ? 8'd0 : Data) & rBreak == (KindQ == BREAK) & rFraming == (KindQ inside {STOP0, BREAK}) & (KindQ == BREAK | rParity == WrongQ));
    if (Done & DoneQ)  m_again: assert (KindQ == STOP0 & ~AgainQ & ~SendQ & rData == 8'hff >> (3'd3 - Lcr[1:0]) & ~rFraming);
    if ((Begin | Set) & KindQ != GLITCH) m_taken: assert ((PushedQ | Push) & (DoneQ | Done) & ~rOn);
    if (~SendQ & KindQ != GLITCH & RestQ >= 19) m_soon: assert (PushedQ & DoneQ);
  end
  kind_t AfterQ;  logic CloseQ;  logic [3:0] EarlyQ, LateQ;   // for the covers: the kind before, and edges at the limits
  always_ff @(posedge clk) begin
    if (Begin) {AfterQ, CloseQ, EarlyQ, LateQ} <= {KindQ, KindQ == GOOD & Time == {Last + 4'd1, 4'd0} - NEXT, 8'd0};
    if (Move & KindQ == GOOD & IndexQ < 4) begin if (Time == Edge - TOL) EarlyQ[IndexQ[1:0]] <= 1; if (Time == Edge + TOL) LateQ[IndexQ[1:0]] <= 1; end
  end
  for (genvar i = 0; i < 64; i++) begin : formats
    `COV(cov_good,    Push & KindQ == GOOD & ~WrongQ & Lcr == i)
  end
  `COV(cov_parity,  Push & KindQ == GOOD & WrongQ)
  `COV(cov_stop0,   Push & KindQ == STOP0 & ~WrongQ)
  `COV(cov_both,    Push & KindQ == STOP0 & WrongQ)
  `COV(cov_again,   Done & DoneQ)
  `COV(cov_after,   Push & KindQ == GOOD & AfterQ == STOP0)
  `COV(cov_break,   Push & KindQ == BREAK)
  `COV(cov_rise,    Push & KindQ == GOOD & AfterQ == BREAK)
  `COV(cov_false,   ~SendQ & KindQ == GLITCH & dut.rstate == 1 & dut.rcounter16 == 7)
  `COV(cov_next,    Push & KindQ == GOOD & CloseQ)
  `COV(cov_early,   Push & KindQ == GOOD & &EarlyQ)
  `COV(cov_late,    Push & KindQ == GOOD & &LateQ)
  `COV(cov_set,     Set & AnyData[5:0] != Lcr)
`ifndef SIMULATION
  `include "uart_oc_receive_inv.svh"
`endif
endmodule
