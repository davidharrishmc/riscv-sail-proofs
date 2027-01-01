// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Rules for the line of a 16550 transmitter, from chapter 8 of the PC16550D data sheet (June 1995).  They see only the writes, the baud pulses and the line.
// Each character that software writes comes out once and in order: a start bit, the data from bit 0, the parity bit if it is on, and the stop bits, each 16 baud pulses long, and nothing else comes out.
// The frame is that of uart_send.sv of Wally.  Two things are not in the data sheet: the first frame begins at most SOON pulses after the write or the last stop bit, and FIRST says
// whether a pulse in the first cycle of a start bit counts.  Software keeps the format while a character waits or is on the line, and writes no more characters than the FIFO holds
`include "macros_line.svh"
module uart_line_rules #(parameter SOON = 3, FIRST = 1, REPEAT = 0) (
  input  logic       clk, reset,
  input  logic       Push, Pick,                           // a character is written.  Pick: watch this one
  input  logic [7:0] Char,
  input  logic [5:0] Lcr,                                  // bits 5:0 of the line control register
  input  logic       Pulse, Line,
  output logic       Quiet, Room                           // no character waits or is on the line; one more has room
);
  typedef enum logic [1:0] {NONE, WAITS, ON, SENT} place_t;
  place_t      PlaceQ;                                     // where the watched character is
  logic [7:0]  Byte;
  logic [4:0]  PendingQ;                                   // characters that are not on the line yet
  logic [4:0]  AheadQ;                                     // those before the watched one
  logic        OnQ, Begin, End, Mine;
  logic [3:0]  Bit, Count, DataBits, Last;
  logic [2:0]  WaitQ;                                      // pulses in which a character waits and the line is free
  logic        Parity, Expect;
  assign DataBits = 4'd5 + 4'(Lcr[1:0]);
  always_comb begin
    Parity = 1'b0;
    for (int i = 0; i < 8; i++) if (i < DataBits) Parity = Parity ^ Byte[i];
    if (~Lcr[4]) Parity = ~Parity;                         // "an odd number of logic 1s is transmitted in the data word bits and Parity bit"
    if (Lcr[5])  Parity = ~Lcr[4];                         // stick parity
    Expect = 1'b1;
    if (Bit == 0)                          Expect = 1'b0;
    else if (Bit <= DataBits)              Expect = Byte[3'(Bit - 1)];
    else if (Lcr[3] & Bit == DataBits + 1) Expect = Parity;
  end
  // "one Stop bit", or "one and a half" with 5 bits, or two: Last is the last bit, and a half bit has 8 pulses
  assign Last  = DataBits + 4'(Lcr[3]) + 4'd1 + 4'(Lcr[2]);
  assign End   = OnQ & Pulse & Bit == Last & Count == (Lcr[2] & Lcr[1:0] == 0 ? 4'd7 : 4'd15);
  assign Begin = ~OnQ & ~Line;
  assign Mine  = PlaceQ == ON;
  assign Quiet = PendingQ == 0 & ~OnQ;
  assign Room  = PendingQ < 16;
  always_ff @(posedge clk)
    if (reset) begin {OnQ, PendingQ, AheadQ, WaitQ, Bit, Count} <= '0; PlaceQ <= NONE; end
    else begin
      PendingQ <= PendingQ + 5'(Push) - 5'(Begin);
      if (Begin)    begin OnQ <= 1; Bit <= 0; Count <= 4'(FIRST & Pulse); end
      else if (End) OnQ <= 0;
      else if (OnQ & Pulse) {Bit, Count} <= {Bit, Count} + 8'd1;
      WaitQ <= Begin | PendingQ == 0 | OnQ ? 3'd0 : WaitQ + 3'(Pulse & ~&WaitQ);
      if (PlaceQ == NONE & Push & Pick) begin PlaceQ <= WAITS; AheadQ <= PendingQ - 5'(Begin); Byte <= Char; end
      else if (PlaceQ == WAITS & Begin) begin if (AheadQ == 0) PlaceQ <= ON; else AheadQ <= AheadQ - 5'd1; end
      else if (Mine & End) PlaceQ <= REPEAT ? NONE : SENT;
    end
  `WHEN if (~reset) begin
    if (Begin) m_written: assert (PendingQ != 0);          // nothing but what was written
    if (Mine)  m_frame:   assert (Line == Expect);
    m_soon:    assert (WaitQ <= SOON);
  end
endmodule
