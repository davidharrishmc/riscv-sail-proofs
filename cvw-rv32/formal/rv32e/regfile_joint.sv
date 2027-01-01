// regfile_joint.sv: put into the register file of the core by a bind, to prove that regfile_model.sv can do everything that the RTL does there
// Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// The RTL writes at the falling edge, and the model has no falling edge: it reads what the RTL holds after it.  So they are compared while clk is low, which is
// when the next rising edge reads the outputs.  The start value of the model is what the RTL holds in the low half of the first cycle.  Nothing is assumed.

module regfile_joint #(parameter XLEN, E_SUPPORTED, LATCH_BASED) (
  input logic clk, reset, we3, input logic [4:0] a1, a2, a3, input logic [XLEN-1:0] wd3, rd1, rd2);
  localparam NUMREGS = E_SUPPORTED ? 16 : 32;
  logic [XLEN-1:0] Out1, Out2;
  (* keep *) logic [NUMREGS-1:1][XLEN-1:0] give_rf, give_AnyRow;
  (* keep *) logic [XLEN-1:0] give_Any1, give_Any2;
  assign {give_Any1, give_Any2} = {rd1, rd2};
  logic Started = 1'b0;                                            // the first rising edge has been
  always_ff @(posedge clk) Started <= 1'b1;
  regfile_model #(XLEN, E_SUPPORTED) model(.clk, .reset, .we3, .a1, .a2, .a3, .wd3, .rd1(Out1), .rd2(Out2));
  for (genvar r = 1; r < NUMREGS; r++) begin : rows
    assign give_rf[r] = regfile.rf[r];
    assign give_AnyRow[r] = regfile.rf[r];
    always_comb if (~clk)           inv_low:  assert (model.rfNow[r] == regfile.rf[r]);
    always_comb if (clk & Started)  inv_high: assert (model.rf[r] == regfile.rf[r]);
  end
  // a second guard against a register file of another size.  The proof here is for the size that the core asks for
  always_comb thm_rfsize: assert (XLEN == regfile_size::XLEN & E_SUPPORTED == regfile_size::E_SUPPORTED);
  always_comb if (~clk) thm_out: assert ({Out1, Out2} == {rd1, rd2});
endmodule

bind regfile regfile_joint #(.XLEN(XLEN), .E_SUPPORTED(E_SUPPORTED), .LATCH_BASED(LATCH_BASED)) joint(.*);
