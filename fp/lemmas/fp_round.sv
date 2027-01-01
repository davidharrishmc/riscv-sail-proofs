///////////////////////////////////////////
// fp_round.sv
//
// Purpose: Correct rounding to double precision, with overflow and underflow, as IEEE 754 and RISC-V say
//
// Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
////////////////////////////////////////////////////////////////////////////////////////////////

import fp_format::*;

// The number is +-(Sm + f) * 2^(Se - Z - bias), with 0 < f < 1 if Sticky and f = 0 otherwise, and Sm is not 0
module fp_round #(parameter F = 162, Z = 106, PR = P.NF + 1, EW = P.NE) (
  input  logic [F-1:0]          Sm,
  input  logic signed [P.NE+1:0] SeS,
  input  logic                  Sticky, Ss,
  input  logic [2:0]            Frm,
  output logic [PR+EW-1:0]      Result,
  output logic [4:0]            Flags
);
  localparam NF = PR - 1, NE = EW, LEN = PR + EW, BIAS = 2**(EW-1) - 1;
  // IEEE 754: normalize, shift right if the exponent is too small, round once
  logic [$clog2(F+1)-1:0] L;                                          // leading zeros of Sm
  always_comb begin
    L = '0;
    for (int i = 0; i < F; i++) if (Sm[i]) L = F - 1 - i;
  end
  logic [F-1:0]           N;
  logic signed [P.NE+2:0] E;                                          // the biased exponent of the leading 1
  logic [5:0]             D;
  logic [NF+3:0]          Top, Lost;                                  // the significand, the round bit and two more; what D shifts out
  logic [NF+3:0]          T;
  logic                   Rest, Gd, St, Up, Gd2, St2, Up2, Tiny, Big;
  logic [LEN-2:0]      Code;
  assign N = Sm << L;
  assign E = (P.NE+3)'(SeS) + (P.NE+3)'(F - 1 - Z) - (P.NE+3)'($signed({1'b0, L})) - (P.NE+3)'(P.BIAS - BIAS);
  assign D = E >= 1 ? 6'd0 : 1 - E > NF + 3 ? 6'(NF + 3) : 6'(1 - E);
  assign Top  = N[F-1 -: NF+4];
  assign Rest = |N[F-NF-5:0] | Sticky;
  assign T    = Top >> D;
  assign Lost = Top & ~({(NF+4){1'b1}} << D);
  assign Gd   = T[2];
  assign St   = |T[1:0] | |Lost | Rest;
  function automatic logic up(input logic [2:0] m, input logic s, l, g, t);
    return m == 0 ? g & (t | l) : m == 2 ? s & (g | t) : m == 3 ? ~s & (g | t) : m == 4 ? g : 1'b0;
  endfunction
  assign Up   = up(Frm, Ss, T[3], Gd, St);
  assign Code = ((LEN-1)'(E >= 1 ? E - 1 : 0) << NF) + (LEN-1)'(T[NF+3:3]) + (LEN-1)'(Up);
  assign Big  = E > 2*BIAS | Code >= {{NE{1'b1}}, NF'(0)};
  // underflow: inexact, and below the smallest normal number after rounding with an exponent of any size
  assign Gd2  = Top[2];
  assign St2  = |Top[1:0] | Rest;
  assign Up2  = up(Frm, Ss, Top[3], Gd2, St2);
  assign Tiny = E < 0 | E == 0 & ~(&Top[NF+3:3] & Up2);
  logic Inf;
  assign Inf  = Frm == 0 | Frm == 4 | Frm == 2 & Ss | Frm == 3 & ~Ss;
  assign Result = {Ss, ~Big ? Code : Inf ? {{NE{1'b1}}, NF'(0)} : {{(NE-1){1'b1}}, 1'b0, {NF{1'b1}}}};
  assign Flags  = Big ? 5'b00101 : {3'b0, (Gd | St) & Tiny, Gd | St};
endmodule
