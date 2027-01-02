// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// The rules of spi_manual.sv on one of the two controllers in simulation, with random software and a random device.  +define+SIFIVE for SiFive's
// Each episode starts from reset.  An episode in which software broke a condition ends there, and is not counted
module spi_random #(parameter EPISODES = 2000, LENGTH = 4000) (input logic clk);
  logic        reset = 1, Started = 0, Req = 0, Second = 0, Write = 0, miso, Pick = 0;
  logic [7:0]  Offset = 0;
  logic [31:0] Data = 0, Loaded;
  logic        sck, mosi, irq, Shift, Allowed, Kept, MisoNext = 0, MisoQ = 0;
  logic [3:0]  cs;
  int          Episode = 0, Cycle = 0, Kind, Speed = 0, Broken = 0, Frames = 0;
  assign miso = Shift ? MisoNext : MisoQ;
  function automatic logic [7:0] delay(); return
`ifdef TIGHT                                                   // short delays
    8'($urandom_range(1));
  endfunction
  function automatic logic [7:0] delay_any(); return
`endif
    $urandom_range(9) == 0 ? 8'($urandom_range(15)) : 8'($urandom_range(3)); endfunction
  int Frame;                                               // which register is written during a frame
`ifdef ONLY
  assign Frame = `ONLY == 0 ? 0 : `ONLY == 4 ? 1 : `ONLY == 16 ? 2 : `ONLY == 20 ? 3 : `ONLY == 24 ? 4 : `ONLY == 40 ? 5 : `ONLY == 44 ? 6 : 7;
`else
  always_ff @(posedge clk) Frame <= $urandom_range(7);
`endif
  logic May, Early, OnlyFrame;                                    // the next access may write a setting
  always_comb begin
    Early = rules.PendingQ == 0 & ~rules.InFrame & ~rules.Edge & rules.QuietQ == {rules.Waits + 11'd4, rules.FDiv};                       // the access acts in the first cycle of rest
    May = rules.RestQ | Early; OnlyFrame = 0;
`ifdef ENV_HOLD
    May |= rules.HoldOk;
`endif
`ifdef ENV_FRAME
`ifdef GAP
    OnlyFrame = ~rules.RestQ;
`else
`ifdef LAST_FRAME
    OnlyFrame = rules.InFrame & rules.PendingQ == 1 &
`else
    OnlyFrame = rules.InFrame & 32'(rules.CountQ) + `BEFORE + 3 < 2 * 32'(rules.FLenQ) &
`endif
      32'(rules.CountQ) + 3 < 2 * 32'(rules.FLenQ);
`endif
    May |= OnlyFrame;
`endif
  end
  always_ff @(posedge clk) begin
    Cycle    <= Cycle + 1;
    Started  <= 1;
    reset    <= Cycle < 3;
    Second   <= Req;
    Req      <= 0;
    MisoQ    <= miso;
    MisoNext <= 1'($urandom);
`ifdef GAP                                                     // the fastest clock, where one cycle between two frames matters, and every second byte is followed
    Pick     <= 1'($urandom);
`else
    Pick     <= $urandom_range(7) == 0;
`endif
    if (Cycle == 0) Speed <= $urandom_range(3);
`ifdef GAP
    if (Cycle == 4) begin Req <= 1; Write <= 1; Offset <= 8'h00; Data <= MIN_DIV; end
`endif
    if (~Req & ~reset & Cycle > 4 & $urandom_range(Speed == 0 ? 0 : Speed == 1 ? 3 : Speed == 2 ? 20 : 60) == 0) begin
      Kind = $urandom_range(15);
      if (rules.RestQ & rules.OffQ.Halves <= {2'b0, rules.InterCs, 1'b0} & rules.WriteQ.Halves < 20 & $urandom_range(1) == 0) Kind = rules.Mode == 0 ? $urandom_range(17, 16) : 17;       // a hold has just ended
      if (rules.RestQ & rules.HeldQ & $urandom_range(3) == 0) Kind = 18;
      Req <= 1; Write <= 1; Offset <= 8'h48; Data <= {24'd0, 8'($urandom)};
      if (Kind < 4) begin {Write, Offset} <= {1'b0, 8'h4C}; end
      else if (Kind < 6) begin Write <= 0; Offset <= 8'($urandom_range(29)) << 2; end
      else if (Kind == 16) begin Offset <= 8'h00; Data <= $urandom_range(6, MIN_DIV); end
      else if (Kind == 18) case ($urandom_range(2))
        0: begin Offset <= 8'h18; Data <= 0; end
        1: begin Offset <= 8'h10; Data <= $urandom_range(3); end
        2: begin Offset <= 8'h14; Data <= $urandom_range(15); end
      endcase
      else if (Kind < 7) case ($urandom_range(2))
        0: begin Offset <= 8'h50; Data <= $urandom_range(7); end
        1: begin Offset <= 8'h54; Data <= $urandom_range(7); end
        2: begin Offset <= 8'h70; Data <= $urandom_range(3); end
      endcase
      else if (Kind < 12 & May) case (rules.RestQ | Early ? $urandom_range(7) : OnlyFrame ? Frame : $urandom_range(4, 2))
`ifdef GAP
        0: begin Offset <= 8'h00; Data <= MIN_DIV + $urandom_range(3) / 3; end
`else
        0: begin Offset <= 8'h00; Data <= $urandom_range(3) == 0 ? $urandom_range(40, MIN_DIV) : $urandom_range(4, MIN_DIV); end
`endif
        1: begin Offset <= 8'h04; Data <= $urandom_range(3); end
        2: begin Offset <= 8'h10; Data <= $urandom_range(3); end
        3: begin Offset <= 8'h14; Data <= $urandom_range(15); end
`ifdef AUTO
        4: begin Offset <= 8'h18; Data <= 0; end
`else
        4: begin Offset <= 8'h18; Data <= $urandom_range(3) == 0 ? 3 : $urandom_range(1) * 2; end
`endif
        5: begin Offset <= 8'h28; Data <= {8'd0, delay(), 8'd0, delay()}; end
        6: begin Offset <= 8'h2C; Data <= {8'd0, delay(), 8'd0, $urandom_range(3) == 0 ? 8'($urandom_range(12)) : delay()}; end
        7: begin Offset <= 8'h40; Data <= {12'd0, 4'($urandom_range(2) == 0 ? $urandom_range(8, 1) : 8), 12'd0, 1'($urandom_range(7) == 0), 1'($urandom), 2'b00}; end
      endcase
      else if (rules.PendingQ >= 7) Write <= 0;
`ifdef LAST_FRAME
      else if (rules.NewQ) Write <= 0;
`endif
    end
`ifdef GAP                                                     // often a write near the end of a frame after which a byte waits, with a value that changes something
    if (~Req & ~reset & Cycle > 4 & rules.PendingQ > 1 & 32'(rules.CountQ) + 4 >= 2 * 32'(rules.FLenQ) & $urandom_range(3) == 0) begin
      Req <= 1; Write <= 1; Offset <= 8'(`ONLY);
      Data <= `ONLY == 16 ? 32'(rules.Id + 2'd1) : `ONLY == 20 ? 32'(rules.Def ^ 4'd1 << rules.Id) : `ONLY == 24 ? (rules.Mode == 0 ? 2 : 0) : {15'd0, rules.InterXfr == 0, 16'd1};
    end
`endif
    if (~reset & Started & rules.Done) Frames <= Frames + 1;
    if (~reset & Started & ~Kept | Cycle == LENGTH) begin
      if (Cycle != LENGTH) Broken <= Broken + 1;
      Episode <= Episode + 1; Cycle <= 0; reset <= 1; Req <= 0; Second <= 0;
      $display("episode %0d", Episode + 1);
      if (Episode + 1 == EPISODES) begin $display("frames %0d, ended by a condition %0d", Frames, Broken); $finish; end
    end
  end
  int Show = -1;
  initial if (!$value$plusargs("show=%d", Show)) Show = -1;
  always_ff @(posedge clk) if (Episode == Show & ~reset)
    $display("%5d %s %2h %8h -> %8h | sck %b mosi %b miso %b cs %h irq %b | cnt %2d pend %0d rx %0d edge %0d cs %0d quiet %0d | div %0d pol %b pha %b mode %0d id %0d def %h len %0d cssck %0d sckcs %0d intercs %0d xfr %0d", Cycle, Second & Write ? "W" : Req & ~Write ? "R" : "-", Offset, Data, Loaded, sck, mosi, miso, cs, irq,
      rules.CountQ, rules.PendingQ, rules.RxQ, rules.EdgeQ.Halves, rules.CsTime.Halves, rules.QuietQ.Halves, rules.Div, rules.Pol, rules.Pha, rules.Mode, rules.Id, rules.Def, rules.Len, rules.CsSck, rules.SckCs, rules.InterCs, rules.InterXfr);
`ifdef SIFIVE
  localparam MIN_DIV = 2, SLACK = 1;
  logic tl_ok;
  spi_sifive dut(.*);
  always_ff @(posedge clk) if (~reset & Started) m_bus: assert (tl_ok);
`else
`ifndef LEAST
  `define LEAST 0
`endif
  localparam MIN_DIV = `LEAST, SLACK = 0;
  spi_wally dut(.*);
`endif
  spi_manual #(.SLACK(SLACK), .MIN_DIV(MIN_DIV)) rules(.clk, .reset, .Started, .Load(Req & ~Write), .Store(Second & Write), .Offset, .Data, .Loaded, .sck, .mosi, .miso, .cs, .irq, .Pick, .Shift, .Allowed, .Kept);
`ifdef INV                                                     // the helper invariants of the induction, checked at each clock edge
  logic [1:0] Resets;
  assign Resets = ~Started ? 2'd0 : reset ? 2'd1 : 2'd3;
  `include "inv.svh"
`endif
endmodule
