///////////////////////////////////////////
// plic_rules.sv
//
// Purpose: The PLIC, written from the RISC-V Platform-Level Interrupt Controller Specification 1.0.0 and not from the RTL
//
// A component of the CORE-V-WALLY configurable RISC-V project.
// https://github.com/openhwfoundation/cvw
//
// Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
//
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
////////////////////////////////////////////////////////////////////////////////////////////////

// The quotations are from that document.  One word is read or written in a cycle, and a read of claim/complete claims.
// What the document leaves to the platform: SOURCES, 3 bits of priority and of threshold, level-sensitive sources, two contexts,
// and that everything is 0 after reset.

// LATE = 1: the decision is one cycle old when software claims, and when it goes to the threshold.  With LATE = 0 this is the specification of Wally's own proof, without changes
module plic_rules #(parameter SOURCES = 14, LATE = 0) (
  input  logic              clk, reset,
  input  logic [SOURCES:1]  Request,                       // the level of each interrupt source
  input  logic              Load, Store,
  input  logic [25:0]       Offset,                        // in bytes from the base
  input  logic [31:0]       StoreData,
  output logic [31:0]       LoadData,
  output logic              Exists,                        // the document gives the word at Offset a meaning, for these sources and contexts
  output logic [1:0]        Notify                         // the external interrupt pending bit of each context
);
  logic [SOURCES:1][2:0]    Priority;
  logic [SOURCES:1]         Pending;
  logic [SOURCES:1]         Waiting;                       // the gateway waits for the completion message
  logic [1:0][SOURCES:1]    Enable;
  logic [1:0][2:0]          Threshold;

  // "The PLIC core will atomically determine the ID of the highest-priority pending interrupt for the target".  "The priority value 0 is
  // reserved to mean never interrupt".  "Ties [...] are broken by the Interrupt ID; interrupts with the lowest ID have the highest
  // effective priority".  "The claim operation is not affected by the setting of the priority threshold register"
  logic [1:0][31:0]         Best, BestQ, Chosen;
  logic [1:0][2:0]          BestPriority, BestPriorityQ;
  always_ff @(posedge clk) {BestQ, BestPriorityQ} <= reset ? '0 : {Best, BestPriority};
  assign Chosen = LATE ? BestQ : Best;
  always_comb begin
    Best = 0; BestPriority = 0; Notify = 0;
    for (int c = 0; c < 2; c++)
      for (int s = 1; s <= SOURCES; s++)
        if (Pending[s] & Enable[c][s]) begin
          if (Priority[s] > BestPriority[c]) begin Best[c] = s; BestPriority[c] = Priority[s]; end
          // "The PLIC will mask all PLIC interrupts of a priority less than or equal to threshold"
          if (Priority[s] > Threshold[c]) Notify[c] = 1'b1;
        end
    if (LATE) for (int c = 0; c < 2; c++) Notify[c] = BestPriorityQ[c] > Threshold[c];
  end

  // The memory map
  logic                     Claim, Complete, Context;
  always_comb begin
    LoadData = 0; Exists = 1'b0; Claim = 1'b0; Complete = 1'b0; Context = 1'b0;
    for (int s = 1; s <= SOURCES; s++)
      if (Offset == 26'(4*s)) begin LoadData = 32'(Priority[s]); Exists = 1'b1; end
    // "The pending bit for interrupt ID N is stored in bit (N mod 32) of word (N/32)", and bit 0 of word 0 is 0
    if (Offset == 26'h1000)                begin LoadData = 32'({Pending, 1'b0}); Exists = 1'b1; end
    for (int c = 0; c < 2; c++) begin
      if (Offset == 26'(32'h2000 + 32'h80*c))     begin LoadData = 32'({Enable[c], 1'b0}); Exists = 1'b1; end
      if (Offset == 26'(32'h200000 + 32'h1000*c)) begin LoadData = 32'(Threshold[c]);      Exists = 1'b1; end
      if (Offset == 26'(32'h200004 + 32'h1000*c)) begin LoadData = Chosen[c]; Exists = 1'b1; Context = c[0]; Claim = Load; Complete = Store; end
    end
  end

  always_ff @(posedge clk)
    if (reset) {Priority, Pending, Waiting, Enable, Threshold} <= 0;
    else begin
      if (Store) begin
        for (int s = 1; s <= SOURCES; s++) if (Offset == 26'(4*s)) Priority[s] <= StoreData[2:0];
        for (int c = 0; c < 2; c++) begin
          if (Offset == 26'(32'h2000 + 32'h80*c))     Enable[c]    <= StoreData[SOURCES:1];
          if (Offset == 26'(32'h200000 + 32'h1000*c)) Threshold[c] <= StoreData[2:0];
        end
      end
      for (int s = 1; s <= SOURCES; s++) begin
        // "The gateway will convert the first assertion of the interrupt level into an interrupt request, but thereafter the gateway will
        // not forward an additional interrupt request until it receives an interrupt completion message".  A request is not retracted
        if (Request[s] & ~Waiting[s]) Pending[s] <= 1'b1;
        // "A successful claim will also atomically clear the corresponding pending bit"
        if (Claim & Chosen[Context] == s) begin Pending[s] <= 1'b0; Waiting[s] <= 1'b1; end
        // "If the completion ID does not match an interrupt source that is currently enabled for the target, the completion is silently ignored"
        if (Complete & StoreData == s & Enable[Context][s]) Waiting[s] <= 1'b0;
      end
    end
endmodule
