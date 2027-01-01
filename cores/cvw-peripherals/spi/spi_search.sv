// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// The rules of spi_manual.sv on one of the two controllers, with software and a device that do anything.  +define+SIFIVE for SiFive's
module spi_search(input logic AnyReq, AnyWrite, AnyMiso, AnyPick, input logic [7:0] AnyOffset, input logic [31:0] AnyData);
  logic        clk;
  clkgen clkgen(.clk);
  logic        reset = 1'b1, Started = 1'b0;
  logic [1:0]  Resets = 0;                                 // three cycles of reset
  logic        Req = 0, Second = 0, Write = 0, MisoQ = 0, Pick = 0;
  logic [7:0]  Offset = 0;
  logic [31:0] Data = 0, Loaded;
  logic        sck, mosi, miso, irq, Shift;
  logic [3:0]  cs;
  always_ff @(posedge clk) begin
    Resets  <= Resets + 2'(Resets != 3);
    Started <= 1'b1;
    reset   <= Resets < 2;
    Second  <= Req;
    Req     <= 0;
    MisoQ   <= miso;
    Pick    <= AnyPick;
    if (~Req & ~reset) {Req, Write, Offset, Data} <= {AnyReq, AnyWrite, {AnyOffset[7:2], 2'b00}, AnyData};
  end
  logic AnyMisoQ = 0;
  assign miso = Shift ? AnyMisoQ : MisoQ;                  // it changes only at the edges that shift
  always_ff @(posedge clk) AnyMisoQ <= AnyMiso;
`ifdef SIFIVE
  logic tl_ok;
  localparam MIN_DIV = 2, SLACK = 1;
  spi_sifive dut(.*);
  always_comb if (~reset & Started) m_bus: assert (tl_ok);
`else
  localparam MIN_DIV = 0, SLACK = 0;
  spi_wally dut(.*);
`endif
  spi_manual #(.SLACK(SLACK), .MIN_DIV(MIN_DIV)) rules(.clk, .reset, .Started, .Load(Req & ~Write), .Store(Second & Write), .Offset, .Data, .Loaded, .sck, .mosi, .miso, .cs, .irq, .Pick, .Shift, .Allowed(), .Kept());
`ifndef NO_INV
  `ifdef SIFIVE
    `include "spi_inv_sifive.svh"
  `else
    `include "spi_inv_wally.svh"
  `endif
`endif
endmodule
(* blackbox *) module clkgen(output logic clk);
endmodule
