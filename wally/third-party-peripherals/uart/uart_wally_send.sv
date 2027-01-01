// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// The transmitter of Wally's UART, in the whole UART, against uart_line_rules.sv: the same rules file as for OpenCores.  Any accesses, any divisor, every format
// The rules begin when software has enabled the FIFOs and nothing is being sent.  Conditions on software: the FIFOs stay enabled and are not cleared, no more characters than
// the FIFO holds, and the format (bits 5:0 of LCR) changes only when all is sent
`include "macros_line.svh"
module uart_wally_send #(parameter REPEAT = 0) (input logic clk, AnyRead, AnyWrite, AnyPick, input logic [2:0] A, input logic [7:0] Din, input logic [4:0] Pins);
  logic       reset = 1'b1, Started = 1'b0, LiveQ = 1'b0, Live, Push, Pulse, Quiet, Room, Write, Read, AccessQ;
  logic [7:0] Lcr, Dout;
  logic       MEMRb, MEMWb, INTR, TXRDYb, RXRDYb, BAUDOUTb, SOUT, RTSb, DTRb, OUT1b, OUT2b;
`include "covers_line.svh"
  always_ff @(posedge clk) begin Started <= 1; reset <= ~Started; AccessQ <= Read | Write; end
  assign Write = AnyWrite & Started & ~reset & ~AccessQ;   // the bus never has two accesses in consecutive cycles
  assign Read  = AnyRead & ~Write & Started & ~reset & ~AccessQ;
  assign {MEMRb, MEMWb} = {~Read, ~Write};
  uartPC16550D #(1) dut(.PCLK(clk), .PRESETn(~reset), .RCLK(BAUDOUTb), .SIN(Pins[0]), .DSRb(Pins[1]), .DCDb(Pins[2]), .CTSb(Pins[3]), .RIb(Pins[4]), .*);
  assign Lcr   = dut.LCR;
  assign Pulse = ~BAUDOUTb;
  assign Push  = Live & Write & A == 0 & ~Lcr[7];
  assign Live  = LiveQ & Started & ~reset;
  always_ff @(posedge clk) LiveQ <= Started & ~reset & (LiveQ | dut.fifoenabled & dut.txfifoempty & ~dut.txsrfull & dut.txstate == 0 & dut.SOUTbit & ~Write);
  `OWN if (Live & Write) begin
    if (A == 0 & ~Lcr[7]) own_room:   `ASSUME (Room);
    if (A == 2)           own_fifo:   `ASSUME (Din[0] & ~Din[2]);
    if (A == 3)           own_format: `ASSUME (Quiet | Din[5:0] == Lcr[5:0]);
  end
  uart_line_rules #(.SOON(3), .FIRST(0), .REPEAT(REPEAT)) rules(.clk, .reset(~Live), .Push, .Pick(AnyPick), .Char(Din), .Lcr(Lcr[5:0]), .Pulse, .Line(dut.SOUTbit), .Quiet, .Room);
  `WHEN if (Live) m_pin: assert (SOUT == (dut.MCR[4] | ~Lcr[6] & dut.SOUTbit));        // break, and loopback: "SOUT is set to the Marking (logic 1) state"
  for (genvar i = 0; i < 64; i++) begin : formats
    `COV(cov_format, rules.Mine & rules.End & Lcr[5:0] == i)
  end
  `COV(cov_full,    rules.PendingQ == 16)
  `COV(cov_ahead,   rules.Begin & rules.PlaceQ == 1 & rules.AheadQ == 0 & rules.PendingQ == 16)
  `COV(cov_next,    rules.Begin & rules.PendingQ > 1)
  `COV(cov_break,   rules.OnQ & ~SOUT & dut.SOUTbit)
  `COV(cov_loop,    rules.OnQ & SOUT & ~dut.SOUTbit)
  `COV(cov_set,     Write & A == 3 & Quiet & Din[5:0] != Lcr[5:0])
`ifndef SIMULATION
  logic [4:0] Entries, Ahead;
  logic       Taken;                                       // the watched character is in the shift register, and its start bit begins in this cycle
  assign Entries = dut.txfifohead - dut.txfifotail;
  assign Ahead   = rules.AheadQ - 5'(rules.Begin);
  assign Taken   = rules.PlaceQ == 1 & rules.Begin & rules.AheadQ == 0;
  always_comb if (~Started | reset) inv_reset: assert (~LiveQ & (Started | reset));
  always_comb if (Started & ~reset) begin
    if (~Live) inv_before: assert (~rules.OnQ & rules.PendingQ == 0 & rules.PlaceQ == 0 & rules.WaitQ == 0);
    inv_mark:  assert (dut.txstate != 3 & (dut.txstate == 0 | dut.txsrfull) & (~Live | dut.txsrfull & dut.txstate != 2 | dut.txsr[11]));
  end
  always_comb if (Live) begin
    inv_mode:  assert (dut.fifoenabled & (dut.txstate == 1) == rules.OnQ & rules.Begin == (dut.txstate == 0 & dut.txsrfull));
    inv_fifo:  assert (Entries == rules.PendingQ - 5'(rules.Begin) & rules.PendingQ <= 16 & (~rules.Begin | rules.PendingQ != 0));
    inv_wait:  assert (rules.WaitQ <= (dut.txstate == 1 ? 0 : dut.txstate == 2 ? 0 : rules.Begin ? 2 : 1) & (rules.PendingQ != 0 | rules.WaitQ == 0));
    if (dut.txsrfull & dut.txstate != 2) inv_frame: assert (dut.txframebits == rules.Last & dut.txhalfstop == (Lcr[2] & Lcr[1:0] == 0));
    if (rules.OnQ) inv_count: assert (rules.Bit <= rules.Last & dut.txbitssent == rules.Bit & dut.txoversampledcnt == 4'(rules.Count + 1) & (rules.Bit != rules.Last | ~dut.txhalfstop | rules.Count <= 7));
    inv_mine:  assert (~rules.Mine | rules.OnQ);
    if (rules.PlaceQ == 1) begin
      inv_ahead: assert (rules.AheadQ < rules.PendingQ);
      if (~Taken) inv_mem: assert (dut.txfifo[4'(dut.txfifotail + Ahead)] == rules.Byte);
    end
  end
  for (genvar i = 0; i < 12; i++) begin : bits             // the bits that are still in the shift register
    logic [4:0] At;
    assign At = 5'(rules.OnQ ? rules.Bit : 4'd0) + 5'(i);
    always_comb if (Live & (rules.OnQ | rules.Begin) & At > rules.DataBits + 4'(Lcr[3])) inv_stop: assert (dut.txsr[11 - i]);
    always_comb if (Live & rules.Begin & i == 0) inv_first: assert (~dut.txsr[11]);
    always_comb if (Live & (rules.Mine | Taken))
      inv_shift: assert (dut.txsr[11 - i] == (At == 0 ? 1'b0 : At <= rules.DataBits ? rules.Byte[3'(At - 1)] : Lcr[3] & At == rules.DataBits + 1 ? rules.Parity : 1'b1));
  end
`endif
endmodule
