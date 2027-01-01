// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// gpio_compare.sv with random software and pins.  Each episode starts from reset
module gpio_sim #(parameter CYCLES = 2000000) (input logic clk);
  logic        AnyReq = 0, AnyWrite = 0;
  logic [7:0]  AnyOffset = 0;
  logic [31:0] AnyData = 0, In = 0;
  logic [3:0]  Function = 0;
  int          Cycle = 0, Writes = 0, Reads = 0, Speed = 3, Move = 3;
  gpio_compare dut(.*);
  function automatic logic [31:0] data();
    case ($urandom_range(9))
      0: return 0;
      1: return '1;
      2: return 32'hA5;
      3: return 32'hffff0000;
      4: return 32'h40;
      5: return 32'hf;
      6: return 32'hf0;
      7: return 32'h50;
      default: return $urandom;
    endcase
  endfunction
  always_ff @(posedge clk) begin
    Cycle <= Cycle + 1;
    if (Cycle % 64 == 0) begin Speed <= $urandom_range(3); Move <= $urandom_range(5); end
    AnyReq   <= $urandom_range(Speed) == 0;
    AnyWrite <= $urandom_range(2) != 0;
    AnyData  <= data();
    do AnyOffset = 8'(4 * $urandom_range(16)); while (AnyOffset inside {8'h10, 8'h14});
    if ($urandom_range(Move) == 0) In <= $urandom_range(3) == 0 ? data() : In ^ (32'd1 << $urandom_range(31));
    Function <= $urandom_range(3) == 0 ? 4'($urandom) : Function;
    Writes <= Writes + 32'(dut.Store & dut.Live);
    Reads  <= Reads + 32'(dut.Load & dut.Live);
    if (Cycle == CYCLES) begin $display("cycles %0d, reads %0d, writes %0d", Cycle, Reads, Writes); $finish; end
  end
endmodule
