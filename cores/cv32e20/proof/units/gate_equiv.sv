// A flop behind rtl/cve2_clock_gate.sv, a latch and an AND gate, does what a flop with an enable on the free clock does: this is what
// ../core/ungate.py puts in its place.  Here the clock is a signal; each step of the proof is one phase or less.
// Origin: cv32e40p-v1/proof/units/gate_equiv.sv, changed for the names of cve2.
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

// a register that is written in every step; gate.sh turns its flop into one without a clock
module global_flop #(parameter WIDTH = 1) (input logic Any, input logic [WIDTH-1:0] D, output logic [WIDTH-1:0] Q = '0);
  always_ff @(posedge Any) Q <= D;
endmodule

module gate_equiv (
  input logic clk_i, en_i, scan_cg_en_i, rst_n, D, Any
);
  logic clk_o, Gated, Enabled, Plain, PlainEn;
  cve2_clock_gate gate(.clk_i, .en_i, .scan_cg_en_i, .clk_o);
  always_ff @(posedge clk_o, negedge rst_n) if (~rst_n) Gated <= 1'b0; else Gated <= D;
  always_ff @(posedge clk_i, negedge rst_n) if (~rst_n) Enabled <= 1'b0; else if (en_i | scan_cg_en_i) Enabled <= D;
  always_ff @(posedge clk_o) Plain <= D;
  always_ff @(posedge clk_i) if (en_i | scan_cg_en_i) PlainEn <= D;

  // the global step, with the values one step ago; everything but the clock changes only while the clock is high or as it rises,
  // because it comes from flops on the same clock
  logic ClkQ, EnQ, DQ, RstQ, Started, Loaded;
  global_flop #(4) past(.Any, .D({clk_i, en_i | scan_cg_en_i, D, rst_n}), .Q({ClkQ, EnQ, DQ, RstQ}));
  global_flop #(1) start(.Any, .D(1'b1), .Q(Started));
  global_flop #(1) load(.Any, .D(Loaded | (Started & clk_i & ~ClkQ & EnQ)), .Q(Loaded));
  always_comb begin
    if (~Started) start_low: assume (~clk_i & ~rst_n);
    if (Started & ~ClkQ & ~clk_i) hold_low:  assume ({en_i | scan_cg_en_i, D} == {EnQ, DQ});
    if (Started & ~ClkQ & clk_i)  hold_rise: assume ({en_i | scan_cg_en_i, D, rst_n} == {EnQ, DQ, RstQ});
    if (Started) thm_reset: assert (Gated == Enabled);
    if (Loaded)  thm_plain: assert (Plain == PlainEn);
    cov_load: cover (Loaded & Gated & ~D & clk_i);
    cov_skip: cover (Loaded & Started & clk_i & ~ClkQ & ~EnQ & D & ~Gated);
  end
endmodule
