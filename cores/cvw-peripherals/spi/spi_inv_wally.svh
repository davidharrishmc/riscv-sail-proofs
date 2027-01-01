// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Helper invariants that tie Wally's controller to spi_manual.sv, in the second half of each cycle, when the flops of the falling edge have followed.  Included in spi_search.sv
`define SPI dut.dut
`define CTL dut.dut.controller
  localparam logic [2:0] INACTIVE = 0, CSSCK = 1, TRANSMIT = 2, SCKCS = 3, HOLD = 4, INTERCS = 5, INTERXFR = 6;
  logic [2:0]  State, TxState;
  logic [3:0]  Pend, Entries, Received, Bit, At, Len, AheadN;
  logic [4:0]  Cnt, Raw, Sampled;                          // edges of this frame with this cycle's.  Raw: before the last one makes it 0
  logic [7:0]  Count, Limit;
  logic [10:0] Passed;                                     // half periods of this delay
  logic [22:0] TE, TA;                                     // since the last edge, and since the last answer
  logic        High, Tail, Fly, Loads, Moves, InDelay, Pha, Off, InFlight, Clean, Waiting, Rp;
  logic [11:0] Dc;
  assign State    = `CTL.CurrState;
  assign TxState  = {1'b0, `SPI.CurrState};
  assign Rp       = `CTL.ReleasePending;
  assign Dc       = `CTL.DivCounter;
  assign Len      = rules.Len;
  assign Pha      = rules.Pha;
  assign Raw      = rules.CountQ + 5'(rules.Edge);
  assign Cnt      = rules.Done ? 5'd0 : Raw;
  assign Sampled  = (Raw + 5'(!Pha)) >> 1;
  assign Pend     = rules.PendingQ - 4'(rules.Done);
  assign Bit      = `CTL.BitNum;
  assign High     = sck != rules.Pol;
  assign Tail     = Pha & State == TRANSMIT & ~High & Bit == Len - 1;          // half a period after the last edge
  assign Fly      = State == TRANSMIT ? ~Tail : `SPI.TransmitRegLoaded;        // a byte in the shift register, and its edges have not all come
  assign Loads    = `SPI.TransmitStartD | `SPI.TransmitFIFOReadInc;           // this byte is still in the FIFO too
  assign Entries  = `SPI.txFIFO.wptr - `SPI.txFIFO.rptr;
  assign Received = `SPI.rxFIFO.wptr - `SPI.rxFIFO.rptr;
  assign Moves    = `SPI.SCLKenable & State == TRANSMIT;
  assign InDelay  = State inside {CSSCK, SCKCS, INTERCS, INTERXFR};
  assign Limit    = State == CSSCK ? rules.CsSck : State == SCKCS ? rules.SckCs : State == INTERCS ? rules.InterCs : rules.InterXfr;
  assign Count    = `CTL.DelayCounter;
  assign Passed   = Count == 0 ? 11'd0 : {2'b0, Count, 1'b0} - 11'(!`CTL.SCK);
  assign Off      = rules.Mode == 3;
  assign Clean    = rules.CleanQ | rules.Edge;
  assign TE       = rules.Edge ? 23'd0 : rules.EdgeQ;
  assign TA       = rules.Done | rules.Last ? 23'd0 : rules.AgeQ[11:0] >= rules.Div ? {rules.AgeQ[22:12] + 11'(~&rules.AgeQ[22:12]), 12'd0} : {rules.AgeQ[22:12], rules.AgeQ[11:0] + 12'd1};
  assign InFlight = ~rules.Tx & (State == TRANSMIT & ~Pha & High & Bit == Len - 1 | Tail | `SPI.ReceiveFIFOWriteInc);      // its last bit was sampled, and it is not in the FIFO
  assign AheadN   = rules.AheadQ - 4'(rules.Done);
  assign Waiting  = rules.PlaceQ == 1 & ~(rules.Done & rules.AheadQ == 0);     // the picked byte waits, with AheadN before it
  assign At       = AheadN - 4'(Fly) + 4'(Loads);          // place in the FIFO
  always_comb inv_resets: assert (Started ? reset == (Resets != 3) & Resets != 0 & (~reset | `SPI.SckMode == 0 & (Resets != 2 | ~sck)) : Resets == 0);
  always_comb if (~Started | reset) inv_init: assert (reset & ~Req & ~Second & Offset[1:0] == 0);
  always_comb if (Started & ~reset & ~clk) begin
    inv_regs:    assert ({`SPI.SckDiv, `SPI.SckMode, `SPI.ChipSelectID, `SPI.ChipSelectDef, `SPI.ChipSelectMode, `SPI.Delay0, `SPI.Delay1, `SPI.Format, `SPI.FormatDir} ==
                         {rules.Div, rules.Pol, rules.Pha, rules.Id, rules.Def, rules.Mode, rules.SckCs, rules.CsSck, rules.InterXfr, rules.InterCs, rules.Len, rules.Lsb, rules.Tx});
`ifdef HELD                                                    // cvw PR 2272 keeps the settings of a frame in registers.  They follow one cycle after a write
    inv_kept:    assert ({`SPI.SckDivHeld, `SPI.SckModeHeld, `SPI.CSIDHeld, `SPI.CSDefHeld, `SPI.CSOffHeld} == {rules.Div, rules.Pol, rules.Pha, rules.Id, rules.Def, rules.Mode[0]} |
                         rules.WriteQ == 0 & rules.PendingQ == 0 & State inside {INACTIVE, HOLD, INTERCS});
`endif
    inv_marks:   assert ({`SPI.TransmitWatermark, `SPI.ReceiveWatermark, `SPI.InterruptEnable} == {rules.TxMark, rules.RxMark, rules.Enable});
    inv_frame:   assert ((~rules.InFrame & ~rules.CleanQ | {rules.FDivQ, rules.FPolQ, rules.FPhaQ, rules.FLsbQ, rules.FTxQ, rules.FLenQ, rules.FIdQ, rules.FDefQ} ==
                         {rules.Div, rules.Pol, rules.Pha, rules.Lsb, rules.Tx, rules.Len, rules.Id, rules.Def}) & (rules.RestQ | rules.FDivQ == rules.Div));
    inv_legal:   assert (rules.Mode != 1 & State != 7 & TxState != 3 & Dc <= rules.Div & Len inside {[1:8]});
    inv_bus:     assert (~(Req & Second) & Offset[1:0] == 0 & ~(`SPI.TransmitFIFOWriteInc & Second) & rules.LoadRxQ == (Second & ~Write & Offset == 8'h4C) & rules.LoadQ == (Second & ~Write) & rules.Took == `SPI.ReceiveFIFOReadInc);
    inv_counts:  assert (Entries <= 8 & ~(`SPI.TransmitFIFOWriteInc & Entries == 8) & Received <= 8 & (~rules.Took | Received != 0));
    inv_pending: assert (Pend == Entries + 4'(`SPI.TransmitFIFOWriteInc) - 4'(Loads) + 4'(Fly) & rules.PendingQ <= 8 & (~rules.Edge | rules.PendingQ != 0));
    inv_loads:   assert (~(`SPI.TransmitStartD & `SPI.TransmitFIFOReadInc) & (~Loads | Entries != 0 & `SPI.TransmitRegLoaded));
    inv_start:   assert ((~(State == TRANSMIT | `SPI.TransmitRegLoaded) | TxState == 2) & (State != CSSCK | `SPI.TransmitRegLoaded) & (TxState != 1 | Entries != 0));
    inv_ready:   assert (TxState != 2 | State == TRANSMIT | `SPI.TransmitRegLoaded | Dc == 0 & rules.QuietQ.Halves <= 1);
    inv_bit:     assert (State == TRANSMIT ? Bit < Len & `SPI.TransmitRegLoaded == (Bit == 0) & ~`SPI.TransmitStartD & (~`SPI.TransmitFIFOReadInc | Bit == 0 & High == Pha) : Bit == 0);
    inv_edges:   assert (Cnt == (State != TRANSMIT | Tail ? 5'd0 : {Bit, 1'b0} + (Pha ? High ? 5'd1 : 5'd2 : 5'(High))));
    inv_sclk:    assert (State == TRANSMIT | ~High | rules.PolQ != rules.Pol & rules.WriteQ == 0 & ~`SPI.TransmitRegLoaded & TxState == 0 & State inside {INACTIVE, HOLD, INTERCS});
    inv_shift:   assert ({`SPI.ShiftEdge, `SPI.EndOfFrame, `SPI.SampleEdge} == ({3{Moves}} & {(Pha ^ High) & Bit != Len - 1, (Pha ^ High) & Bit == Len - 1, ~(Pha ^ High)}));
    inv_dir:     assert (`SPI.FrameDir == rules.Tx | State != TRANSMIT & ~`SPI.TransmitRegLoaded);
    inv_release: assert (~Rp | State inside {INACTIVE, HOLD, INTERCS});
    inv_mode:    assert (State == HOLD ? rules.Mode != 0 | Rp : State == INTERXFR ? rules.Mode != 0 : State != SCKCS | rules.Mode == 0);
    inv_count:   assert (State == INTERCS | (InDelay ? Count <= Limit & (`CTL.SCK ? Count < Limit : Count != 0) : Count == 0));
    // rest
    if (rules.RestQ) inv_rest: assert (Pend == 0 & Cnt == 0 & State inside {INACTIVE, HOLD, INTERCS} & ~`SPI.TransmitRegLoaded & TxState == 0 & Entries == 0 & ~`SPI.TransmitFIFOWriteInc & ~`SPI.ReceiveFIFOWriteInc);
    if (Pend == 0 & ~rules.RestQ) inv_quiet: assert (Clean & rules.QuietQ <= TE & TE == TA);
    if (Clean & rules.Mode != 0) inv_held: assert (State inside {TRANSMIT, HOLD, INTERXFR} & ~Rp);
    if (rules.HeldQ) inv_hold: assert (rules.Mode == 2 & State inside {TRANSMIT, HOLD, INTERXFR} & ~Rp);
    // the times
    if (State == TRANSMIT & (Cnt != 0 | Tail)) inv_time: assert (TE == {11'd0, Dc} & Clean);
    if (State inside {SCKCS, INTERXFR}) inv_delay: assert (TE == {Passed + 11'(Pha), Dc} & Clean);
    if (State == HOLD & Clean) inv_wait: assert (TE >= {2'b0, rules.InterXfr, 1'(Pha), 12'd0});
    if (State == CSSCK & ~Off) inv_cssck: assert (rules.NewCs & rules.CsTime == {Passed, Dc});
    if (State == TRANSMIT & Cnt == 0 & ~Tail) begin
      if (rules.NewCs) inv_first: assert (rules.CsTime == {2'b0, rules.CsSck, 1'b0, Dc} & ~Pha & ~Off);
      else             inv_next:  assert (rules.Mode != 0 & (~rules.CleanQ | TE >= {2'b0, rules.InterXfr, 1'b0, Dc}));
    end
    if (rules.NewCs & ~rules.Edge) inv_new: assert (~Off & (State == CSSCK | State == TRANSMIT & Cnt == 0 & ~Tail));
    if (State == INTERCS & rules.CleanOffQ) inv_intercs: assert (rules.OffQ >= {Passed, Dc} & (Count < rules.InterCs | Count == rules.InterCs & (~`CTL.SCK | rules.InterCs == 0)));
    if ((State == INACTIVE | State == CSSCK & Off) & rules.CleanOffQ) inv_off: assert (rules.OffQ.Halves >= {2'b0, rules.InterCs, 1'b0});
    // the bytes
    if (Waiting) inv_waits: assert (AheadN < Pend & (AheadN < 4'(Fly) | (At < Entries ? `SPI.txFIFO.mem[3'(`SPI.txFIFO.rptr + At)] == rules.Byte : `SPI.TransmitFIFOWriteInc & `SPI.TransmitData[7:0] == rules.Byte)));
    // the answers
    inv_rx:      assert (rules.RxQ + 4'(rules.Last & ~rules.FTx) == Received + 4'(InFlight) & rules.RxQ <= 8 & ~(`SPI.ReceiveFIFOWriteInc & (Tail | State == TRANSMIT & ~Pha & High & Bit == Len - 1)));
    if (rules.DueQ) inv_due: assert (rules.RxAheadQ < rules.RxQ & ((rules.Answer ^ (rules.RxAheadQ < Received ? `SPI.rxFIFO.mem[3'(`SPI.rxFIFO.rptr + rules.RxAheadQ)] : `SPI.ReceiveShiftRegEndian)) & rules.Mask) == 0);
    if (rules.DueQ & rules.RxAheadQ == Received) inv_short: assert (rules.AnswerLen == Len & rules.AnswerLsb == rules.Lsb & rules.AnswerLen inside {[1:8]});
    if (Tail | State == TRANSMIT & ~Pha & High & Bit == Len - 1) inv_age: assert (TA == {11'd0, Dc});
    if (`SPI.ReceiveFIFOWriteInc) inv_put: assert (~rules.Tx & (TA == {10'd0, Pha, Dc} | `SPI.TransmitRegLoaded & State != TRANSMIT & TA <= {11'd1 + 11'(Pha), Dc}));
  end
  for (genvar i = 0; i < 8; i++) begin : bits
    always_comb if (Started & ~reset & ~clk) begin
      if (Waiting & AheadN == 0 & Fly) inv_bits: assert (`SPI.TransmitReg[7 - i] == rules.Byte[Bit + i > 7 ? {3{rules.Lsb}} : rules.Lsb ? 3'(Bit + i) : 3'(7 - Bit - i)]);
      if (Raw != 0 & i < Sampled) inv_got: assert (rules.Got[rules.Lsb ? i : 7 - i] == `SPI.ReceiveShiftReg[3'(Sampled - 1 - i)]);
    end
  end
