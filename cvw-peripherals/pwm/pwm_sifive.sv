// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// SiFive's PWM behind a neutral port.  TileLink: one Get or PutFullData of 4 bytes, answered in the same cycle
module pwm_sifive (
  input  logic clk, reset, Req, Second, Write, input logic [7:0] Offset, input logic [31:0] Data, output logic [31:0] Loaded, output logic [3:0] Interrupt, Gpio, output logic tl_ok);
  logic        a_ready, a_valid, d_valid;
  logic [31:0] d_data;
  assign a_valid = Write ? Second : Req;
  PwmTop dut(.clock(clk), .reset, .tl_a_ready(a_ready), .tl_a_valid(a_valid), .tl_a_bits_opcode(Write ? 3'd0 : 3'd4), .tl_a_bits_param(3'd0), .tl_a_bits_size(2'd2), .tl_a_bits_source(1'b0),
    .tl_a_bits_address(29'h10020000 | 29'(Offset)), .tl_a_bits_mask(4'hf), .tl_a_bits_data(Data), .tl_a_bits_corrupt(1'b0), .tl_d_ready(1'b1), .tl_d_valid(d_valid), .tl_d_bits_opcode(),
    .tl_d_bits_param(), .tl_d_bits_size(), .tl_d_bits_source(), .tl_d_bits_sink(), .tl_d_bits_denied(), .tl_d_bits_data(d_data), .tl_d_bits_corrupt(),
    .interrupt_0(Interrupt[0]), .interrupt_1(Interrupt[1]), .interrupt_2(Interrupt[2]), .interrupt_3(Interrupt[3]), .port_gpio_0(Gpio[0]), .port_gpio_1(Gpio[1]), .port_gpio_2(Gpio[2]), .port_gpio_3(Gpio[3]));
  always_ff @(posedge clk) Loaded <= d_data;
  assign tl_ok = a_ready & d_valid == a_valid;
endmodule
