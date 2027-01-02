// What the core has to do for the MDU: once it asks, it goes on asking, with the same operation and operands, until the answer comes or reset.
// A new request comes after two cycles without one, because the flags of an earlier multiplication are still set until then.
// ../core proves it (thm_mduhold), and ../units assumes it.
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

module mdu_rule (
  input  logic        clk, rst, Valid, Ready,
  input  logic [2:0]  Op,
  input  logic [31:0] A, B,
  output logic        Rule
);
  logic        Asked = 1'b0;                                 // the last cycle had a request without answer
  logic [66:0] Last;
  logic [1:0]  Quiet = 2'd0;                                 // cycles without a request, up to 2
  always_ff @(posedge clk) begin
    Asked <= Valid & ~Ready & ~rst;
    Last  <= {Op, A, B};
    Quiet <= Valid ? 2'd0 : Quiet == 2'd2 ? 2'd2 : Quiet + 2'd1;
  end
  assign Rule = rst | (Asked ? Valid & {Op, A, B} == Last : ~Valid | Quiet == 2'd2);
endmodule
