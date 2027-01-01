// Purpose: Prove loads and stores of cve2_spec, aligned and misaligned, against Sail
// Adapted from the rv32imc proof of CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Origin: cv32e40p-v1/proof/sail/access_equiv.sv, adapted to cve2

// Combinational: one load or store from any state.  Sail's memory is the two arbitrary words that the access may touch (memory.sail).
// Sail splits a misaligned access into several operations; the specification makes one, on one or two words.
// Err0, Err1: the bus answers the transfer of the first or of the second word with an error.  Sail then has to end in the access fault that
// cve2_priv is told, and a store has to have written what Sail writes before it.
module access_equiv (
  input logic [31:0] Instr, AnyRes,
  input logic        Err0, Err1
);
  logic [31:0] PC, MemAdr, AccAdr, RdVal, XIn[32], XOut[32], Last;
  logic [31:0] NextPC;
  logic        Illegal, Load, Store, Cross, RdWrite, Ok, Device, Region, AccErr, Jump, Branch, MulDiv, Sys, Csr, Fence;
  logic [4:0]  Rd;
  logic [7:0]  Strb;
  logic [63:0] StoreData, Mask;

  `include "sail_state.svh"
  sail_toplevel sail_globals(.arg0(Instr), .sail_return(Ok), .*);
  assign XIn[0]  = '0;
  assign XOut[0] = '0;
  assign {XIn[1], XOut[1]} = {in_x1, out_x1};
  assign {XIn[2], XOut[2]} = {in_x2, out_x2};
  assign {XIn[3], XOut[3]} = {in_x3, out_x3};
  assign {XIn[4], XOut[4]} = {in_x4, out_x4};
  assign {XIn[5], XOut[5]} = {in_x5, out_x5};
  assign {XIn[6], XOut[6]} = {in_x6, out_x6};
  assign {XIn[7], XOut[7]} = {in_x7, out_x7};
  assign {XIn[8], XOut[8]} = {in_x8, out_x8};
  assign {XIn[9], XOut[9]} = {in_x9, out_x9};
  assign {XIn[10], XOut[10]} = {in_x10, out_x10};
  assign {XIn[11], XOut[11]} = {in_x11, out_x11};
  assign {XIn[12], XOut[12]} = {in_x12, out_x12};
  assign {XIn[13], XOut[13]} = {in_x13, out_x13};
  assign {XIn[14], XOut[14]} = {in_x14, out_x14};
  assign {XIn[15], XOut[15]} = {in_x15, out_x15};
  assign {XIn[16], XOut[16]} = {in_x16, out_x16};
  assign {XIn[17], XOut[17]} = {in_x17, out_x17};
  assign {XIn[18], XOut[18]} = {in_x18, out_x18};
  assign {XIn[19], XOut[19]} = {in_x19, out_x19};
  assign {XIn[20], XOut[20]} = {in_x20, out_x20};
  assign {XIn[21], XOut[21]} = {in_x21, out_x21};
  assign {XIn[22], XOut[22]} = {in_x22, out_x22};
  assign {XIn[23], XOut[23]} = {in_x23, out_x23};
  assign {XIn[24], XOut[24]} = {in_x24, out_x24};
  assign {XIn[25], XOut[25]} = {in_x25, out_x25};
  assign {XIn[26], XOut[26]} = {in_x26, out_x26};
  assign {XIn[27], XOut[27]} = {in_x27, out_x27};
  assign {XIn[28], XOut[28]} = {in_x28, out_x28};
  assign {XIn[29], XOut[29]} = {in_x29, out_x29};
  assign {XIn[30], XOut[30]} = {in_x30, out_x30};
  assign {XIn[31], XOut[31]} = {in_x31, out_x31};
  assign PC = in_PC;
  cve2_spec spec(.Raw(Instr), .PC, .Rs1Val(XIn[Instr[19:15]]), .Rs2Val(XIn[Instr[24:20]]), .Word0(in_w_data[31:0]), .Word1(in_w_data[63:32]),
    .MulDivRes(AnyRes), .Illegal, .Load, .Store, .MemAdr, .Cross, .Strb, .StoreData, .Rd, .RdVal, .RdWrite,
    .NextPC, .Jump, .Branch, .MulDiv, .Sys, .Csr, .Fence);

  cve2_fault fault(.Err0, .Err1, .Cross, .MemAdr, .AccErr, .AccAdr);

  assign Last   = MemAdr + (Instr[13:12] == 2'b00 ? 32'd0 : Instr[13:12] == 2'b01 ? 32'd1 : 32'd3);
  `ifdef FLAT
  // config.py flat: one region of 4 GiB, and only the interrupt generator answers.  Sail refuses only an access that goes on at address 0.
  assign Device = Last >= 32'h01000000 & MemAdr <= 32'h0100001F;
  assign Region = Last >= MemAdr;
  `else
  // Sail's own devices: CLINT and interrupt generator
  assign Device = (Last >= 32'h02000000 & MemAdr <= 32'h020BFFFF) | (Last >= 32'h0C000000 & MemAdr <= 32'h0C00001F);
  // Sail refuses an access that lies in two of its regions, or outside of them, at 0x10000000 or above
  assign Region = Last >= MemAdr & Last[31:28] == 0 & (MemAdr[31:25] == 0) == (Last[31:25] == 0);
  `endif
  logic Silent, Refused, NoFault;      // where there is no claim on some results.  For ../common/determined.py
  assign Silent  = Device;
  assign Refused = ~Region;
  assign NoFault = ~(Region & AccErr);
  always_comb begin
    // Only 32-bit loads and stores.  decode_equiv.sv proves which words those are; compressed ones expand to them.
    data_word: assume ((Load | Store) & ~Illegal & Instr[1:0] == 2'b11);
    // step_equiv.sv proves that no instruction changes these
    csrs: assume ((in_mstatus.bits & ~64'h1888) == 0 & in_mstatus.bits[12:11] == 2'b11 & in_cur_privilege == Machine);
    window: assume (in_w_base == {MemAdr[31:2], 2'b00});
    bus:    assume (in_w_err == {{4{Err1}}, {4{Err0}}});
  end
  for (genvar i = 0; i < 8; i++) assign Mask[8*i+:8] = {8{out_w_strb[i]}};

  always_comb begin
    if (~Device) begin
      no_exception: assert (~sail_have_exception);
      retires: assert (Ok == (Region & ~AccErr));
      same:    assert (sail_same);                              // no CSR or other state changes
      // the next PC is the one that try_step sets before it executes the instruction
      next_pc: assert (~HAS_NEXTPC & NextPC == PC + 32'd4 & ~Jump & ~Branch & ~MulDiv & ~Sys & ~Csr & ~Fence);
      if (Region) begin
        // the access fault: cause and mtval are Sail's, and step.sail has the rest of this trap
        if (AccErr) fault_ctx: assert (out_w_cause == (Store ? 5'd7 : 5'd5) & out_w_tval == AccAdr & out_w_plain);
        else        ram:       assert (out_w_ram);
        // Sail stops at the word that fails; the core also makes the transfer of the second word when the first one has failed
        same_st: assert (out_w_strb == (~Store | Err0 ? 8'b0 : AccErr ? {4'b0, Strb[3:0]} : Strb));
        st_data: assert (((out_w_write ^ StoreData) & Mask) == 0);
      end
      `ifndef FLAT
      // outside of Sail's regions: what the core does if the bus answers with an error there
      if (MemAdr[31:28] != 0 & Last >= MemAdr & Err0) unmapped:
        assert (~Ok & out_w_cause == (Store ? 5'd7 : 5'd5) & out_w_tval == AccAdr & out_w_plain & out_w_strb == 0);
      `endif
    end
    cov_load:   cover (Ok & Load & ~Device & Cross & MemAdr[1:0] == 2'b11 & RdWrite & RdVal[31]);
    cov_store:  cover (Ok & Store & ~Device & Cross & MemAdr[1:0] == 2'b01);
    cov_half:   cover (Ok & Store & ~Device & ~Cross & MemAdr[0]);
    cov_region: cover (~Region & ~Ok & ~Device);
    cov_err:    cover (~Ok & Region & ~Device & Load & ~Cross & MemAdr[1:0] == 2'b01 & Err0);
    cov_first:  cover (~Ok & Region & ~Device & Store & Cross & Err0 & ~Err1);
    cov_second: cover (~Ok & Region & ~Device & Store & Cross & ~Err0 & Err1 & out_w_strb == 8'b00001110);
    cov_unused: cover (Ok & Region & ~Device & ~Cross & Err1);   // there is no second transfer
    `ifdef FLAT
    cov_clint:  cover (Ok & Store & MemAdr == 32'h02000000);
    cov_across: cover (Ok & Load & Cross & MemAdr == 32'h01FFFFFE);
    cov_sig:    cover (Ok & Load & MemAdr == 32'h0C000000);
    `else
    cov_moved:  cover (Ok & Store & MemAdr == 32'h01000004);     // where the other map has the interrupt generator
    cov_out:    cover (~Ok & Store & MemAdr == 32'h80000001 & Err0);
    `endif
  end
  for (genvar i = 1; i < 32; i++) begin : regs
    always_comb if (~Device) eq_reg: assert (XOut[i] == ((Ok & RdWrite & Rd == i) ? RdVal : XIn[i]));
  end
endmodule
