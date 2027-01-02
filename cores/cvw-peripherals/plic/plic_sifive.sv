// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Rocket Chip's PLIC behind a neutral port.  TileLink: one Get or PutFullData of 4 bytes in the first cycle.  It acts on it and answers in the second
module plic_sifive (
  input  logic clk, reset, Req, Second, Write, input logic [25:0] Offset, input logic [31:0] Data, output logic [31:0] Loaded, input logic [14:1] Request, output logic [1:0] Notify, output logic tl_ok);
  logic        a_ready, d_valid;
  PlicTop dut(.clock(clk), .reset, .tl_a_ready(a_ready), .tl_a_valid(Req), .tl_a_bits_opcode(Write ? 3'd0 : 3'd4), .tl_a_bits_param(3'd0), .tl_a_bits_size(2'd2), .tl_a_bits_source(1'b0),
    .tl_a_bits_address(28'h0C000000 | 28'(Offset)), .tl_a_bits_mask(4'hf), .tl_a_bits_data(Data), .tl_a_bits_corrupt(1'b0), .tl_d_ready(1'b1), .tl_d_valid(d_valid), .tl_d_bits_opcode(),
    .tl_d_bits_param(), .tl_d_bits_size(), .tl_d_bits_source(), .tl_d_bits_sink(), .tl_d_bits_denied(), .tl_d_bits_data(Loaded), .tl_d_bits_corrupt(),
    .request_0(Request[1]), .request_1(Request[2]), .request_2(Request[3]), .request_3(Request[4]), .request_4(Request[5]), .request_5(Request[6]), .request_6(Request[7]), .request_7(Request[8]), .request_8(Request[9]), .request_9(Request[10]), .request_10(Request[11]), .request_11(Request[12]), .request_12(Request[13]), .request_13(Request[14]), .pending_0(Notify[0]), .pending_1(Notify[1]));
  assign tl_ok = (a_ready | ~Req) & d_valid == Second;
endmodule
