// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// pwm_compare.sv with random software
module pwm_sim #(parameter CYCLES = 4000000) (input logic clk);
  logic        AnyReq = 0, AnyWrite = 0, ReadyQ;
  logic [7:0]  AnyOffset = 0;
  logic [31:0] AnyData = 0;
  int          Cycle = 0, Writes = 0, Reads = 0, Speed = 3, Setup = 0;
  int          Show = -1000;
  initial void'($value$plusargs("show=%d", Show));
  pwm_compare dut(.clk, .AnyReq, .AnyWrite, .AnyOffset, .AnyData, .ReadyQ);
  function automatic logic [31:0] data(logic [7:0] Offset);
    logic [31:0] d;
    case (Offset)
      8'h00: begin
        d = $urandom & 32'hff0f_3f0f;                      // the reserved bits 23:20 are 0
        if ($urandom_range(2) != 0) d[3:0] = 4'($urandom_range(1));
        if ($urandom_range(1) == 0) d[12] = 1;
        return d;
      end
      8'h08: return $urandom_range(3) == 0 ? $urandom : 32'(17'($urandom_range(20)) - 17'd10) << $urandom_range(15);
      default: return $urandom_range(4) == 0 ? $urandom : $urandom_range(3) == 0 ? 32'hffff - $urandom_range(20) : $urandom_range(20);
    endcase
  endfunction
  always_ff @(posedge clk) begin
    Cycle <= Cycle + 1;
    if (Cycle % 128 == 0) Speed <= $urandom_range(3) == 0 ? 0 : $urandom_range(60);
    AnyReq <= 0;
    if (Cycle < 8 | AnyReq | dut.Req) ;
    else if (Setup < 5) begin                              // the compare registers, and then 0 to pwmcfg
      {AnyReq, AnyWrite} <= 2'b11; Setup <= Setup + 1;
      AnyOffset <= Setup == 4 ? 8'h00 : 8'(8'h20 + 4 * Setup); AnyData <= Setup == 4 ? 0 : data(8'h20);
    end else if (ReadyQ & $urandom_range(Speed) == 0) begin
      AnyOffset = 8'(4 * $urandom_range(11));
      AnyWrite = $urandom_range(2) != 0;
      while (AnyOffset inside {8'h04, 8'h0C, 8'h14, 8'h18, 8'h1C} | AnyWrite & AnyOffset == 8'h10) AnyOffset = 8'(4 * $urandom_range(11));
      AnyReq <= 1; AnyData <= data(AnyOffset);
    end
    Writes <= Writes + 32'(dut.Store & dut.Live);
    Reads  <= Reads + 32'(dut.Load & dut.Live);
    if (Cycle >= Show & Cycle < Show + 40) $display("%0d: %s %h %h -> %h (%h) | config %h count %h compare %h | ip %h (%h) gpio %h (%h)", Cycle, dut.Req ? dut.Write ? "W" : "R" : " ", dut.Offset, dut.Data, dut.Loaded, dut.LoadDataQ, dut.rules.Config, dut.rules.Count, dut.rules.Compare, dut.Interrupt, dut.InterruptQ, dut.Gpio, dut.RuleGpio);
    if (Cycle == CYCLES) begin $display("cycles %0d, reads %0d, writes %0d", Cycle, Reads, Writes); $finish; end
  end
endmodule
