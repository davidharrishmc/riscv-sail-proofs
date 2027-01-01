// Long division, one quotient bit in each step, that starts at the first bit that can be 1.  div_equiv.sv relates the RTL to it.
// After the method of formal/rv32imc/units/div_ghost.sv of CORE-V Wally.
// Origin: cv32e40p-v1/proof/units/div_long.sv; a lemma is used only with its default parameters.
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

module div_long (
  input  logic        clk, Start, Advance,
  input  logic [31:0] DividendIn, DivisorIn,
  input  logic [5:0]  LeftIn,                                // quotient bits to find
  output logic [31:0] Dividend, Divisor, Rest,
  output logic [63:0] Quot,
  output logic [5:0]  Left,
  output logic        Active = 1'b0
);
  logic [63:0] D, U, Product, QuotNext, ProductNext;
  logic [31:0] DivisorNext;
  logic        Bit, Go, Hold;
  logic [5:0]  K;
  assign K    = Left - 6'd1;
  assign D    = 64'(Divisor) << K;
  assign Bit  = 64'(Rest) >= D;
  assign U    = Bit ? 64'd1 << K : 64'd0;
  assign Go   = ~Start & Active & Advance & Left != 0;
  assign Hold = ~Start & ~Go;
  assign QuotNext    = Hold ? Quot : Start ? '0 : Quot + U;
  assign ProductNext = Hold ? Product : Start ? '0 : Product + U * 64'(Divisor);
  assign DivisorNext = Start ? DivisorIn : Divisor;
  always_ff @(posedge clk) begin
    {Quot, Product, Divisor} <= {QuotNext, ProductNext, DivisorNext};
    if (Start)   {Active, Dividend, Rest, Left} <= {1'b1, DividendIn, DividendIn, LeftIn};
    else if (Go) {Rest, Left} <= {Bit ? 32'(64'(Rest) - D) : Rest, K};
  end

  // the caller proves this
  always_comb if (Start) long0_fits: assert (LeftIn <= 6'd32 & (DivisorIn == 0 | 64'(DividendIn) < (64'(DivisorIn) << LeftIn)));
  // the theorem
  always_comb if (Active & Left == 0 & Divisor != 0) long9_quotient: assert (Quot[31:0] == Dividend / Divisor & Rest == Dividend % Divisor);

  `ifdef LONG_STEPS
  always_comb if (Left != 0 & Left <= 6'd32) long1_unit: assert (U * 64'(Divisor) == (Bit ? D : 64'd0));
  mul_ring ring(.X(Quot), .Y(64'(Divisor)), .C(U), .D(64'd0));
  always_comb if (Active) begin
    long2_left: assert (Left <= 6'd32);
    long2_low:  assert ((Quot & ((64'd1 << Left) - 64'd1)) == 0 & Quot[63:32] == 0);
    long2_rest: assert (Divisor == 0 | 64'(Rest) < (64'(Divisor) << Left));
    long2_sum:  assert (64'(Dividend) == Product + 64'(Rest));
  end
  always_comb long3_bit: assert ((Quot + U) * 64'(Divisor) == Quot * 64'(Divisor) + U * 64'(Divisor));
  logic Holds;
  assign Holds = Active & Product == Quot * 64'(Divisor);
  always_comb begin
    if (Start)      long4_start: assert (ProductNext == QuotNext * 64'(DivisorNext));
    if (Go & Holds) long5_go:    assert (ProductNext == (Quot + U) * 64'(Divisor));
    if (Go)         long6_go:    assert (QuotNext * 64'(DivisorNext) == (Quot + U) * 64'(Divisor));
    if (Hold)       long7_hold:  assert (QuotNext * 64'(DivisorNext) == Quot * 64'(Divisor));
    if (Active)     long8_product: assert (Product == Quot * 64'(Divisor));
  end
  div_unique once(.A(Dividend), .B(Divisor), .Q(Quot[31:0]), .R(Rest));
  always_comb cov_long: cover (Active & Left == 0 & Divisor == 7 & Quot > 100 & Rest == 5);
  `endif
endmodule
