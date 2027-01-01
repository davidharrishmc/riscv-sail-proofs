// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Wally's GPIO behind the same port.  Reads are decided in the first cycle of an access and writes act at the end of the second
`include "config.vh"
module gpio_wally import cvw::*; (
  input  logic clk, reset, Req, Second, Write, input logic [7:0] Offset, input logic [31:0] Data, output logic [31:0] Loaded,
  input  logic [31:0] In, input logic [3:0] Function, output logic [31:0] Out, OutEnable, output logic Interrupt);
  `include "parameter-defs.vh"
  logic [63:0] PRDATA;
  logic        PREADY;
  gpio_apb #(.P(P), .IOF0_PINS(32'h0000000F)) dut(.PCLK(clk), .PRESETn(~reset), .PSEL(Req | Second), .PENABLE(Second), .PADDR(Offset), .PWDATA({Data, Data}), .PSTRB(Write ? Offset[2] ? 8'hf0 : 8'h0f : 8'h0),
    .PWRITE(Write), .PREADY, .PRDATA,
    .iof0({28'b0, Function}), .iof1('0), .GPIOIN(In), .GPIOOUT(Out), .GPIOEN(OutEnable), .GPIOIntr(Interrupt));
  assign Loaded = PRDATA[31:0];
endmodule
