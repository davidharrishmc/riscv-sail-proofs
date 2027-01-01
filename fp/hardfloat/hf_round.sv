///////////////////////////////////////////
// hf_round.sv
//
// Purpose: HardFloat's rounding of a raw number, and back to the IEEE format, is one IEEE 754 rounding
//
// Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
////////////////////////////////////////////////////////////////////////////////////////////////

import fp_format::*;

module hf_round #(parameter ASSUME = 1, PR = P.NF + 1, EW = P.NE) (
  input logic en, input logic [PR+2:0] sig, input logic signed [EW+1:0] sExp, input logic sign, input logic [2:0] md);
  localparam BF = 2**(EW-1) - 1;
  logic [PR+EW:0] rec; logic [PR+EW-1:0] R, H; logic [4:0] Fl, Hl;
  roundRawFNToRecFN #(EW, PR, 0) hr(.control(1'b1), .invalidExc(1'b0), .infiniteExc(1'b0), .in_isNaN(1'b0), .in_isInf(1'b0), .in_isZero(1'b0), .in_sign(sign), .in_sExp(sExp), .in_sig(sig), .roundingMode(md), .out(rec), .exceptionFlags(Hl));
  recFNToFN #(EW, PR) back(.in(rec), .out(H));
  fp_round #(PR + 4, PR + 2, PR, EW) fp(.Sm({sig, 1'b0}), .SeS((P.NE+2)'(16'(sExp) - 16'(2**EW) + 16'(BF))), .Sticky(1'b0), .Ss(sign), .Frm(md), .Result(R), .Flags(Fl));
  always_comb if (en) begin
    begin if (ASSUME) in_rm:   assume (md <= 4); else ob_rm: assert (md <= 4); end
    begin if (ASSUME) in_lead: assume (sig[PR+2:PR+1] != 0); else ob_lead: assert (sig[PR+2:PR+1] != 0); end
    begin if (ASSUME) in_rng:  assume (16'(sExp) >= 2**EW - 2*BF - 3*PR & 16'(sExp) <= 2**EW + 2*BF + 4); else ob_rng: assert (16'(sExp) >= 2**EW - 2*BF - 3*PR & 16'(sExp) <= 2**EW + 2*BF + 4); end
    hr_res: assert (H == R);
    hr_fl:  assert (Hl == Fl);
  end
endmodule
