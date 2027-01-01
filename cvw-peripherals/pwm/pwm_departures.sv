// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Directed runs in which SiFive's PWM does not follow the manual.  CASE 0: one shot without pwmzerocmp.  1: pwmsticky, and 2: pwmdeglitch, in the second half of a cycle in center mode.  3: a write of pwms
module pwm_departures #(parameter CASE = 0) (input logic clk);
  logic        reset = 1, Req = 0, Second = 0, Write = 0;
  logic [7:0]  Offset = 0;
  logic [31:0] Data = 0, Loaded;
  logic [3:0]  Interrupt, Gpio, GpioQ = 0;
  int          Cycle = 0;
`ifdef SIFIVE
  logic tl_ok;
  pwm_sifive dut(.*);
`else
  pwm_wally dut(.*);
`endif
  task automatic wr(input logic [7:0] a, input logic [31:0] d); {Req, Write, Offset, Data} <= {2'b11, a, d}; endtask
  task automatic rd(input logic [7:0] a); {Req, Write, Offset, Data} <= {2'b10, a, 32'd0}; endtask
  always_ff @(posedge clk) begin
    Cycle <= Cycle + 1; reset <= Cycle < 3; Second <= Req; Req <= 0; GpioQ <= Gpio;
    case (Cycle)
      10: wr(8'h20, 32'hffff);
      12: wr(8'h24, CASE inside {1, 2} ? 32'h7000 : 32'hffff);
      14: wr(8'h28, 32'hffff);
      16: wr(8'h2C, 32'hffff);
      18: wr(8'h00, 0);
      20: case (CASE)
            0: wr(8'h00, 32'h2000);                        // pwmenoneshot
            1: wr(8'h00, 32'h0002_1100);                   // pwmenalways, pwmsticky and pwmcmp1center
            2: wr(8'h00, 32'h0002_1400);                   // pwmenalways, pwmdeglitch and pwmcmp1center
            3: wr(8'h10, 32'h1234);
          endcase
      // case 1: pwms = 0x8000 just after the flat top, where the comparator is high, and then 0x9000.  Case 2: 0x9000, where it is low, and then 0x8000
      24: if (CASE == 1) wr(8'h08, 32'h8000); else if (CASE == 2) wr(8'h08, 32'h9000);
      40: if (CASE == 1) wr(8'h08, 32'h9000); else if (CASE == 2) wr(8'h08, 32'h8000); else if (CASE == 3) rd(8'h10);
      60: if (CASE inside {1, 2}) rd(8'h00);
      140000: $finish;
    endcase
    if (CASE == 0 & (Cycle % 1024 == 0 & Cycle > 60000 | Cycle == 139000)) rd(Cycle[10] ? 8'h00 : 8'h08);
    if (CASE != 0 & Second) $display("%0d: %s 0x%h %h", Cycle, Write ? "write" : "read ", Offset, Write ? Data : Loaded);
    if (CASE == 0 & Second & ~Write & (Loaded == 0 | Offset == 0 & Cycle inside {[64000:68000], [130000:134000]} | Cycle > 139000)) $display("%0d: read  0x%h %h", Cycle, Offset, Loaded);
    if (Gpio != GpioQ) $display("%0d: gpio %b", Cycle, Gpio);
  end
endmodule
