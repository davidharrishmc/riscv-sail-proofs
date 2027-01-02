// Purpose: Prove that the official Sail fetch returns the instruction that cve2_spec takes from memory
// Adapted from the rv32imc proof of CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Origin: cv32e40p-v1/proof/sail/fetch_equiv.sv, adapted to cve2

// Combinational: one fetch from any even address.  Memory is 8 arbitrary bytes from the PC (memory.sail).
// Bus0, Bus1: the bus answers the fetch of the word that contains the PC, or of the next one, with an error.
// Err0, Err1 are the words that fail for Sail: these, and those outside of the memory that Sail may execute, below 0x02000000 in ACT's map.
// With FLAT, for config.py flat, all 4 GiB are executable, except where the interrupt generator is.
module fetch_equiv (
  input logic [31:0] AnyRs1, AnyRs2, AnyW0, AnyW1, AnyRes,
  input logic        Bus0, Bus1
);
  logic [31:0] PC, PC2, Raw;
  logic        Ok, Compressed, Err0, Err1, FetchErr, FetchErr2;

  `include "sail_state.svh"
  sail_toplevel sail_globals(.arg0(SAIL_UNIT), .sail_return(Ok), .*);
  assign PC  = in_PC;
  assign PC2 = PC + 32'd2;
  assign Raw = in_w_data[31:0];
  cve2_spec spec(.Raw, .PC, .Rs1Val(AnyRs1), .Rs2Val(AnyRs2), .Word0(AnyW0), .Word1(AnyW1), .MulDivRes(AnyRes), .Compressed);

  `ifdef FLAT
  assign {Err0, Err1} = {Bus0, Bus1};
  `else
  assign Err0 = Bus0 | PC[31:25] != 0;
  assign Err1 = Bus1 | PC2[31:25] != 0;
  `endif
  // what thm_fetch in ../core/cve2_refine.sv says about ErrD and Err2D, for the word that it tracks
  assign FetchErr  = Err0 | FetchErr2;
  assign FetchErr2 = ~Err0 & Err1 & PC[1] & ~Compressed;

  logic Fetched;                       // no claim on the fault here.  For ../common/determined.py
  assign Fetched = ~FetchErr;

  always_comb begin
    pc_even: assume (~PC[0]);
    window:  assume (in_w_base == PC);
    bus:     assume (in_w_err[3:0] == {{2{PC[1] ? Bus1 : Bus0}}, {2{Bus0}}});
    `ifdef FLAT
    generator: assume (PC > 32'h0100001F | PC < 32'h01000000 - (Compressed ? 32'd1 : 32'd3));     // its registers are not memory
    `endif
    csrs:    assume (in_misa.bits == 32'h40001104 & (in_mstatus.bits & ~64'h1888) == 0 & in_mstatus.bits[12:11] == 2'b11 & in_cur_privilege == Machine);
    no_exception: assert (~sail_have_exception);
    same:    assert (sail_same & ~HAS_NEXTPC);                                  // the stand-in for fetch in step.sail changes nothing either
    fetched: assert (Ok == ~FetchErr);
    if (~FetchErr) begin
      size:  assert (out_w_rvc == Compressed & Compressed == (Raw[1:0] != 2'b11));
      word:  assert (out_w_instr == (Compressed ? {16'b0, Raw[15:0]} : Raw));
    end else
      fault_ctx: assert (out_w_cause == 5'd1 & out_w_tval == (FetchErr2 ? PC2 : PC) & out_w_plain);
    cov_split:  cover (Ok & PC[1] & ~Compressed);
    cov_err:    cover (~Ok & ~PC[1] & Bus0);
    cov_second: cover (~Ok & FetchErr2 & Bus1);
    cov_spare:  cover (Ok & PC[1] & Compressed & Bus1);                         // the half that fails is not needed
    `ifdef FLAT
    cov_high:  cover (Ok & PC == 32'h80000002 & ~Compressed);
    cov_wrap:  cover (Ok & PC == 32'hFFFFFFFE & ~Compressed);
    `else
    cov_last:  cover (Ok & PC == 32'h01FFFFFE & Compressed);
    cov_over:  cover (~Ok & PC == 32'h01FFFFFE & ~Compressed & FetchErr2);
    cov_moved: cover (Ok & PC == 32'h01000000 & ~Compressed);     // where the other map has the interrupt generator
    `endif
  end
endmodule
