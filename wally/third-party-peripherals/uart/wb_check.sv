// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// The Wishbone side of the OpenCores UART (uart_wb.v) by itself: what uart_random.sv assumes of the register port of uart_regs.v.
// Any master with classic cycles: it holds its request until the acknowledge.  Any answers of the registers.
module wb_check(input logic clk, input logic AnyStart, AnyWe, input logic [2:0] AnyAdr, input logic [7:0] AnyDat, input logic [7:0] Answer);
  logic       reset = 1, Stb = 0, We = 0, Ack, we_o, re_o;
  logic [2:0] Adr = 0, adr_int;
  logic [7:0] Dat = 0, dat_o, dat8_i;
  uart_wb dut(.clk, .wb_rst_i(reset), .wb_we_i(We), .wb_stb_i(Stb), .wb_cyc_i(Stb), .wb_ack_o(Ack), .wb_adr_i(Adr), .wb_adr_int(adr_int), .wb_dat_i(Dat), .wb_dat_o(dat_o), .wb_dat8_i(dat8_i), .wb_dat8_o(Answer),
              .wb_dat32_o(32'b0), .wb_sel_i(4'hf), .we_o, .re_o);
  logic       Access, AccessQ = 0, WeQ = 0, DoneQ = 0;
  logic [2:0] AdrQ = 0;
  logic [7:0] DatQ = 0, AnswerQ = 0;
  logic [1:0] Age = 3;                                     // cycles since the last access, up to 3
  assign Access = we_o | re_o;
  always_ff @(posedge clk) begin
    reset <= 0;
    if (Ack) begin Stb <= AnyStart; if (AnyStart) {We, Adr, Dat} <= {AnyWe, AnyAdr, AnyDat}; end
    else if (~Stb) begin Stb <= AnyStart; {We, Adr, Dat} <= {AnyWe, AnyAdr, AnyDat}; end
    {AccessQ, WeQ, AdrQ, DatQ, AnswerQ} <= {Access & ~reset, we_o, adr_int, dat8_i, Answer};
    Age   <= Access ? 0 : Age + 2'(Age != 3);
    DoneQ <= reset ? 0 : Access ? 1 : Ack ? 0 : DoneQ;
  end
  always_comb if (~reset) begin
    if (Access) begin
      thm_right: assert (Stb & we_o == We & re_o == ~We & adr_int == Adr & (re_o | dat8_i == Dat));     // the access of the master
      thm_once:  assert (~DoneQ & ~Ack);                   // once for each request
      thm_apart: assert (Age == 3);                        // never in the 3 cycles after another one
    end
    thm_ack:     assert (Ack == AccessQ);                  // the acknowledge comes one cycle later
    if (Ack & ~WeQ) thm_data: assert (dat_o == AnswerQ);   // with what the registers answered in the cycle of the access
    if (AccessQ) thm_stable: assert (adr_int == AdrQ & dat8_i == DatQ);      // the address and the data stay for one more cycle
    // helper invariants
    inv_state: assert (dut.wre == (dut.wbstate == 0) & DoneQ == (dut.wbstate == 1) & AccessQ == DoneQ & Age == (dut.wbstate == 0 ? 2'd3 : 2'(dut.wbstate - 1)));
    if (DoneQ) inv_held: assert (Stb);
    if (dut.wbstate inside {0, 3} & dut.wb_stb_is) inv_request: assert (Stb & dut.wb_we_is == We & dut.wb_adr_is == Adr & dut.wb_dat_is == Dat);
    inv_cyc:   assert (dut.wb_cyc_is == dut.wb_stb_is);
    cov_read:  cover (Ack & ~WeQ & dat_o == 8'h5a);
    cov_write: cover (Access & We & Age == 3 & Dat == 8'h42);
  end
endmodule
