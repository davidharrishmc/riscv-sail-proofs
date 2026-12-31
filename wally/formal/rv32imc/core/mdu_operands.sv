// mdu_operands.sv: which operands a result of the multiplier and the divider belongs to, in one text for both proofs
// Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// core proves that A, B and the operation here are those of the instruction that writes the result, and that Flushed is 0 or Finished is 1 then.
// ../units proves that the RTL gives the product, quotient and remainder of this A and B whenever Flushed is 0 or Finished is 1.

module mul_operands #(parameter XLEN) (
  input  logic            clk, reset, StallM, FlushM,
  input  logic [XLEN-1:0] ForwardedSrcAE, ForwardedSrcBE,
  input  logic [2:0]      Funct3E,
  output logic [XLEN-1:0] A, B,
  output logic [2:0]      F,
  output logic            Flushed);          // mul.sv has cleared this product, or never had one
  logic Cleared = 1'b1;
  always_ff @(posedge clk) if (reset | ~StallM) {A, B, F, Cleared} <= {ForwardedSrcAE, ForwardedSrcBE, Funct3E, reset | FlushM};
  assign Flushed = Cleared;
endmodule

module div_operands #(parameter XLEN) (
  input  logic            clk, reset, Start, Done,          // the divider starts, and is in its last state
  input  logic [XLEN-1:0] ForwardedSrcAE, ForwardedSrcBE,
  input  logic            DivSignedE,
  output logic [XLEN-1:0] A, B,
  output logic            Signed, Finished);                // Finished: the outputs are the result, until the next start
  logic Ready = 1'b0;
  always_ff @(posedge clk) begin
    if (Start)              {A, B, Signed} <= {ForwardedSrcAE, ForwardedSrcBE, DivSignedE};
    if (reset | Start)      Ready <= 1'b0;
    else if (Done)          Ready <= 1'b1;
  end
  assign Finished = Ready;
endmodule
