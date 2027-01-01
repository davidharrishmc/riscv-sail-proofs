// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// The transmitter of OpenCores uart16550, by itself, against uart_line_rules.sv: any characters, any baud pulses, every format
`include "macros_line.svh"
module uart_oc_send #(parameter REPEAT = 0) (input logic clk, AnyPush, AnyPick, AnySet, AnyPulse, input logic [7:0] AnyData);
  logic       reset = 1'b1, Started = 1'b0, Live, Push, Pick, Pulse, Quiet, Room, pad;
  logic [7:0] Lcr = 8'h03, Data;
  assign Live = Started & ~reset;
`include "covers_line.svh"
  always_ff @(posedge clk) begin
    Started <= 1; reset <= ~Started;
    if (Live & AnySet & ~AnyPush) Lcr <= {1'b0, AnyData[6], Quiet ? AnyData[5:0] : Lcr[5:0]};       // the format changes only when all is sent.  Break may change at any time
  end
  assign Push  = Live & AnyPush & Room;                    // software writes no more than the FIFO holds
  assign {Pick, Pulse, Data} = {AnyPick, AnyPulse & Live, AnyData};
  uart_transmitter dut(.clk, .wb_rst_i(reset), .lcr(Lcr), .tf_push(Push), .wb_dat_i(Data), .enable(Pulse), .stx_pad_o(pad), .tstate(), .tf_count(), .tx_reset(1'b0), .lsr_mask(1'b0));
  uart_line_rules #(.SOON(3), .FIRST(1), .REPEAT(REPEAT)) rules(.clk, .reset(reset | ~Started), .Push, .Pick, .Char(Data), .Lcr(Lcr[5:0]), .Pulse, .Line(dut.stx_o_tmp), .Quiet, .Room);
  `WHEN if (Live) m_break: assert (pad == (~Lcr[6] & dut.stx_o_tmp));     // "it causes a break condition: SOUT is forced to logic 0"
  for (genvar i = 0; i < 64; i++) begin : formats
    `COV(cov_format, rules.Mine & rules.End & Lcr[5:0] == i)                // the watched character has been sent
  end
  `COV(cov_full,    rules.PendingQ == 16)
  `COV(cov_ahead,   rules.Begin & rules.PlaceQ == 1 & rules.AheadQ == 0 & rules.PendingQ == 16)
  `COV(cov_next,    rules.Begin & rules.WaitQ == 0)                        // with no pause after the last stop bit
  `COV(cov_later,   rules.Begin & rules.WaitQ == 3)
  `COV(cov_break,   rules.OnQ & ~pad & dut.stx_o_tmp)
  `COV(cov_set,     AnySet & ~AnyPush & Quiet & AnyData[5:0] != Lcr[5:0])
`ifndef SIMULATION
  // Helper invariants.  Popped: the character has left the FIFO, and its start bit is not on the line yet
  logic        Popped, Sent0;
  logic [4:0]  Ahead, Pending, C;
  logic [3:0]  i0, StopCount;
  logic [7:0]  Shift;
  logic [5:0]  Passed;
  assign C       = dut.counter;
  assign Popped  = dut.tstate == 1 & C == 0;
  assign Pending = rules.PendingQ - 5'(rules.Begin);
  assign Ahead   = rules.AheadQ - 5'(rules.Begin);
  assign Shift   = {dut.shift_out, dut.bit_out};
  assign i0      = rules.DataBits - 4'd1 - 4'(dut.bit_counter);             // the data bit in bit_out
  assign Passed  = {2'(rules.Bit - rules.DataBits - 4'(Lcr[3]) - 4'd1), rules.Count};       // pulses in the stop bits
  always_comb if (~Live) inv_start: assert (Started ? dut.tstate == 0 & C == 0 & dut.stx_o_tmp & dut.fifo_tx.count == 0 & dut.fifo_tx.top == 0 & dut.fifo_tx.bottom == 0 & ~dut.tf_pop & ~Lcr[7] &
                                                      ~rules.OnQ & rules.PendingQ == 0 & rules.PlaceQ == 0 & rules.WaitQ == 0 : reset & ~Lcr[7]);
  always_comb if (Live) begin
    inv_fifo:  assert (dut.fifo_tx.count <= 16 & dut.fifo_tx.top == 4'(dut.fifo_tx.bottom + dut.fifo_tx.count) & ~Lcr[7]);
    inv_count: assert (dut.fifo_tx.count == Pending - 5'(Popped & ~dut.tf_pop) & rules.PendingQ <= 16 & (~dut.tf_pop | Popped));
    inv_state: assert (dut.tstate <= 5 & (dut.tstate != 5 | dut.fifo_tx.count != 0) & (~Popped | Pending != 0) & (dut.tstate inside {1, 2, 3} ? C <= 15 : dut.tstate == 4 ? C <= (Lcr[2] ? Lcr[1:0] == 0 ? 21 : 29 : 13) : C == 0));
    inv_begin: assert (~rules.Begin | dut.tstate == 1 & C == 15 & rules.PendingQ != 0);
    case (dut.tstate)
      0: inv_idle:  assert (dut.stx_o_tmp & (rules.OnQ ? Passed >= (Lcr[2] ? Lcr[1:0] == 0 ? 21 : 29 : 13) : rules.WaitQ == 0 | Pending != 0) & (rules.OnQ | rules.WaitQ == 0));
      5: inv_pop:   assert (dut.stx_o_tmp & (rules.OnQ ? Passed >= (Lcr[2] ? Lcr[1:0] == 0 ? 22 : 30 : 14) : rules.WaitQ <= 1));
      1: if (C == 0) inv_ready: assert (dut.stx_o_tmp & (rules.OnQ ? Passed >= (Lcr[2] ? Lcr[1:0] == 0 ? 22 : 30 : 14) + 1 : rules.WaitQ <= 2));
         else        inv_sbit:  assert (~dut.stx_o_tmp & (rules.Begin ? C == 15 : rules.OnQ & rules.Bit == 0 & rules.Count == 4'(15 - C)) & rules.WaitQ <= 3);
      2: inv_data:   assert (rules.OnQ & i0 < rules.DataBits & (C == 0 ? rules.Bit == i0 & rules.Count == 15 : rules.Bit == i0 + 1 & rules.Count == 4'(15 - C) & dut.stx_o_tmp == dut.bit_out));
      3: inv_parity: assert (rules.OnQ & Lcr[3] & (C == 0 ? rules.Bit == rules.DataBits & rules.Count == 15 : rules.Bit == rules.DataBits + 1 & rules.Count == 4'(15 - C) & dut.stx_o_tmp == dut.bit_out));
      default: if (C == 0) inv_stop0: assert (rules.OnQ & rules.Bit == rules.DataBits + 4'(Lcr[3]) & rules.Count == 15);
               else        inv_stop:  assert (rules.OnQ & dut.stx_o_tmp & rules.Bit > rules.DataBits + 4'(Lcr[3]) & Passed == (Lcr[2] ? Lcr[1:0] == 0 ? 21 : 29 : 13) - C);
    endcase
    if (dut.tstate == 1 | dut.tstate == 5) inv_bits: assert (dut.tstate == 5 | dut.bit_counter == 3'(rules.DataBits - 1));
    if (rules.OnQ & (dut.tstate inside {0, 5} | Popped)) inv_last: assert (rules.Bit > rules.DataBits + 4'(Lcr[3]));
    if (rules.OnQ) inv_on: assert (rules.Bit <= rules.Last & (rules.Bit != rules.Last | ~(Lcr[2] & Lcr[1:0] == 0) | rules.Count <= 7) & rules.WaitQ == 0);
    if (rules.PlaceQ == 1) begin
      inv_wait: assert (rules.AheadQ < rules.PendingQ);
      if (~(rules.Begin & rules.AheadQ == 0) & Ahead >= 5'(Popped & ~dut.tf_pop))
        inv_mem: assert (dut.fifo_tx.tfifo.ram[4'(dut.fifo_tx.bottom + Ahead - 5'(Popped & ~dut.tf_pop))] == rules.Byte);
      if (rules.Begin & rules.AheadQ == 0 | Popped & Ahead == 0) inv_taken: assert (Shift == rules.Byte & dut.parity_xor == ^(rules.Byte & 8'hff >> (3'd3 - Lcr[1:0])));
    end
    inv_mine: assert (~rules.Mine | rules.OnQ);
    if (rules.Mine) begin
      if (dut.tstate == 1 & C != 0) inv_first: assert (Shift == rules.Byte);
      if (dut.tstate inside {1, 2} & ~Popped) inv_par: assert (dut.parity_xor == ^(rules.Byte & 8'hff >> (3'd3 - Lcr[1:0])));
      if (dut.tstate == 3) inv_pbit: assert (dut.bit_out == rules.Parity);
      if (dut.tstate == 3 & C == 0) inv_old: assert (dut.stx_o_tmp == rules.Byte[3'(rules.DataBits - 1)]);
      if (dut.tstate == 4 & C == 0) inv_old4: assert (dut.stx_o_tmp == (Lcr[3] ? rules.Parity : rules.Byte[3'(rules.DataBits - 1)]));
      if (dut.tstate == 2 & C == 0) inv_old2: assert (dut.stx_o_tmp == (i0 == 0 ? 1'b0 : rules.Byte[3'(i0 - 1)]));
    end
  end
  for (genvar j = 0; j < 8; j++) begin : shift
    always_comb if (Live & rules.Mine & dut.tstate == 2 & i0 + j < 8) inv_shift: assert (Shift[j] == rules.Byte[3'(i0 + j)]);
  end
`endif
endmodule
