// Purpose: Two facts about * and / that mdu_sail.sv uses, proved for all values
// Adapted from the rv32imc proof of CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Origin: cv32e40p-v1/proof/units, adapted to cve2


// The low half of a product does not depend on the signs of the operands
module low_half #(parameter N = 32) (
  input logic [N-1:0] A, B
);
  logic [2*N-1:0] SignedProduct, Product;
  assign SignedProduct = {{N{A[N-1]}}, A} * {{N{B[N-1]}}, B};
  assign Product       = {{N{1'b0}}, A} * {{N{1'b0}}, B};
  always_comb low_same: assert (SignedProduct[N-1:0] == Product[N-1:0]);
endmodule

// A quotient is not larger than the dividend
module quot_bound #(parameter N = 32) (
  input logic [N-1:0] A, B
);
  logic [N-1:0] Quot;
  assign Quot = A / B;
  always_comb if (B != 0) bound_quot: assert (Quot <= A);
endmodule
