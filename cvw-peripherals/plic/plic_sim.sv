// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// plic_compare.sv with random software and sources
module plic_sim #(parameter CYCLES = 4000000) (input logic clk);
  logic        AnyReq = 0, AnyWrite = 0, ReadyQ;
  logic [25:0] AnyOffset = 0;
  logic [31:0] AnyData = 0;
  logic [14:1] AnyRequest = 0;
  logic        NextWrite;
  logic [25:0] NextOffset, Context;
  logic [31:0] NextData;
  int          Cycle = 0, Writes = 0, Reads = 0, Speed = 3, Noise = 3, Kind, Show = -1000;
  initial void'($value$plusargs("show=%d", Show));
  plic_compare dut(.*);
  function automatic logic [3:0] held();                   // a source that waits for its completion, or any number
    for (int i = 0; i < 20; i++) begin held = 4'($urandom_range(14, 1)); if (dut.rules.Waiting[held]) return held; end
    return 0;
  endfunction
  always_ff @(posedge clk) begin
    Cycle <= Cycle + 1;
    if (Cycle % 128 == 0) begin Speed <= $urandom_range(3) == 0 ? 0 : $urandom_range(20); Noise <= $urandom_range(60); end
    AnyReq <= 0;
    for (int i = 1; i <= 14; i++) if ($urandom_range(Noise) == 0) AnyRequest[i] <= 1'($urandom);
    if (Cycle >= 8 & ~AnyReq & ~dut.Req & ~dut.Second & $urandom_range(Speed) == 0) begin
      AnyReq <= 1;
      Kind = $urandom_range(11); NextWrite = 1'($urandom); NextData = $urandom; Context = 26'h1000 * 26'(1'($urandom));
      if (Kind < 3)       NextOffset = 26'(4 * $urandom_range(15));
      else if (Kind == 3) NextOffset = 26'h1000;
      else if (Kind == 4) begin NextOffset = 26'h2000 + Context / 32; if ($urandom_range(2) != 0) NextData = 32'hffff; end
      else if (Kind == 5) begin NextOffset = 26'h200000 + Context; if ($urandom_range(2) != 0) NextData = 0; end
      else if (Kind < 9)  begin NextOffset = 26'h200004 + Context; NextWrite = 0; end
      else if (Kind < 11) begin NextOffset = 26'h200004 + Context; NextWrite = 1; NextData = 32'(held());
`ifdef ANY_COMPLETE
        NextData = $urandom_range(14);
`endif
`ifdef ANY_ID
        NextData = NextData | 32'($urandom_range(3)) << 4;
`endif
      end
      else                begin NextOffset = 26'($urandom) & 26'h3ffffc & ~26'($urandom) & ~26'($urandom); if (NextOffset inside {26'h200004, 26'h201004}) NextWrite = 0; end
`ifdef ANY_RANGE
      if ($urandom_range(3) == 0) NextOffset = NextOffset | 26'h400000;
`endif
      AnyOffset <= NextOffset; AnyWrite <= NextWrite; AnyData <= NextData;
    end
    Writes <= Writes + 32'(dut.Store & dut.Live);
    Reads  <= Reads + 32'(dut.Load & dut.Live);
    if (Cycle >= Show & Cycle < Show + 40) $display("%0d: %s %h %h -> %h (%h) | request %b pending %b waiting %b | notify %b (%b)", Cycle, dut.Second ? dut.Write ? "W" : "R" : " ", dut.Offset, dut.Data, dut.Loaded, dut.LATE ? dut.LoadData : dut.LoadDataQ,
      dut.Request, dut.rules.Pending, dut.rules.Waiting, dut.Notify, dut.RuleNotify);
    if (Cycle == CYCLES) begin $display("cycles %0d, reads %0d, writes %0d", Cycle, Reads, Writes); $finish; end
  end
endmodule
