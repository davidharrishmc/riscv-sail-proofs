// mem_joint.sv: put into the RAM and the ROMs of the core by a bind, to prove that ram_model.sv and rom_model.sv can do everything that the RTL does there
// Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Nothing is assumed, and AnyRow of the model is free, so the claims hold for every row.  give_...: a value for each free signal of the model, see
// ../../cvw-common/joints/give_values.py.  thm_ramsize and thm_romsize are a second guard: the proof here is for the size that the core asks for
module ram_joint #(parameter DEPTH, WIDTH) (
  input logic clk, ce, we, input logic [$clog2(DEPTH)-1:0] addr, input logic [WIDTH-1:0] din, input logic [(WIDTH-1)/8:0] bwe, input logic [WIDTH-1:0] dout);
  logic [WIDTH-1:0] ModelOut;
  ram1p1rwbe_model #(.DEPTH(DEPTH), .WIDTH(WIDTH)) model(.clk, .ce, .addr, .din, .we, .bwe, .dout(ModelOut));
  (* keep *) logic [WIDTH-1:0] give_AnyWord, give_AnyData, AnyNow;
  assign give_AnyData = ram1p1rwbe.ram.RAM[ram1p1rwbe.ram.addrd];
  assign AnyNow       = ram1p1rwbe.ram.RAM[model.AnyRow];     // the model picks up its row in the first cycle, together with a write in that cycle
  for (genvar b = 0; b < WIDTH/8; b++) begin : bytes
    assign give_AnyWord[8*b+:8] = (ce & we & bwe[b] & addr == model.AnyRow) ? din[8*b+:8] : AnyNow[8*b+:8];
  end
  always_comb begin
    if (model.Started) inv_word: assert (model.Word == ram1p1rwbe.ram.RAM[model.Row]);
    if (model.Read) inv_adr: assert (model.Started & model.addrd == ram1p1rwbe.ram.addrd);
    thm_out:  assert (ModelOut == dout);
    thm_ramsize: assert (DEPTH == 2**mem_sizes::RAMBITS & WIDTH == mem_sizes::WORD);
  end
endmodule

module rom_joint #(parameter ADDR_WIDTH, DATA_WIDTH) (
  input logic clk, ce, input logic [ADDR_WIDTH-1:0] addr, input logic [DATA_WIDTH-1:0] dout);
  logic [DATA_WIDTH-1:0] ModelOut;
  rom1p1r_model #(.ADDR_WIDTH(ADDR_WIDTH), .DATA_WIDTH(DATA_WIDTH)) model(.clk, .ce, .addr, .dout(ModelOut));
  (* keep *) logic [DATA_WIDTH-1:0] give_AnyWord, give_AnyData, give_DataQ;
  assign give_AnyWord = rom1p1r.ROM[model.AnyRow];
  assign give_AnyData = rom1p1r.ROM[addr];
  assign give_DataQ   = dout;
  always_comb begin
    if (model.Started) inv_word: assert (model.Word == rom1p1r.ROM[model.Row]);
    if (model.Read)    inv_out:  assert (model.Started & dout == rom1p1r.ROM[model.AddrQ]);
    inv_data: assert (model.DataQ == dout);
    thm_out:  assert (ModelOut == dout);
    thm_romsize: assert (ADDR_WIDTH == mem_sizes::ROMBITS & DATA_WIDTH == mem_sizes::WORD);
  end
endmodule

bind ram1p1rwbe ram_joint #(.DEPTH(DEPTH), .WIDTH(WIDTH)) joint(.*);
bind rom1p1r    rom_joint #(.ADDR_WIDTH(ADDR_WIDTH), .DATA_WIDTH(DATA_WIDTH)) joint(.*);
