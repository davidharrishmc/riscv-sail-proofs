// conv_top.sv: the unmodified fpnew_cast_multi of CVFPU on 64-bit registers, for half, single, double, and 32-bit and 64-bit integers
// The boxing of the operand is what fpnew_top does, and the upper bits of a narrow result are what fpnew_opgroup_multifmt_slice makes of extension_bit_o.
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
module conv_top #(parameter fpnew_pkg::fmt_logic_t FP = 5'b11100) (   // FP32, FP64, FP16
  input  logic [63:0] a,
  input  logic [3:0]  op,
  input  logic        uns,                             // unsigned integer
  input  logic [2:0]  rm, src, dst,                    // formats as in fpnew_pkg
  input  logic [1:0]  ifmt,
  output logic [63:0] r,                               // to the floating-point or to the integer register
  output logic [4:0]  fl
);
  localparam fpnew_pkg::ifmt_logic_t INT = 4'b0011;    // INT32, INT64
  logic [4:0] boxed;                                   // one bit for each format
  assign boxed = {1'b1, 1'b1, &a[63:16], 1'b1, &a[63:32]};
  logic [63:0] y;
  logic ext;
  fpnew_pkg::status_t st;
  fpnew_cast_multi #(.FpFmtConfig(FP), .IntFmtConfig(INT), .NumPipeRegs(0)) dut (
    .clk_i(1'b0), .rst_ni(1'b1), .operands_i(a), .is_boxed_i(boxed), .rnd_mode_i(fpnew_pkg::roundmode_e'(rm)),
    .op_i(fpnew_pkg::operation_e'(op)), .op_mod_i(uns), .src_fmt_i(fpnew_pkg::fp_format_e'(src)), .dst_fmt_i(fpnew_pkg::fp_format_e'(dst)),
    .int_fmt_i(fpnew_pkg::int_format_e'(ifmt)), .tag_i(1'b0), .mask_i(1'b1), .aux_i(1'b0), .in_valid_i(1'b1), .in_ready_o(), .flush_i(1'b0),
    .result_o(y), .status_o(st), .extension_bit_o(ext), .tag_o(), .mask_o(), .aux_o(), .out_valid_o(), .out_ready_i(1'b1), .busy_o(),
    .reg_ena_i(1'b0), .early_out_valid_o());
  logic is_int;
  assign is_int = op == fpnew_pkg::F2I;
  always_comb
    if (is_int ? ifmt == fpnew_pkg::INT64 : dst == fpnew_pkg::FP64) r = y;
    else if (is_int | dst == fpnew_pkg::FP32)                       r = {{32{ext}}, y[31:0]};
    else                                                            r = {{48{ext}}, y[15:0]};
  assign fl = st;
endmodule

// The same without half precision, as CVA6 configures it
module conv_top_sd (
  input  logic [63:0] a,
  input  logic [3:0]  op,
  input  logic        uns,
  input  logic [2:0]  rm, src, dst,
  input  logic [1:0]  ifmt,
  output logic [63:0] r,
  output logic [4:0]  fl
);
  conv_top #(.FP(5'b11000)) top (.a, .op, .uns, .rm, .src, .dst, .ifmt, .r, .fl);
endmodule
