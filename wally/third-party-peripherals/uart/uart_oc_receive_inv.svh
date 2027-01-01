// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Helper invariants of uart_oc_receive.sv: up to the stop bit, the state of both receivers follows from the number of baud pulses since the start bit began
  logic        FreshQ, LagQ;                               // the first cycle of the start bit; a pulse came in it, which the rules do not count
  logic [3:0]  J, M, N;
  logic [7:0]  T, V, S0, Sent;
  logic [8:0]  Late;                                       // the time of the rules
  logic        ParityBit, High;
  logic [7:0]  Shifted;
  always_ff @(posedge clk) begin FreshQ <= Begin; if (Begin) LagQ <= 0; else if (FreshQ | ~Live) LagQ <= Pulse; end
  assign T         = TimeQ;
  assign V         = T - 8'(T >= 16);                      // OpenCores counts one pulse more in the start bit
  assign {J, M}    = V;
  assign S0        = {Last, 4'd9} - 8'(Lcr[3]);            // OpenCores has sampled the stop bit
  assign Late      = {1'b0, T} - 9'(LagQ);
  assign Sent      = KindQ == BREAK ? 8'd0 : Data;
  assign ParityBit = KindQ == BREAK ? 1'b0 : Parity;
  assign N         = J > Bits ? Bits : J - 4'd1 + 4'(M >= 8);                 // data bits that OpenCores has
  assign Shifted   = (Sent & ~(8'hff << N)) << (Bits - N);
  always_comb begin High = 1'b0; for (int i = 1; i < 16; i++) if (i < IndexQ & Frame[i]) High = 1'b1; end
  always_comb if (~Live) inv_reset: assert (Started ? dut.rstate == 0 & ~dut.rf_push & ~SendQ & T == 255 & KindQ == GLITCH & ~FreshQ : reset);
  always_comb if (Live) begin
    // The sender
    inv_sender:  assert ((~FreshQ | SendQ & T == 0 & IndexQ == 0) & (IndexQ <= Last | ~SendQ) & (KindQ != GLITCH | ~SendQ | T <= FALSE - 1 & IndexQ == 0) & (KindQ != BREAK | IndexQ == 0) & (~WrongQ | Lcr[3] | KindQ == GLITCH) & (~LagQ | FreshQ | T != 0));
    if (SendQ & KindQ inside {GOOD, STOP0}) inv_index: assert ({1'b0, T} + 9'(TOL) >= {1'b0, IndexQ, 4'd0} & {1'b0, T} <= {1'b0, IndexQ, 4'd15} + 9'(TOL) & (IndexQ < Last | KindQ == STOP0));
    if (~SendQ & KindQ == GOOD)  inv_rest:  assert (T == 255 | {2'b0, T} + 10'(TOL) >= {2'b0, Last, 4'd0} + 10'(RestQ));
    if (~SendQ & KindQ == STOP0) inv_rest0: assert (T >= {Last, 4'(16 - TOL)} & (T == 255 | {2'b0, T} + 10'(TOL) >= {2'b0, Last, 4'd0} + 10'd16 + 10'(RestQ)) & (T == 255 | {1'b0, T} <= {1'b0, Last, 4'd0} + 9'd16 + 9'(TOL) + 9'(RestQ)));
    if (~SendQ & KindQ == BREAK) inv_restb: assert (T == 255 | {1'b0, T} >= 9'(Word) + 9'(LONGER) + 9'(RestQ));
    if (KindQ == STOP0) inv_some: assert (Data != 0);
    // The break counter of OpenCores
    if (SendQ) begin
      inv_low:  assert (dut.counter_b < Word & {1'b0, dut.counter_b} + 9'(T) + 9'd1 >= 9'(Word));
      if (High) inv_high: assert ({1'b0, dut.counter_b} + 9'(T) >= 9'(Word) + 9'd15 - 9'(TOL));
      if (KindQ == BREAK) inv_zero: assert (dut.counter_b == (T >= Word - 1 ? 8'd0 : Word - 8'd1 - T));
    end
    // The state machine of OpenCores
    if (KindQ == GLITCH) inv_false: assert (~dut.rf_push & ~PushedQ & (dut.rstate == 0 & (T == 0 | ~SendQ) | dut.rstate == 1 & T inside {[1:8]} & dut.rcounter16 == 4'(15 - T)));
    else if (T < S0) begin
      inv_quiet: assert (~dut.rf_push & ~PushedQ);
      if (T == 0)       inv_idle:  assert (dut.rstate == 0);
      else if (T <= 8)  inv_start: assert (dut.rstate == 1 & dut.rcounter16 == 4'(15 - T));
      else if (T <= 15) inv_ready: assert (dut.rstate == 6 & dut.rcounter16 == 4'(15 - T));
      else if (T == 16) inv_first: assert (dut.rstate == 2 & dut.rcounter16 == 15 & dut.rbit_counter == 3'(Bits - 1));
      else if (J <= Bits) inv_data: assert (dut.rstate == (M == 15 ? 7 : 2) & dut.rcounter16 == 4'(14 - M) & dut.rbit_counter == 3'(Bits - J));
      else if (Lcr[3] & J == Bits + 1)
        inv_par: assert (dut.rstate == (M <= 7 ? 3 : M == 8 ? 8 : M == 9 ? 5 : M == 15 ? 4 : 9) & dut.rcounter16 == (M == 15 ? 4'd14 : 4'(14 - M)));
      else inv_stop: assert (dut.rstate == 4 & dut.rcounter16 == 4'(14 - M - 4'(Lcr[3])));
    end
    if (KindQ != GLITCH & T >= 16 & (T <= S0 | dut.rstate == 10)) inv_shift: assert (dut.rshift == Shifted);
    if (KindQ != GLITCH & V >= {Bits + 4'd1, 4'd8} & T <= S0 & Lcr[3]) inv_rparity: assert (dut.rparity == ParityBit);
    if (KindQ != GLITCH & V == {Bits + 4'd1, 4'd9} & Lcr[3]) inv_rxor: assert (dut.rparity_xor == ^{Sent, ParityBit});
    if (KindQ inside {GOOD, STOP0} & V >= {Bits + 4'd1, 4'd0} + (Lcr[3] ? 8'd10 : 8'd0) & (T <= S0 | dut.rstate == 10)) inv_perror: assert (dut.rparity_error == WrongQ);
    // Its result
    if (T >= S0) case (KindQ)
      GOOD:  inv_good:  assert (T == S0 ? dut.rstate == 10 & ~dut.rframing_error & ~dut.rf_push & ~PushedQ : dut.rstate == 0 & (T == S0 + 1 ? dut.rf_push & dut.rf_push_q == PushedQ : ~dut.rf_push & PushedQ));
      STOP0: inv_stop0: assert (SendQ | RestQ == 0 ? dut.rstate == 10 & dut.rframing_error & ~dut.rf_push & ~PushedQ : dut.rstate == 0 & (RestQ == 1 ? dut.rf_push & dut.rf_push_q == PushedQ : ~dut.rf_push & PushedQ));
      BREAK: inv_break: assert (T < Word ? dut.rstate == 10 & dut.rframing_error & ~dut.rf_push & ~PushedQ : dut.rstate == 0 & (T == Word ? dut.rf_push & dut.rf_push_q == PushedQ : ~dut.rf_push & PushedQ));
      default: ;
    endcase
    if (dut.rf_push) inv_result: assert (KindQ == BREAK ? dut.rf_data_in[10:2] == 9'd1 : dut.rf_data_in == {Data, 1'b0, WrongQ, KindQ == STOP0});
    // The rules
    if (FreshQ) inv_rfresh: assert (~rOn & ~Done & ~DoneQ & ~rWaiting & ~AgainQ);
    else if (KindQ == GLITCH) inv_rfalse: assert (~Done & ~DoneQ & ~AgainQ & ~rWaiting & (T == 255 ? ~rOn : rOn == (Late <= 8)) & (~rOn | rTime == Late));
    else if (Late < {1'b0, Last, 4'd10}) inv_ron: assert (rOn & rTime == Late & ~Done & ~DoneQ & ~rWaiting & ~AgainQ);
    else begin
      inv_rdone: assert ((Done | DoneQ) & (~Done | ~rOn) & (~Done | DoneQ | Late == {1'b0, Last, 4'd10}) & (~AgainQ | KindQ == STOP0 & ~rOn & ~Done & DoneQ) & (~rWaiting | KindQ == BREAK) & (~rOn | KindQ == STOP0 & DoneQ));
      if (KindQ == BREAK) inv_rbreak: assert (~SendQ | Done | rWaiting);
      if (KindQ == STOP0 & rOn) inv_ragain: assert (rTime <= {Last, 4'd9} & rTime >= 10 & (SendQ ? {1'b0, rTime} + {1'b0, Last, 4'd0} <= 9'(T) : {1'b0, rTime} >= 9'd10 + 9'(RestQ) & {1'b0, rTime} <= 9'd16 + 9'(TOL) + 9'(RestQ)));
      if (KindQ == STOP0 & DoneQ & Done) inv_rlast: assert (~SendQ);
    end
  end
  for (genvar i = 0; i < 11; i++) begin : samples
    always_comb if (Live & KindQ != GLITCH & ~FreshQ & i <= Last) begin
      if (~DoneQ & Late > {4'(i), 4'd8}) inv_got: assert (rGot[i] == Frame[i]);
      if (DoneQ & KindQ == BREAK)        inv_gotb: assert (~rGot[i]);
      if (DoneQ & KindQ == STOP0 & (rOn & (i == 0 | {1'b0, rTime} > {1'b0, 4'(i), 4'd8}) | Done)) inv_gota: assert (rGot[i] == (i != 0));
    end
  end
