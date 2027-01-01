// conv_top.sv: the unmodified fpnew_cast_multi of CVFPU on 64-bit registers, for half, single, double, and 32-bit and 64-bit integers
// The boxing of the operand is what fpnew_top does; the unit extends its result itself.
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
module conv_top (
  input  logic [63:0] a,
  input  logic [3:0]  op,
  input  logic        uns,                             // unsigned integer
  input  logic [2:0]  rm, src, dst,                    // formats as in fpnew_pkg
  input  logic [1:0]  ifmt,
  output logic [63:0] r,                               // to the floating-point or to the integer register
  output logic [4:0]  fl
);
  localparam fpnew_pkg::fmt_logic_t  FP  = 5'b11100;   // FP32, FP64, FP16
  localparam fpnew_pkg::ifmt_logic_t INT = 4'b0011;    // INT32, INT64
  logic [4:0] boxed;                                   // one bit for each format
  assign boxed = {1'b1, 1'b1, &a[63:16], 1'b1, &a[63:32]};
  fpnew_pkg::status_t st;
  fpnew_cast_multi #(.FpFmtConfig(FP), .IntFmtConfig(INT), .NumPipeRegs(0)) dut (
    .clk_i(1'b0), .rst_ni(1'b1), .operands_i(a), .is_boxed_i(boxed), .rnd_mode_i(fpnew_pkg::roundmode_e'(rm)),
    .op_i(fpnew_pkg::operation_e'(op)), .op_mod_i(uns), .src_fmt_i(fpnew_pkg::fp_format_e'(src)), .dst_fmt_i(fpnew_pkg::fp_format_e'(dst)),
    .int_fmt_i(fpnew_pkg::int_format_e'(ifmt)), .tag_i(1'b0), .mask_i(1'b1), .aux_i(1'b0), .in_valid_i(1'b1), .in_ready_o(), .flush_i(1'b0),
    .result_o(r), .status_o(st), .extension_bit_o(), .tag_o(), .mask_o(), .aux_o(), .out_valid_o(), .out_ready_i(1'b1), .busy_o(),
    .reg_ena_i(1'b0), .early_out_valid_o());
  assign fl = st;
endmodule
