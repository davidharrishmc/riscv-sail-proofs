// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Directed traces of what Rocket Chip's PLIC does outside the conditions of plic_compare.sv, and Wally's beside it
module plic_trace;
  logic        clk = 0;
  always #5 clk = ~clk;
  logic        reset = 1, Req = 0, Second = 0, Write = 0, tl_ok;
  logic [25:0] Offset = 0;
  logic [31:0] Data = 0, LoadedR, LoadedW;
  logic [14:1] Request = 0;
  logic [1:0]  NotifyR, NotifyW;
  int          NotR = 0, NotW = 0;
  plic_sifive rocket(.clk, .reset, .Req, .Second, .Write, .Offset, .Data, .Loaded(LoadedR), .Request, .Notify(NotifyR), .tl_ok);
  plic_wally  wally(.clk, .reset, .Req, .Second, .Write, .Offset, .Data, .Loaded(LoadedW), .Request, .Notify(NotifyW));
  task automatic step(); @(posedge clk); #1; endtask
  task automatic access(logic w, logic [25:0] o, logic [31:0] d, string what);
    Req = 1; Write = w; Offset = o; Data = d; step(); Req = 0; Second = 1; #1;
    if (w) $display("  write %h <- %h  %s", o, d, what); else $display("  read  %h: Rocket Chip %h, Wally %h  %s", o, LoadedR, LoadedW, what);
    step(); Second = 0; repeat (3) step();
  endtask
  task automatic start();                                  // source 10 has priority 3, and context 0 takes it
    reset = 1; Request = 0; repeat (6) step(); reset = 0; repeat (3) step();
    for (int i = 1; i <= 14; i++) access(1, 26'(4 * i), i == 10 ? 3 : 0, "priority");
    access(1, 26'h2000, 32'h400, "enable, context 0"); access(1, 26'h2080, 0, "enable, context 1"); access(1, 26'h200000, 0, "threshold 0"); access(1, 26'h201000, 0, "threshold 1");
  endtask
  initial begin
    repeat (6) step(); reset = 0; repeat (3) step();
    $display("CASE 0: registers after reset, with random values in the flops before it");
    for (int i = 1; i <= 14; i++) begin Req = 1; Write = 0; Offset = 26'(4 * i); step(); Req = 0; Second = 1; #1; NotR += 32'(LoadedR != 0); NotW += 32'(LoadedW != 0); step(); Second = 0; step(); end
    $display("  some priorities are not 0: Rocket Chip %s, Wally %s", NotR != 0 ? "yes" : "no", NotW != 0 ? "yes" : "no");
    $display("CASE 1: a completion of source 10 before its claim"); start();
    Request[10] = 1; repeat (3) step();
    access(1, 26'h200004, 10, "completion, not claimed"); access(0, 26'h200004, 0, "claim"); access(0, 26'h1000, 0, "pending: a second request without a completion?"); access(0, 26'h200004, 0, "claim again");
    $display("CASE 2: a completion with ID 26 = 16 + 10"); start();
    Request[10] = 1; repeat (3) step();
    access(0, 26'h200004, 0, "claim"); access(1, 26'h200004, 26, "completion of source 26, which does not exist"); access(0, 26'h1000, 0, "pending");
    $display("CASE 3: offset 0x400028, for a context that does not exist"); start();
    access(0, 26'h400028, 0, "reserved"); access(1, 26'h400028, 5, "reserved"); access(0, 26'h28, 0, "priority of source 10");
    $finish;
  end
endmodule
