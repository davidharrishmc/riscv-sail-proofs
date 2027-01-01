// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Wally's PWM behind the same port.  Reads are decided in the first cycle of an access and writes act at the end of the second
`include "config.vh"
module pwm_wally import cvw::*; (
  input  logic clk, reset, Req, Second, Write, input logic [7:0] Offset, input logic [31:0] Data, output logic [31:0] Loaded,
  output logic [3:0] Interrupt, Gpio);
  `include "parameter-defs.vh"
  logic [63:0] PRDATA;
  logic        PREADY;
  pwm_apb #(P) dut(.PCLK(clk), .PRESETn(~reset), .PSEL(Req | Second), .PENABLE(Second), .PADDR(Offset), .PWDATA({Data, Data}), .PSTRB(Write ? Offset[2] ? 8'hf0 : 8'h0f : 8'h0),
    .PWRITE(Write), .PREADY, .PRDATA, .PWMIntr(Interrupt), .PWMGPIO(Gpio));
  assign Loaded = PRDATA[31:0];
endmodule
