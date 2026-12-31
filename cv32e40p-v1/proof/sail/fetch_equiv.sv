// Purpose: Prove that the official Sail fetch returns the instruction that cv_spec takes from memory
// Adapted from the rv32imc proof of CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

// Combinational: one fetch from any even address in the executable memory of Sail's configuration.  Memory is 8 arbitrary bytes from the PC (memory.sail).
// With FLAT, for config.py flat, all 4 GiB are executable, except where the interrupt generator is.  An instruction may also go on at address 0.
// Together the two leave out nothing.
module fetch_equiv (
  input logic [31:0] AnyRs1, AnyRs2, AnyW0, AnyW1, AnyRes
);
  logic [31:0] PC, Raw;
  logic        Ok, Compressed;

  `include "sail_state.svh"
  sail_toplevel sail_globals(.arg0(SAIL_UNIT), .sail_return(Ok), .*);
  assign PC = in_PC;
  assign Raw = in_w_data[31:0];
  cv_spec spec(.Raw, .PC, .Rs1Val(AnyRs1), .Rs2Val(AnyRs2), .Word0(AnyW0), .Word1(AnyW1), .MulDivRes(AnyRes), .Compressed);

  always_comb begin
    pc_even: assume (~PC[0]);
    window:  assume (in_w_base == PC);
    `ifdef FLAT
    generator: assume (PC > 32'h0100001F | PC < 32'h01000000 - (Compressed ? 32'd1 : 32'd3));     // its registers are not memory
    `else
    memory:  assume (PC < 32'h02000000 - (Compressed ? 32'd1 : 32'd3));       // the executable region; the core has no fetch faults
    `endif
    csrs:    assume (in_misa.bits == 32'h40001104 & (in_mstatus.bits & ~64'h1888) == 0 & in_mstatus.bits[12:11] == 2'b11 & in_cur_privilege == Machine);
    no_exception: assert (~sail_have_exception);
    same:    assert (sail_same & ~HAS_NEXTPC);                                  // the stand-in for fetch in step.sail changes nothing either
    fetched: assert (Ok & out_w_rvc == Compressed & Compressed == (Raw[1:0] != 2'b11));
    word:    assert (out_w_instr == (Compressed ? {16'b0, Raw[15:0]} : Raw));
    cov_split: cover (Ok & PC[1] & ~Compressed);
    `ifdef FLAT
    cov_high:  cover (Ok & PC == 32'h80000002 & ~Compressed);
    cov_wrap:  cover (Ok & PC == 32'hFFFFFFFE & ~Compressed);
    `else
    cov_last:  cover (Ok & PC == 32'h01FFFFFE & Compressed);
    cov_moved: cover (Ok & PC == 32'h01000000 & ~Compressed);     // where the other map has the interrupt generator
    `endif
  end
endmodule
