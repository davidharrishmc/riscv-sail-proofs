///////////////////////////////////////////
// div_model.sv
//
// Purpose: Takes the place of src/mdu/div.sv: keeps the operands and returns an arbitrary quotient and remainder for them
//
// A component of the CORE-V-WALLY configurable RISC-V project.
// https://github.com/openhwgroup/cvw
//
// Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
//
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
////////////////////////////////////////////////////////////////////////////////////////////////

// The states are those of the RTL, but BUSY may last any number of cycles from 0 to XLEN/IDIV_BITSPERCYCLE.
// The core proof shows that A, B and Signed are the specified operands when the result is used.
// ../units proves that the RTL quotient and remainder are the right ones for A, B and Signed.

module div_model import cvw::*; #(parameter cvw_t P) (
  input  logic              clk, reset, StallM, FlushE, IntDivE, DivSignedE, W64E,
  input  logic [P.XLEN-1:0] ForwardedSrcAE, ForwardedSrcBE,
  output logic              DivBusyE,
  output logic [P.XLEN-1:0] QuotM, RemM);

  localparam logic [1:0] IDLE = 2'd0, BUSY = 2'd1, DONE = 2'd2;
  localparam logic [5:0] LAST = 6'(P.XLEN/P.IDIV_BITSPERCYCLE);

  logic [1:0]          state;
  logic [5:0]          step;
  logic                DivStartE, AnyEnd, AnyBusy, Signed, Finished;   // Finished: the result is that of A, B and Signed
  logic                Known = 1'b0;    // there has been a reset.  Before it, the divider may do anything
  logic                New;             // it was busy in the last cycle: any result, which stays until it is busy again
  logic [P.XLEN-1:0]   A, B;
  logic [2*P.XLEN-1:0] AnyResult, Held;

  assign DivStartE = IntDivE & state == IDLE & ~StallM;
  assign DivBusyE  = Known ? state == BUSY | DivStartE : AnyBusy;

  always_ff @(posedge clk) begin
    Known <= Known | reset;
    New   <= DivBusyE | ~Known;
    Held  <= {QuotM, RemM};
  end
  always_ff @(posedge clk)
    if (reset | FlushE & ~StallM)                                   state <= IDLE;
    else if (DivStartE) begin                                       state <= AnyEnd ? DONE : BUSY; step <= 6'd1; end
    else if (state == BUSY) begin if (AnyEnd | step == LAST)        state <= DONE; step <= step + 6'd1; end
    else if (state == DONE & ~StallM)                               state <= IDLE;

  div_operands #(P.XLEN) operands(.Start(DivStartE), .Done(state == DONE), .*);
  assign {QuotM, RemM} = New ? AnyResult : Held;

  any #(1)        anyend(AnyEnd);
  any #(1)        anybusy(AnyBusy);
  any #(2*P.XLEN) anyresult(AnyResult);
endmodule
