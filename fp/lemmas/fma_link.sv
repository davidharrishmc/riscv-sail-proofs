///////////////////////////////////////////
// fma_link.sv
//
// Purpose: The sum of the fused multiply-add may be rounded from its upper bits and a sticky bit
//
// Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
////////////////////////////////////////////////////////////////////////////////////////////////

import fp_format::*;

module fma_link #(parameter ASSUME = 1, PR = P.NF + 1, EW = P.NE, G = P.NF, LO = 2 - P.BIAS) (input logic en, input logic [P.FMALEN-1:0] Sm, input logic [G-1:0] Fr, input logic signed [P.NE+1:0] Se, input logic Ss, input logic [2:0] Frm);
  localparam NF = P.NF, F = P.FMALEN, K = PR - 1;
  logic [PR+EW-1:0] R1, R2; logic [4:0] F1, F2;
  fp_round #(F + G, 2*NF + 2 + G, PR, EW) exact(.Sm({Sm, Fr}), .SeS(Se), .Sticky(1'b0), .Ss, .Frm, .Result(R1), .Flags(F1));      // the exact sum
  fp_round #(F, 2*NF + 2, PR, EW)      short(.Sm, .SeS(Se), .Sticky(Fr != 0), .Ss, .Frm, .Result(R2), .Flags(F2));
  always_comb if (en) begin
    begin if (ASSUME) in_mode: assume (Frm <= 4); else ob_mode: assert (Frm <= 4); end
    begin if (ASSUME) in_exp: assume (Se >= LO & Se <= 3*P.BIAS); else ob_exp: assert (Se >= LO & Se <= 3*P.BIAS); end
    begin if (ASSUME) in_zero: assume (Fr == 0 | Sm != 0); else ob_zero: assert (Fr == 0 | Sm != 0); end
    begin if (ASSUME) in_long: assume (Fr == 0 | Sm >> (NF + 1) != 0 | Se <= NF + 1); else ob_long: assert (Fr == 0 | Sm >> (NF + 1) != 0 | Se <= NF + 1); end
    if (Sm != 0) begin
      a_lead: assert (exact.L == short.L & exact.E == short.E & exact.D == short.D);
      if (short.L <= F - K - 4) b_long:  assert (exact.Top == short.Top & exact.Rest == short.Rest);    // all of the bits that matter are in Sm
      else                       b_short: assert (exact.Top >> (F - 1 - K - 3) == 0 | (exact.Top ^ short.Top) >> (K + 3 - (F - 1 - short.L)) == 0);
      c_bits: assert (exact.T[K+3:2] == short.T[K+3:2] & exact.St == short.St);
      c_tiny: assert (exact.Tiny == short.Tiny);
    end
    if (Sm != 0)
      link_same: assert (R1 == R2 & F1 == F2);
    if (ASSUME) cov_link: cover (Fr != 0 & Sm == 1 << (NF + 1) & Se == 100 & Frm == 0);
  end
endmodule
