// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Random inputs for uart_oc_send.sv and uart_oc_receive.sv
module uart_line_sim #(parameter CYCLES = 40000000) (input logic clk);
  logic       AnyPush = 0, AnyPick = 0, AnySet = 0, AnyPulse = 0, AnyBegin = 0, AnyMove = 0, AnyWrong = 0;
  logic [1:0] AnyKind = 0;
  logic [7:0] AnyData = 0;
  int         Cycle = 0, Rate = 0, Speed = 0, Mode = 0, Results = 0;
`ifdef RECEIVE
  uart_oc_receive dut(.*);
  always_ff @(posedge clk) Results <= Results + 32'(dut.Push);
`elsif WALLY
  logic       AnyRead = 0, AnyWrite = 0;
  logic [2:0] A = 0;
  logic [7:0] Din = 0;
  logic [4:0] Pins = '1;
  int         Kind;
  uart_wally_send #(.REPEAT(1)) dut(.*);
  always_ff @(posedge clk) begin
    Results <= Results + 32'(dut.rules.Mine & dut.rules.End);
    AnyWrite <= 0; AnyRead <= $urandom_range(3) == 0; A <= 3'($urandom); Pins <= 5'($urandom);
    Kind = $urandom_range(Speed == 0 ? 20 : Speed == 1 ? 100 : 1000);
    if (Cycle < 64) case (Cycle)                            // set up: divisor 1, FIFOs on
      10: begin AnyWrite <= 1; A <= 3; Din <= 8'h83; end
      20: begin AnyWrite <= 1; A <= 0; Din <= 8'h01; end
      30: begin AnyWrite <= 1; A <= 3; Din <= 8'h03; end
      40: begin AnyWrite <= 1; A <= 2; Din <= 8'h01; end
      default: ;
    endcase else if (~AnyWrite & ~dut.Write & ~dut.AccessQ) case (Kind)
      0, 1, 2, 3, 4: if (~dut.Lcr[7] & dut.Room & ~dut.Push & Mode != 0) begin AnyWrite <= 1; A <= 0; Din <= AnyData; end        // a character
      5: begin AnyWrite <= 1; A <= 2; Din <= {AnyData[7:3], 3'b001}; end
      6: begin AnyWrite <= 1; A <= 3; Din <= {1'b0, 1'($urandom_range(5) == 0), dut.Lcr[5:0]}; end
      7: if (dut.Quiet & ~dut.Push) begin AnyWrite <= 1; A <= 3; Din <= {1'($urandom), 1'b0, AnyData[5:0]}; end             // another format
      8: if (dut.Lcr[7]) begin AnyWrite <= 1; A <= 0; Din <= 8'($urandom_range(5) == 0 ? 2 : 1); end                               // the divisor
      9: begin AnyWrite <= 1; A <= 4; Din <= {3'd0, 1'($urandom_range(5) == 0), AnyData[3:0]}; end
      10: begin AnyWrite <= 1; A <= 1; Din <= dut.Lcr[7] ? 8'd0 : AnyData; end
      default: ;
    endcase
  end
`else
  uart_oc_send #(.REPEAT(1)) dut(.*);
  always_ff @(posedge clk) Results <= Results + 32'(dut.rules.Mine & dut.rules.End);
`endif
  always_ff @(posedge clk) begin
    Cycle <= Cycle + 1;
    if (Cycle % 4096 == 0) begin Rate <= $urandom_range(3); Speed <= $urandom_range(3); Mode <= $urandom_range(4); end
    AnyPulse <= $urandom_range(Rate) == 0;
    AnyPush  <= $urandom_range(Speed == 0 ? 3 : Speed == 1 ? 100 : 2000) == 0;
    AnyBegin <= $urandom_range(Speed == 0 ? 0 : Speed == 1 ? 10 : 200) == 0;
    AnyMove  <= Mode == 0 | Mode > 1 & $urandom_range(Mode * 4) == 0;
    AnySet   <= $urandom_range(Speed == 0 ? 10 : 100) == 0;
    AnyPick  <= $urandom_range(1) == 0;
    AnyWrong <= $urandom_range(7) == 0;
    AnyKind  <= $urandom_range(2) == 0 ? 2'($urandom) : 2'd0;
    AnyData  <= $urandom_range(4) == 0 ? 8'd0 : 8'($urandom);
    if (Cycle == CYCLES) begin $display("cycles %0d, characters %0d", Cycle, Results); $finish; end
  end
endmodule
