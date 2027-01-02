// mdu_joint.sv: put into the multiplier and the divider of the core by a bind, to prove that mul_model.sv and div_model.sv can do everything that the RTL does there
// Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// This is about when a result changes and how long the divider takes.  That a result is right for the operands is proved in ../units
module mul_joint #(parameter XLEN) (
  input logic clk, reset, StallM, FlushM, input logic [XLEN-1:0] ForwardedSrcAE, ForwardedSrcBE, input logic [2:0] Funct3E, input logic [XLEN*2-1:0] ProdM);
  logic [XLEN*2-1:0] ModelOut;
  (* keep *) logic [XLEN*2-1:0] give_AnyProd, give_Held;
  mul_model #(XLEN) model(.clk, .reset, .StallM, .FlushM, .ForwardedSrcAE, .ForwardedSrcBE, .Funct3E, .ProdM(ModelOut));
  assign {give_AnyProd, give_Held} = {2{ProdM}};
  always_comb begin
    if (~model.New) inv_held: assert (model.Held == ProdM);
    thm_out: assert (ModelOut == ProdM);
  end
endmodule

module div_joint import cvw::*; #(parameter cvw_t P) (
  input logic clk, reset, StallM, FlushE, IntDivE, DivSignedE, W64E, input logic [P.XLEN-1:0] ForwardedSrcAE, ForwardedSrcBE,
  input logic DivBusyE, input logic [P.XLEN-1:0] QuotM, RemM);
  logic                DivBusyOut;
  logic [2*P.XLEN-1:0] ModelOut;
  (* keep *) logic                give_AnyEnd, give_AnyBusy;
  (* keep *) logic [2*P.XLEN-1:0] give_AnyResult, give_Held;
  div_model #(P) model(.clk, .reset, .StallM, .FlushE, .IntDivE, .DivSignedE, .W64E, .ForwardedSrcAE, .ForwardedSrcBE,
                       .DivBusyE(DivBusyOut), .QuotM(ModelOut[2*P.XLEN-1:P.XLEN]), .RemM(ModelOut[P.XLEN-1:0]));
  assign give_AnyEnd  = div.DivStartE ? div.Div0E : div.step[div.STEPBITS];
  assign give_AnyBusy = DivBusyE;
  assign {give_AnyResult, give_Held} = {2{QuotM, RemM}};
  always_comb begin
    if (model.Known)                      inv_state: assert (model.state == div.state & model.state != 2'd3);
    if (model.Known & model.state == 2'd1) inv_step: assert (model.step == 6'(div.step) & div.step != 0);
    if (~model.New)                       inv_held:  assert (model.Held == {QuotM, RemM});
    thm_busy: assert (DivBusyOut == DivBusyE);
    thm_out:  assert (ModelOut == {QuotM, RemM});
  end
endmodule

bind mul mul_joint #(.XLEN(XLEN)) joint(.*);
bind div div_joint #(.P(P)) joint(.*);
