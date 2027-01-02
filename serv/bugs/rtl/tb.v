// Bench for the reproducers of run.sh: serv_rf_top and mdu_top, connected as in servile.v, with a memory that answers after one cycle
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
`timescale 1ns/1ns
module tb;
  integer fast=0; initial if($value$plusargs("fast=%d",fast));   // fast=1: the instruction memory answers in the cycle of the request
  integer log=0, last=-1, rstbus=0, mtie=0; initial begin if($value$plusargs("mtie=%d",mtie)); if($value$plusargs("log=%d",log)); if($value$plusargs("last=%h",last)); if($value$plusargs("rstbus=%d",rstbus)); end
  // log=1: print each fetch.  last: no instruction memory from this address on.  rstbus=1: reset begins while a data request waits.  mtie=1: print mie.MTIE at the fetch of the handler and at the end
  reg clk=0, rst=1, irq=0; always #5 clk=~clk;
  wire [31:0] ia,da,dd; wire icyc,dcyc,dwe; wire [3:0] sel; reg iack=0,dack=0; reg [31:0] irdt,drdt;
  wire [31:0] rs1,rs2,mrd; wire [2:0] f3; wire mrdy,mval;
  reg [31:0] mem[0:1023]; integer i, trig, n=0, rstdiv=0, divx=0, mie0=0; reg fired=0, hit=0;
  serv_rf_top #(.RESET_PC(0),.COMPRESSED(1),.MDU(1),.WITH_CSR(1),.W(1)) dut(.clk(clk),.i_rst(rst),.i_timer_irq(irq),
   .o_ibus_adr(ia),.o_ibus_cyc(icyc),.i_ibus_rdt(fast ? mem[ia[11:2]] : irdt),.i_ibus_ack(fast ? icyc : iack),.o_dbus_adr(da),.o_dbus_dat(dd),.o_dbus_sel(sel),.o_dbus_we(dwe),.o_dbus_cyc(dcyc),
   .i_dbus_rdt(drdt),.i_dbus_ack(dack),.o_ext_rs1(rs1),.o_ext_rs2(rs2),.o_ext_funct3(f3),.i_ext_rd(mrd),.i_ext_ready(mrdy),.o_mdu_valid(mval));
  mdu_top mdu(.i_clk(clk),.i_rst(rst),.i_mdu_rs1(rs1),.i_mdu_rs2(rs2),.i_mdu_op(f3),.i_mdu_valid(mval),.o_mdu_ready(mrdy),.o_mdu_rd(mrd));
  initial begin
    for(i=0;i<1024;i=i+1) mem[i]=32'h13; $readmemh("prog.hex",mem);
    for(i=0;i<576;i=i+1) dut.rf_ram.memory[i]=0;
    if(!$value$plusargs("trig=%h",trig)) trig=-1;
    if($value$plusargs("rstdiv=%d",rstdiv)); if($value$plusargs("divx=%d",divx));
    mdu.div_ready=(divx==2);
    dut.cpu.gen_csr.csr.mstatus_mie=0; dut.cpu.gen_csr.csr.mstatus_mpie=0; if($value$plusargs("mie0=%d",mie0)) dut.cpu.gen_csr.csr.mstatus_mie=mie0;
    repeat(4) @(posedge clk); #1 rst=0;
  end
  always @(posedge clk) begin
    iack <= icyc & !iack & !rst & (ia < $unsigned(last)); irdt <= mem[ia[11:2]]; dack <= dcyc & !dack & !rst; drdt <= mem[da[11:2]];
    if(mtie==1 & icyc & iack & ia==32'h100) $display("  handler, MTIE=%b",dut.cpu.gen_csr.csr.mie_mtie);
    if(mtie==1 & dcyc & dack & dwe & da==32'h2000) $display("  end, MTIE=%b",dut.cpu.gen_csr.csr.mie_mtie);
    if(log==1 & icyc & (fast!=0 | iack)) $display("  fetch [%h]",ia);
    if(!rst & icyc & ia[31:0]==trig & !fired) begin irq<=1; fired<=1; end
    if(dcyc & dack) begin
      if(!dwe) $display("  bus read  %h sel %b",da,sel);
      else if(da==32'h1000) irq<=0;
      else begin $display("  store [%h] = %h",da,dd); if(da==32'h2000) $finish; end end
    n<=n+1; if(n>40000) begin $display("  TIMEOUT"); $finish; end
  end
  always @(negedge clk) if(rstdiv==1 & mrdy & f3[2] & !hit) begin hit=1; rst=1; $display("  reset again, 4 cycles, in the cycle with div ready"); repeat(4) @(negedge clk); rst=0; end
    else if(rstdiv==2 & mval & f3[2] & !hit) begin hit=1; rst=1; $display("  control: reset again earlier in the division"); repeat(4) @(negedge clk); rst=0; end
  always @(negedge clk) if(rstbus==1 & dcyc & !hit) begin hit=1; rst=1; #1 $display("  first cycle of reset: request %b",dcyc);
    repeat(3) begin @(negedge clk); $display("  later cycle of reset: request %b",dcyc); end rst=0; end
endmodule
