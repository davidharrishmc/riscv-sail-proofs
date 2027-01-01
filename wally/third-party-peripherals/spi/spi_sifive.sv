// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// SiFive's SPI behind the same port.  TileLink: one Get or PutFullData of 4 bytes, answered in the same cycle
module spi_sifive (
  input  logic clk, reset, Req, Second, Write, input logic [7:0] Offset, input logic [31:0] Data, output logic [31:0] Loaded,
  output logic sck, mosi, input logic miso, output logic [3:0] cs, output logic irq, output logic tl_ok);
  logic        a_ready, a_valid, d_valid;
  logic [31:0] d_data;
  assign a_valid = Write ? Second : Req;
  SpiTop dut(.clock(clk), .reset, .tl_a_ready(a_ready), .tl_a_valid(a_valid), .tl_a_bits_opcode(Write ? 3'd0 : 3'd4), .tl_a_bits_param(3'd0), .tl_a_bits_size(2'd2), .tl_a_bits_source(1'b0),
    .tl_a_bits_address(29'h10040000 | 29'(Offset)), .tl_a_bits_mask(4'hf), .tl_a_bits_data(Data), .tl_a_bits_corrupt(1'b0), .tl_d_ready(1'b1), .tl_d_valid(d_valid), .tl_d_bits_opcode(),
    .tl_d_bits_param(), .tl_d_bits_size(), .tl_d_bits_source(), .tl_d_bits_sink(), .tl_d_bits_denied(), .tl_d_bits_data(d_data), .tl_d_bits_corrupt(), .interrupt(irq),
    .port_sck(sck), .port_dq_0_i(1'b0), .port_dq_0_o(mosi), .port_dq_0_ie(), .port_dq_0_oe(), .port_dq_1_i(miso), .port_dq_1_o(), .port_dq_1_ie(), .port_dq_1_oe(),
    .port_dq_2_i(1'b0), .port_dq_2_o(), .port_dq_2_ie(), .port_dq_2_oe(), .port_dq_3_i(1'b0), .port_dq_3_o(), .port_dq_3_ie(), .port_dq_3_oe(), .port_cs_0(cs[0]), .port_cs_1(cs[1]), .port_cs_2(cs[2]), .port_cs_3(cs[3]));
  always_ff @(posedge clk) Loaded <= d_data;
  assign tl_ok = a_ready & d_valid == a_valid;                       // no access waits, and each has its answer in its cycle
endmodule
