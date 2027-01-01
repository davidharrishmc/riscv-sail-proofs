// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Wally's PLIC behind the same port.  A read, and with it a claim, acts in the first cycle of an access, and a write at the end of the second.  The SoC connects 8 of the 14 sources
`include "config.vh"
module plic_wally import cvw::*; (
  input  logic clk, reset, Req, Second, Write, input logic [25:0] Offset, input logic [31:0] Data, output logic [31:0] Loaded, input logic [14:1] Request, output logic [1:0] Notify);
  `include "parameter-defs.vh"
  logic [63:0] PRDATA;
  logic        PREADY;
  plic_apb #(P) dut(.PCLK(clk), .PRESETn(~reset), .PSEL(Req | Second), .PENABLE(Second), .PADDR({2'b00, Offset}), .PWDATA({Data, Data}), .PSTRB(Write ? Offset[2] ? 8'hf0 : 8'h0f : 8'h0),
    .PWRITE(Write), .PREADY, .PRDATA, .UARTIntr(Request[10]), .GPIOIntr(Request[3]), .SPIIntr(Request[6]), .SDCIntr(Request[9]), .PWMIntr(Request[14:11]), .MExtInt(Notify[0]), .SExtInt(Notify[1]));
  assign Loaded = PRDATA[31:0];
endmodule
