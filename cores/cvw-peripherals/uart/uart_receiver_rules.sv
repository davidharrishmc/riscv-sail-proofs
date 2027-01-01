///////////////////////////////////////////
// uart_receiver_rules.sv
//
// Purpose: Rules for the receiver of the UART, written from chapter 8 of the PC16550D data sheet (June 1995)
//
// A component of the CORE-V-WALLY configurable RISC-V project.
// https://github.com/openhwfoundation/cvw
//
// Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
//
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
////////////////////////////////////////////////////////////////////////////////////////////////

// The quotations are from that data sheet; what it does not say and the rules take from the RTL is marked "own".  The rules hold for every
// waveform of the line, not only for that of a proper sender: they say at which baud pulse the line is sampled, and what the samples mean.

module uart_receiver_rules (
  input  logic       clk, reset,
  input  logic       Line,                                 // as the receiver sees it
  input  logic       Pulse,                                // one of the 16 baud pulses of a bit
  input  logic [5:0] Lcr,
  input  logic       Forget,                               // the character on the way has lost its meaning (see uart_receive.sv)
  output logic       Done,                                 // a character has been received
  output logic [7:0] Data,
  output logic       Break, Framing, Parity,
  output logic       On, Waiting,                          // a character is on the way, or the line has to return to 1 after a break
  output logic [7:0] Time,                                 // baud pulses since the start bit was seen: the bit, and one of its 16 pulses
  output logic [10:0] Got                                  // the sample of each bit
);
  logic [3:0] Bits, Last;                                  // Last: the bit after the data and the parity, the stop bit
  assign Bits = 4'd5 + 4'(Lcr[1:0]);
  assign Last = Bits + 4'(Lcr[3]) + 1;                     // "The Receiver checks the first Stop-bit only, regardless of the number of Stop bits selected"

  logic Odd, Low;
  always_comb begin
    for (int i = 0; i < 8; i++) Data[i] = i < Bits & Got[i+1];   // "Bit 0 is the first bit serially transmitted or received".  Own: 0 above
    Odd = ~Lcr[4];
    for (int i = 0; i < 8; i++) Odd = Odd ^ Data[i];
    if (Lcr[5]) Odd = ~Lcr[4];                             // "stick parity": the parity bit "is transmitted and checked as a logic 0" if bit 4 is 1, else as a 1
    Parity  = Lcr[3] & Got[Bits+1] != Odd;                 // "the received data character does not have the correct even or odd parity"
    Framing = ~Got[Last];                                  // "whenever the Stop bit following the last data bit or parity bit is detected as a logic 0 bit"
    // "whenever the received data input is held in the Spacing (logic 0) state for longer than a full word transmission time".  Own: the samples are 0
    Low = 1'b1;
    for (int i = 0; i < 11; i++) if (i <= Last & Got[i]) Low = 1'b0;
    Break = Low;
  end

  always_ff @(posedge clk) begin
    Done <= 1'b0;
    if (reset | Forget) {On, Waiting} <= 2'b00;
    // "When break occurs only one zero character is loaded into the FIFO.  The next character transfer is enabled after SIN goes to the marking state"
    else if ((Done | Waiting) & Break) Waiting <= ~Line;
    // "The UART will try to resynchronize after a framing error.  To do this it assumes that the framing error was due to the next start bit, so it
    // samples this 'start' bit twice and then takes in the 'data'".  Own: the second sample is one pulse and one cycle after the first
    else if (Done & Framing & ~Line) begin On <= 1'b1; Time <= 8'd10; Got[0] <= 1'b0; end
    else if (Done) ;                                       // own: a start bit is not seen in this cycle
    else if (~On) begin
      if (~Line) begin On <= 1'b1; Time <= 0; end          // own: the pulses count from the next cycle on
    end else if (Pulse) begin
      Time <= Time + 1;
      if (Time[3:0] == 8) Got[Time[7:4]] <= Line;          // own: the 9th pulse is the middle of a bit
      if (Time == 8 & Line) On <= 1'b0;                    // features: "False start bit detection"
      if (Time == {Last, 4'd9}) {On, Done} <= 2'b01;       // own: one pulse after the last sample
    end
  end
endmodule
