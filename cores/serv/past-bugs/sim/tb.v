// Bench for sim.py: serv_rf_top and mdu_top with a memory of 16 KiB that answers after one cycle or later.  It prints each store, load and fetch.
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
`timescale 1ns/1ns
module tb;
  reg clk = 0, rst = 1, irq = 0, iack = 0, dack = 0;
  reg [31:0] mem[0:4095], irdt, drdt;
  wire [31:0] ia, da, dd, rs1, rs2, mrd;
  wire icyc, dcyc, dwe, mrdy, mval;
  wire [3:0] sel;
  wire [2:0] f3;
  integer i, n = 0, slow = 0, x0 = 0, irqat = -1, irqwait = 0, count = -1, rstat = -1, rstlen = 1, limit = 4000, drop = 0;
  reg ended = 0, done = 0, running = 1;
  always #5 clk = ~clk;
  serv_rf_top #(.RESET_PC(0), .COMPRESSED(1), .MDU(1), .WITH_CSR(1), .W(1)) dut(.clk(clk), .i_rst(rst), .i_timer_irq(irq),
    .o_ibus_adr(ia), .o_ibus_cyc(icyc), .i_ibus_rdt(irdt), .i_ibus_ack(iack), .o_dbus_adr(da), .o_dbus_dat(dd), .o_dbus_sel(sel), .o_dbus_we(dwe),
    .o_dbus_cyc(dcyc), .i_dbus_rdt(drdt), .i_dbus_ack(dack), .o_ext_rs1(rs1), .o_ext_rs2(rs2), .o_ext_funct3(f3), .i_ext_rd(mrd), .i_ext_ready(mrdy), .o_mdu_valid(mval));
  mdu_top mdu(.i_clk(clk), .i_rst(rst), .i_mdu_rs1(rs1), .i_mdu_rs2(rs2), .i_mdu_op(f3), .i_mdu_valid(mval), .o_mdu_ready(mrdy), .o_mdu_rd(mrd));
  initial begin
    if ($value$plusargs("slow=%d", slow));          // cycles that each answer waits
    if ($value$plusargs("x0=%d", x0));              // 1: the memory of x0 holds ones
    if ($value$plusargs("irqat=%h", irqat));        // the interrupt line rises when this address is fetched
    if ($value$plusargs("irqwait=%d", irqwait));    // or so many cycles later
    if ($value$plusargs("drop=%d", drop));          // and falls so many cycles after it rose; 0: at a store to 0x3000
    if ($value$plusargs("rstat=%d", rstat));        // a second reset in this cycle
    if ($value$plusargs("rstlen=%d", rstlen));
    if (rstat < 0) power_up;
    else for (rstat = 8; running; rstat = rstat + 1) power_up;      // one run for each cycle in which the second reset can come
    if (rstat >= 0) $finish;
  end
  // begin again, with the same program and the same values in all registers that reset does not set
  task power_up; begin
    for (i = 0; i < 4096; i = i + 1) mem[i] = 32'h13;
    $readmemh("prog.hex", mem);
    for (i = 0; i < 576; i = i + 1) dut.rf_ram.memory[i] = (i < 16 && x0 == 1) ? 3 : 0;
    dut.cpu.gen_csr.csr.mstatus_mie = 0; dut.cpu.gen_csr.csr.mstatus_mpie = 0; mdu.div_ready = 0;
    dut.cpu.gen_csr.csr.mcause31 = 0; dut.cpu.gen_csr.csr.mcause3_0 = 0; dut.cpu.gen_csr.csr.mie_mtie = 0; dut.cpu.gen_csr.csr.o_new_irq = 0;
    dut.cpu.gen_csr.csr.timer_irq_r = 0;
    // registers without reset: one of the patches may need a start value
    dut.cpu.state.o_cnt = 0; dut.cpu.state.init_done = 0; dut.cpu.state.o_ctrl_jump = 0; dut.cpu.state.gen_cnt_w_eq_1.cnt_lsb = 0; dut.cpu.state.gen_csr.misalign_trap_sync_r = 0;
    dut.cpu.ctrl.o_ibus_adr = 0; dut.rf_ram_if.rgnt = 0; dut.rf_ram_if.rreq_r = 0;
    rst = 1; irq = 0; count = -1; n = 0; ended = 0; done = 0; running = 0;
    $display("RUN");
    repeat (4) @(negedge clk);
    rst = 0;
    if (rstat >= 0) wait (done);
  end endtask
  integer iw = 0, dw = 0;
  always @(posedge clk) begin
    iw <= icyc & ~iack ? iw + 1 : 0; iack <= icyc & ~iack & ~rst & iw >= slow; irdt <= mem[ia[13:2]];
    dw <= dcyc & ~dack ? dw + 1 : 0; dack <= dcyc & ~dack & ~rst & dw >= slow; drdt <= mem[da[13:2]];
    if (~rst & icyc & iack) $display("fetch %h", ia);
    if (~rst & icyc & iack & ia == irqat & count < 0) count <= 0;
    else if (count >= 0) count <= count + 1;
    if (count == irqwait) irq <= 1;
    if (drop != 0 & count == irqwait + drop) irq <= 0;
    if (~rst & dcyc & dack) begin
      if (dwe) begin
        $display("store %h %h %b", da, dd, sel);
        for (i = 0; i < 4; i = i + 1) if (sel[i]) mem[da[13:2]][8*i+:8] <= dd[8*i+:8];
        if (da == 32'h2000) ended = 1;
        if (da == 32'h3000) irq <= 0;
      end else $display("load %h %b", da, sel);
    end
    n <= n + 1;
    if (n > limit & ~ended) begin $display("TIMEOUT"); ended = 1; end
    if (ended & ~done) begin if (rstat < 0) $finish; done <= 1; end
  end
  always @(negedge clk) if (rstat >= 0) begin
    if (n == rstat) begin rst = 1; running = 1; $display("RESET"); end
    if (n == rstat + rstlen) rst = 0;
  end
endmodule
