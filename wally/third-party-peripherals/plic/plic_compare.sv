// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// The rules of plic_rules.sv on one of the two PLICs, with software and sources that do anything.  +define+SIFIVE for that of Rocket Chip
module plic_compare(input logic clk, AnyReq, AnyWrite, input logic [25:0] AnyOffset, input logic [31:0] AnyData, input logic [14:1] AnyRequest, output logic ReadyQ = 1'b0);
  logic        reset = 1'b1, Started = 1'b0, Live;
  assign Live = Started & ~reset;
`include "macros.svh"
  logic [2:0]  Resets = 0;
  logic        Req = 0, Second = 0, Write = 0;             // an access takes two cycles
  logic [25:0] Offset = 0;
  logic [31:0] Data = 0, Loaded, LoadData, LoadDataQ;
  logic [4:0]  SetupQ = 0;                                 // the registers that software has written
  logic [25:0] SetupOffset;
  logic [14:1] Request;
  logic [1:0]  Notify, RuleNotify;
  logic        Load, Store, Exists, ClaimQ, SetupDone, SetQ = 1'b0;
`ifdef SIFIVE
  localparam LATE = 1;
  logic        tl_ok;
  assign Load      = Second & ~Write;
  // The registers have no reset.  So software first writes each priority, enable and threshold, in this order
  assign SetupDone = SetupQ == 18;
  assign SetupOffset = SetupQ < 14 ? 26'(4 * (SetupQ + 1)) : SetupQ == 14 ? 26'h2000 : SetupQ == 15 ? 26'h2080 : SetupQ == 16 ? 26'h200000 : 26'h201000;
  assign Request   = AnyRequest;
  plic_sifive dut(.clk, .reset, .Req, .Second, .Write, .Offset, .Data, .Loaded, .Request, .Notify, .tl_ok);
  `OWN if (Live) begin
`ifndef ANY_RANGE
    own_range:    `ASSUME (~(Req | Second) | Offset < 26'h400000);                             // the address range for two contexts
`endif
`ifndef ANY_ID
    own_id:       `ASSUME (~(Req & Write & Offset inside {26'h200004, 26'h201004}) | Data <= 15);     // it looks at 4 bits of a completion ID
`endif
`ifndef ANY_COMPLETE
    // "The PLIC does not check whether the completion ID is the same as the last claim ID for that target".  Rocket Chip then lets the source request again, also when it was not claimed
    own_complete: `ASSUME (~rules.Complete | Data == 0 | Data == 15 | ~rules.Enable[rules.Context][Data[3:0]] | rules.Waiting[Data[3:0]]);
`endif
  end
`else
  localparam LATE = 0;
  assign Load        = Req & ~Write;
  assign SetupDone   = 1'b1;
  assign SetupOffset = '0;
  assign Request     = AnyRequest & 14'b11_1111_0010_0100;     // the sources that the SoC has
  plic_wally dut(.clk, .reset, .Req, .Second, .Write, .Offset, .Data, .Loaded, .Request, .Notify);
`endif
  always_ff @(posedge clk) begin
    Resets  <= Resets + 3'(Resets != 7);
    Started <= 1'b1;
    reset   <= Resets < 5;
    Second  <= Req;
    Req     <= 0;
    LoadDataQ <= LoadData;
    if (~Req & ~reset) {Req, Write, Offset, Data} <= {AnyReq, AnyWrite | ~SetupDone, SetupDone ? {AnyOffset[25:2], 2'b00} : SetupOffset, AnyData};
    if (reset) SetupQ <= 0; else if (~Req & AnyReq & ~SetupDone) SetupQ <= SetupQ + 5'd1;
    SetQ    <= ~reset & Started & SetupDone & (SetQ | Second | ~LATE);      // the last register of the setup has its value
    ReadyQ  <= ~reset & Started & SetQ;                                     // and the decision is made from it
  end
  assign Store = Second & Write;
  plic_rules #(.LATE(LATE)) rules(.clk, .reset(reset | ~Started), .Request, .Load, .Store, .Offset, .StoreData(Data), .LoadData, .Exists, .Notify(RuleNotify));
  always_ff @(posedge clk) ClaimQ <= rules.Claim & Live;

  `WHEN if (Live) begin
    if (Second & ~Write) m_load: assert (Loaded == (LATE ? LoadData : LoadDataQ));          // also 0 for a word without a meaning
    // "The value in an interrupt notification is only guaranteed to hold an EIP value that was valid at some point in the past".  Wally drops it one cycle after a claim
    if (ReadyQ & (LATE | ~ClaimQ)) m_notify: assert (Notify == RuleNotify);
    if (~LATE & ClaimQ) m_notify_late: assert ((Notify & RuleNotify) == RuleNotify);
`ifdef SIFIVE
    m_bus: assert (tl_ok);
`endif
  end
`include "plic_covers.svh"
`ifndef SIMULATION
  `include "plic_inv.svh"
`endif
endmodule
