// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// The rules of gpio_rules.sv on one of the two GPIOs, with software, pins and a hardware function that do anything.  +define+SIFIVE for SiFive's
module gpio_compare(input logic clk, AnyReq, AnyWrite, input logic [7:0] AnyOffset, input logic [31:0] AnyData, In, input logic [3:0] Function);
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
  logic [31:0] Out, OutEnable, RuleOut, RuleEnable;
  logic        Interrupt, RuleInterrupt, InterruptQ;
  logic        Load, Store, Known;
  assign Load  = Req & ~Write;
  assign Store = Second & Write;
  assign Known = Offset <= 8'h40 & Offset != 8'h10 & Offset != 8'h14;       // Table 104 without pue and ds
`ifdef SIFIVE
  localparam LATE = 1, FUNCTION_ENABLES = 1;
  logic        tl_ok;
  logic [31:0] Interrupts, InterruptsQ;
  gpio_sifive dut(.clk, .reset, .Req, .Second, .Write, .Offset, .Data, .Loaded, .In, .Function, .Out, .OutEnable, .Interrupts, .tl_ok);
  assign Interrupt = |Interrupts;
  always_ff @(posedge clk) {InterruptQ, InterruptsQ} <= reset ? '0 : {RuleInterrupt, rules.Enable[0] & rules.Pending[0] | rules.Enable[1] & rules.Pending[1] | rules.Enable[2] & rules.Pending[2] | rules.Enable[3] & rules.Pending[3]};
  `OWN if (Started & ~reset) begin
    own_known: `ASSUME (~(Req | Second) | Known);           // SiFive has pue and ds, and registers that the manual does not name
  end
`else
  localparam LATE = 0, FUNCTION_ENABLES = 0;
  gpio_wally dut(.clk, .reset, .Req, .Second, .Write, .Offset, .Data, .Loaded, .In, .Function, .Out, .OutEnable, .Interrupt);
  assign InterruptQ = RuleInterrupt;
`endif
  gpio_rules #(.LATE(LATE), .FUNCTION_ENABLES(FUNCTION_ENABLES)) rules(.clk, .reset(reset | ~Started), .Load, .Store, .Offset, .StoreData(Data), .LoadData, .In, .Function(32'(Function)),
    .StartSync('0), .StartValue('0), .Out(RuleOut), .OutEnable(RuleEnable), .Interrupt(RuleInterrupt));

  `WHEN if (Started & ~reset) begin
    if (Second & ~Write) m_load: assert (Loaded == LoadDataQ);
    m_out:       assert (Out == RuleOut & OutEnable == RuleEnable);
    m_interrupt: assert (Interrupt == InterruptQ);          // SiFive's are one cycle later
`ifdef SIFIVE
    m_bus:       assert (tl_ok);
    m_each:      assert (Interrupts == InterruptsQ);        // one for each pin
`endif
  end
`include "gpio_covers.svh"
`ifndef SIMULATION
  `include "gpio_inv.svh"
`endif
endmodule
