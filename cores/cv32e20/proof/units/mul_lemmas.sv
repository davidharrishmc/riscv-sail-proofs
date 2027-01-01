// Lemmas for mul_equiv.sv, proved by themselves for all values and then assumed where they are instantiated.
// Origin: cv32e40p-v1/proof/units/mul_lemmas.sv; a lemma is used only with its default parameters.
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

// a 17-bit by 17-bit signed product fits in 34 bits
module mul_width (input logic signed [16:0] A, B);
  logic signed [33:0] P;
  logic signed [63:0] AX, BX, PX;
  assign P  = A * B;
  assign AX = A;
  assign BX = B;
  assign PX = P;
  always_comb begin
    width_same: assert (AX * BX == PX);
    // halves are at least -2^15 and less than 2^16
    if (A >= -17'sd32768 & B >= -17'sd32768) width_range: assert (P >= -34'sd2147450880 & P <= 34'sd4294836225 & (A < 0 | B < 0 | P >= 0));
  end
endmodule

// a factor 2^16 can be taken out of a product
module mul_shift (input logic [63:0] A, B);
  always_comb shift_out: assert ((A << 16) * B == (A * B) << 16);
endmodule

// the high half of a 32-bit by 32-bit product from the four products of the halves; Signs = {B signed, A signed}
module mul_split (
  input  logic [31:0]        A, B,
  input  logic [1:0]         Signs,
  output logic signed [33:0] LL, LH, HL, HH,
  output logic [63:0]        Product
);
  logic signed [16:0] AL, AH, BL, BH;
  logic [63:0]        X, Y, C, D, LLX, LHX, HLX, HHX;
  assign AL = {1'b0, A[15:0]};
  assign BL = {1'b0, B[15:0]};
  assign AH = {Signs[0] & A[31], A[31:16]};
  assign BH = {Signs[1] & B[31], B[31:16]};
  assign LL = AL * BL;
  assign LH = AL * BH;
  assign HL = AH * BL;
  assign HH = AH * BH;
  assign {X, Y, C, D} = {64'(AL), 64'(BL), 64'(AH), 64'(BH)};
  assign {LLX, LHX, HLX, HHX} = {64'(LL), 64'(LH), 64'(HL), 64'(HH)};
  mul_width wll(.A(AL), .B(BL)), wlh(.A(BH), .B(AL)), whl(.A(AH), .B(BL)), whh(.A(AH), .B(BH));
  logic signed [33:0] LHr;                                   // the same product with the factors exchanged
  assign LHr = BH * AL;
  mul_ring ring(.X, .Y, .C(C << 16), .D(D << 16));
  mul_shift s1(.A(D), .B(X)), s2(.A(C), .B(Y)), s3(.A(C), .B(D << 16)), s4(.A(D), .B(C));
  mul_product #(32) product(.A, .B, .F(Signs == 2'b11 ? 3'd1 : Signs == 2'b01 ? 3'd2 : 3'd3), .Product);
  always_comb if (Signs != 2'b10) begin
    split1_swap: assert (LHr == LH);
    split1_opa:  assert ({{32{Signs[0] & A[31]}}, A} == X + (C << 16));
    split1_opb:  assert ({{32{Signs[1] & B[31]}}, B} == Y + (D << 16));
    split2_sum:  assert (Product == (X + (C << 16)) * (Y + (D << 16)));
    split3_comm: assert (C * (D << 16) == (D << 16) * C);
    split4_thm:  assert (Product == LLX + (LHX << 16) + (HLX << 16) + (HHX << 32));
  end
endmodule
