// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// The rules of pwm_rules.sv on one of the two PWMs, with software that does anything.  +define+SIFIVE for SiFive's
module pwm_compare(input logic clk, AnyReq, AnyWrite, input logic [7:0] AnyOffset, input logic [31:0] AnyData, output logic ReadyQ);
  logic        reset = 1'b1, Started = 1'b0, Live;
  assign Live = Started & ~reset;
`include "macros.svh"
  logic [2:0]  Resets = 0;                                 // six cycles of reset, so that the flops of the synchronizer, which have none, are 0
  logic        Req = 0, Second = 0, Write = 0;             // an access takes two cycles.  Reads are decided in the first and have their data in the second; writes act at its end
  logic [7:0]  Offset = 0;
  logic [31:0] Data = 0, Loaded, LoadData, LoadDataQ;
  always_ff @(posedge clk) begin
    Resets  <= Resets + 3'(Resets != 7);
    Started <= 1'b1;
    reset   <= Resets < 5;
    Second  <= Req;
    Req     <= 0;
    LoadDataQ <= LoadData;
    if (~Req & ~reset) {Req, Write, Offset, Data} <= {AnyReq, AnyWrite, {AnyOffset[7:2], 2'b00}, AnyData};
  end
  logic [3:0]  Interrupt, Gpio, RuleInterrupt, RuleGpio, InterruptQ;
  logic        Load, Store;
  assign Load  = Req & ~Write;
  assign Store = Second & Write;
`ifdef SIFIVE
`ifdef KNOWN
  localparam CENTER = 1, CARRY = 1;
`else
  `ifndef CENTER
    `define CENTER 0
  `endif
  `ifndef CARRY
    `define CARRY 0
  `endif
  localparam CENTER = `CENTER, CARRY = `CARRY;
`endif
  logic       tl_ok;
  logic [3:0] WrittenQ;                                    // the compare registers that software has written
  pwm_sifive dut(.clk, .reset, .Req, .Second, .Write, .Offset, .Data, .Loaded, .Interrupt, .Gpio, .tl_ok);
  always_ff @(posedge clk) InterruptQ <= reset ? '0 : RuleInterrupt;
  always_ff @(posedge clk)
    if (reset | ~Started) {ReadyQ, WrittenQ} <= '0;
    else if (Store) begin
      if (Offset[7:4] == 2) WrittenQ[Offset[3:2]] <= 1;
      if (Offset == 0)      ReadyQ <= 1;
    end
  `OWN if (Started & ~reset) begin
    own_known:    `ASSUME (~(Req | Second) | Offset inside {8'h00, 8'h08, 8'h10, 8'h20, 8'h24, 8'h28, 8'h2C});      // no reserved register of Table 69
    own_reserved: `ASSUME (~Store | Offset != 0 | Data[23:20] == 0);                                                // SiFive inverts an output with these reserved bits
    own_pwms:     `ASSUME (~Store | Offset != 8'h10);                                                               // SiFive cannot write pwms
    // Table 71 gives only the two enables a value after reset.  So software first writes the four compare registers, and then 0 to pwmcfg
    own_setup:    `ASSUME (ReadyQ | ~(Req | Second) | Write & (Offset[7:4] == 2 | Offset == 0 & WrittenQ == '1 & Data == 0));
  end
`else
  localparam CENTER = 0, CARRY = 0;
  pwm_wally dut(.clk, .reset, .Req, .Second, .Write, .Offset, .Data, .Loaded, .Interrupt, .Gpio);
  assign InterruptQ = RuleInterrupt;
  always_ff @(posedge clk) ReadyQ <= Started & ~reset;
`endif
  pwm_rules #(.KNOWN_CENTER(CENTER), .KNOWN_CARRY(CARRY)) rules(.clk, .reset(reset | ~Started), .Load, .Store, .Offset, .StoreData(Data), .LoadData, .Interrupt(RuleInterrupt), .Gpio(RuleGpio));

  logic ReadyQQ;
  always_ff @(posedge clk) ReadyQQ <= ReadyQ & ~reset;
  `WHEN if (Started & ~reset) begin
    if (Second & ~Write) m_load: assert (Loaded == LoadDataQ);
    if (ReadyQQ) m_interrupt: assert (Interrupt == InterruptQ);                        // SiFive's are one cycle later
    if (ReadyQ)  m_gpio:      assert (Gpio == RuleGpio);
`ifdef SIFIVE
    m_bus:       assert (tl_ok);
`endif
  end
`include "pwm_covers.svh"
`ifndef SIMULATION
  `include "pwm_inv.svh"
`endif
endmodule
