// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Wally's SPI behind the neutral access port: an access takes two cycles, Req and then Second.  Reads are decided in the first and have their data in the second; writes act at the end of the second
`include "config.vh"
module spi_wally import cvw::*; (
  input  logic clk, reset, Req, Second, Write, input logic [7:0] Offset, input logic [31:0] Data, output logic [31:0] Loaded,
  output logic sck, mosi, input logic miso, output logic [3:0] cs, output logic irq);
  `include "parameter-defs.vh"
  function automatic cvw_t pins(cvw_t p); p.SPI_LOOPBACK_TEST = 0; return p; endfunction     // the pin, not the loopback for tests
  localparam cvw_t Q = pins(P);
  logic [63:0] PRDATA;
  logic        PREADY;
  spi_apb #(Q) dut(.PCLK(clk), .PRESETn(~reset), .PSEL(Req | Second), .PENABLE(Second), .PADDR(Offset), .PWDATA({Data, Data}), .PSTRB(Write ? Offset[2] ? 8'hf0 : 8'h0f : 8'h0),
                   .PWRITE(Write), .PREADY, .PRDATA, .SPIOut(mosi), .SPIIn(miso), .SPICS(cs), .SPIIntr(irq), .SPICLK(sck));
  assign Loaded = PRDATA[31:0];
endmodule
