// div_top.sv: the unmodified divider and square root unit of CVFPU (THMULTI, from the C910) on 64-bit registers, for half, single and double
// is_boxed_i is driven as in fpnew_top, but the unit does not read it: it looks at the upper bits of the operands itself.
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
module div_top (
  input  logic        clk, rst_n, valid, ready, flush,
  input  logic [63:0] a, b,
  input  logic [3:0]  op,
  input  logic [2:0]  rm, fmt,
  output logic [63:0] r,
  output logic [4:0]  fl,
  output logic        in_ready, out_valid, busy
);
  logic [4:0][1:0] boxed;                              // one pair of bits for each format
  assign boxed = {2'b11, 2'b11, {&b[63:16], &a[63:16]}, 2'b11, {&b[63:32], &a[63:32]}};
  fpnew_pkg::status_t st;
  fpnew_divsqrt_th_64_multi #(.FpFmtConfig(5'b11100), .NumPipeRegs(0)) dut (
    .clk_i(clk), .rst_ni(rst_n), .operands_i({b, a}), .is_boxed_i(boxed), .rnd_mode_i(fpnew_pkg::roundmode_e'(rm)),
    .op_i(fpnew_pkg::operation_e'(op)), .dst_fmt_i(fpnew_pkg::fp_format_e'(fmt)), .tag_i(1'b0), .mask_i(1'b1), .aux_i(1'b0),
    .vectorial_op_i(1'b0), .in_valid_i(valid), .in_ready_o(in_ready), .divsqrt_done_o(), .simd_synch_done_i(1'b0), .divsqrt_ready_o(),
    .simd_synch_rdy_i(1'b0), .flush_i(flush), .result_o(r), .status_o(st), .extension_bit_o(), .tag_o(), .mask_o(), .aux_o(),
    .out_valid_o(out_valid), .out_ready_i(ready), .busy_o(busy), .reg_ena_i(1'b0), .early_out_valid_o());
  assign fl = st;
endmodule
