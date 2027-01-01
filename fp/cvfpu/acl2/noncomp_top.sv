// noncomp_top.sv: the unmodified fpnew_noncomp of CVFPU on 64-bit registers, in half, single and double precision
// The boxing of operands and results is what fpnew_top and fpnew_opgroup_fmt_slice do around the module.
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
module noncomp_fmt #(parameter fpnew_pkg::fp_format_e F = fpnew_pkg::FP64) (
  input  logic [63:0] a, b,
  input  logic [3:0]  op,
  input  logic [2:0]  rm,
  output logic [63:0] r,         // to the floating-point or to the integer register
  output logic [4:0]  fl
);
  localparam int unsigned W = fpnew_pkg::fp_width(F);
  logic [1:0][W-1:0] x;
  logic [1:0] boxed;
  logic [W-1:0] y;
  logic ext, is_class;
  fpnew_pkg::classmask_e mask;
  fpnew_pkg::status_t st;
  assign x = {b[W-1:0], a[W-1:0]};
  if (W == 64) assign boxed = 2'b11;
  else         assign boxed = {&b[63:W], &a[63:W]};
  fpnew_noncomp #(.FpFormat(F), .NumPipeRegs(0)) dut (
    .clk_i(1'b0), .rst_ni(1'b1), .operands_i(x), .is_boxed_i(boxed), .rnd_mode_i(fpnew_pkg::roundmode_e'(rm)),
    .op_i(fpnew_pkg::operation_e'(op)), .op_mod_i(1'b0), .tag_i(1'b0), .mask_i(1'b1), .aux_i(1'b0), .in_valid_i(1'b1), .in_ready_o(),
    .flush_i(1'b0), .result_o(y), .status_o(st), .extension_bit_o(ext), .class_mask_o(mask), .is_class_o(is_class),
    .tag_o(), .mask_o(), .aux_o(), .out_valid_o(), .out_ready_i(1'b1), .busy_o(), .reg_ena_i(1'b0), .early_out_valid_o());
  if (W == 64) assign r = is_class ? {54'b0, mask} : y;
  else         assign r = is_class ? {54'b0, mask} : {{64-W{ext}}, y};
  assign fl = st;
endmodule

module noncomp_top (
  input  logic [63:0] a, b,
  input  logic [3:0]  op,
  input  logic [2:0]  rm,
  output logic [63:0] rh, rs, rd,
  output logic [4:0]  flh, fls, fld
);
  noncomp_fmt #(.F(fpnew_pkg::FP16)) h (.a, .b, .op, .rm, .r(rh), .fl(flh));
  noncomp_fmt #(.F(fpnew_pkg::FP32)) s (.a, .b, .op, .rm, .r(rs), .fl(fls));
  noncomp_fmt #(.F(fpnew_pkg::FP64)) d (.a, .b, .op, .rm, .r(rd), .fl(fld));
endmodule
