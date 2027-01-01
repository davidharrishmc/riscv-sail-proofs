// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// How long CS stays active after the last edge at which the device samples, when software ends a hold (sckcs = 1) at any time around the end of the last frame.
// No rule is used here: only the pins and a counter.  One run for each polarity, phase, divisor and time of the write
module spi_release #(parameter int KIND = 0) (input logic clk);                // the write that ends the hold: 0 csmode = AUTO, 1 csid = 1, 2 csdef[0] = 0
  logic        reset = 1, Req = 0, Second = 0, Write = 0, sck, mosi, miso, irq;
  logic [7:0]  Offset = 0;
  logic [31:0] Data = 0, Loaded;
  logic [3:0]  cs;
  int          Cycle = 0, Mode = 0, Big = 0, Delay = 0, Step = 0, Samples = 0, Since = 0, SinceEdge = 0, Edges = 0, Div, Before = 0;
  int          MinS, MinE, AtS, Cut, Runs, CutS;
  logic        SckQ = 0, Started = 0, Released = 0;
  logic [3:0]  CsQ = '1;
  logic        Pol, Pha;
  assign {Pol, Pha} = 2'(Mode);
  assign Div  = Big == 1 ? 24 : 4;
  assign miso = 0;
  // the software: seven writes, a byte, and then the write that ends the hold
  localparam int N = 7;
  logic [7:0]  Adr [0:N-1];
  logic [31:0] Val [0:N-1];
  always_comb begin
    Adr = '{8'h00, 8'h04, 8'h28, 8'h2C, 8'h40, 8'h18, 8'h48};
    Val = '{Div, {30'd0, Pol, Pha}, 32'h00010001, 32'h00000001, 32'h00080000, 32'd2, 32'hA5};
  end
  logic Sending = 0;
  int   Wait = 0;
  logic Edge, Leading, Sample;
  assign Edge    = Sending & sck != SckQ;
  assign Leading = Edge & ~Edges[0];
  assign Sample  = Edge & (Leading ^ Pha);
  initial begin MinS = 1 << 30; MinE = 1 << 30; AtS = 0; Cut = 0; CutS = 0; Runs = 0; end
  always_ff @(posedge clk) begin
    Cycle  <= Cycle + 1;
    reset  <= Cycle < 3;
    Second <= Req;
    Req    <= 0;
    SckQ   <= sck;  CsQ <= cs;
    if (Cycle > 5 & ~Req & ~Second & Step < N) begin
      if (Step < N - 1 | Wait == 8 * (Div + 1)) begin {Req, Write, Offset, Data} <= {2'b11, Adr[Step], Val[Step]}; Step <= Step + 1; end
      else Wait <= Wait + 1;
      if (Step == N - 1 & Wait == 8 * (Div + 1)) Sending <= 1;
    end
    if (Sending) Before <= Before + 1;
    if (Sending & Before == Delay & ~Req) {Req, Write, Offset, Data} <= {2'b11, KIND == 0 ? 8'h18 : KIND == 1 ? 8'h10 : 8'h14, KIND == 0 ? 32'd0 : KIND == 1 ? 32'd1 : 32'hE};
    if (Edge)   begin Edges <= Edges + 1; SinceEdge <= 1; end else SinceEdge <= SinceEdge + 1;
    if (Sample) begin Samples <= Samples + 1; Since <= 1; end else Since <= Since + 1;
    if (Sending & cs[0] & ~CsQ[0] & ~Released) begin
      Released <= 1;
      if (Samples + 32'(Sample) == 8) begin
        if ((Sample ? 0 : Since) < MinS) begin MinS <= Sample ? 0 : Since; AtS <= Delay; end
        if (Edges + 32'(Edge) == 16 & (Edge ? 0 : SinceEdge) < MinE) MinE <= Edge ? 0 : SinceEdge;
      end else if (Samples > 0) begin Cut <= Cut + 1; CutS <= Samples; end
    end
    if (Cycle == 60 * (Div + 1)) begin                     // the next run
      Runs <= Runs + 32'(Released);
      {Cycle, Step, Samples, Since, SinceEdge, Edges, Before, Wait} <= '0; Sending <= 0; Released <= 0; reset <= 1; Delay <= Delay + 1;
      if (Delay == 24 * (Div + 1)) begin
        $display("pol %b pha %b sckdiv %2d: %0d writes; released before the 8th sample in %0d; least time from the last sample %0d cycles = %.2f periods of SCK (write at %0d); from the last edge %0d cycles%s",
          Pol, Pha, Div, Runs + 32'(Released), Cut, MinS, real'(MinS) / (2 * (Div + 1)), AtS, MinE == 1 << 30 ? 0 : MinE, MinE == 1 << 30 ? " (never after it)" : "");
        Delay <= 0; MinS <= 1 << 30; MinE <= 1 << 30; Cut <= 0; Runs <= 0;
        if (Mode == 3) begin Mode <= 0; Big <= Big + 1; if (Big == 1) $finish; end else Mode <= Mode + 1;
      end
    end
  end
`ifdef SIFIVE
  logic tl_ok;
  spi_sifive dut(.*);
`else
  spi_wally dut(.*);
`endif
endmodule
