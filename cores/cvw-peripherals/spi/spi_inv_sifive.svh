// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Helper invariants that tie SiFive's controller to spi_manual.sv.  Included in spi_search.sv
`define TL  dut.dut.dut
`define MAC dut.dut.dut.mac
`define PHY dut.dut.dut.mac.phy
`define FIF dut.dut.dut.fifo
  typedef enum logic [2:0] {NONE, CSSCK, XFER, INTERXFR, SCKCS, INTERCS} op_t;
  op_t         Op = NONE;                                  // what the physical layer does, or did last
  logic [7:0]  OpCnt = 0;                                  // its length in periods of SCK
  logic        Run, Go, Pre, Fly, InFlight, Asserted, Ending, Lsb, Pha, Clean, Waiting;
  logic [1:0]  St;
  logic [11:0] C, CtlDiv;                                  // cycles of this half period
  logic [8:0]  H, Left2, Final;                            // half periods of this operation.  Final: the last one
  logic [4:0]  Cnt, Raw, Sampled, Stored;
  logic [3:0]  Base, Pend, AheadN, TxN, RxN, Sel, AnsAt;
  logic [22:0] TE;
  logic [10:0] Ix2, Sc2, Ic2, Rem;
  assign St       = `MAC.state;
  assign Run      = `PHY.scnt != 0;
  assign Go       = `PHY.io_op_ready & `PHY.io_op_valid;
  assign CtlDiv   = `PHY.ctrl_sck_div;
  assign C        = CtlDiv - `PHY.tcnt;
  assign H        = {OpCnt - `PHY.scnt, ~`PHY.cref};
  assign Final    = {OpCnt, 1'b0} - 9'd1;
  assign Lsb      = rules.Lsb;
  assign Pha      = rules.Pha;
  assign Asserted = `MAC.cs_assert;
  assign Ending   = St == 2 | St == 0 & Asserted & (`MAC.cs_deassert | `FIF.cs_mode != rules.Mode);       // CS is going to be released
  always_ff @(posedge clk)
    if (reset | ~Started) {Op, OpCnt} <= {NONE, 8'd0};
    else if (Go) begin
      OpCnt <= `PHY.io_op_bits_cnt;
      case (St)
        0: Op <= Asserted ? `MAC.cs_deassert ? SCKCS : XFER : TxN != 0 ? CSSCK : NONE;
        1: Op <= INTERXFR;
        default: Op <= INTERCS;
      endcase
    end
  assign TxN      = `FIF._txq_io_count;
  assign RxN      = `FIF._rxq_io_count;
  assign Raw      = rules.CountQ + 5'(rules.Edge);
  assign Cnt      = rules.Done ? 5'd0 : Raw;
  assign Sampled  = (Raw + 5'(!Pha)) >> 1;
  assign Pend     = rules.PendingQ - 4'(rules.Done);
  assign Pre      = Op == XFER & Run & ~Pha & H == 0;      // the first edge has not come
  assign Fly      = Op == XFER & Run & ~(Pha & H == Final);
  assign InFlight = `FIF.rxen & Op == XFER & Run & H == Final;                // its last bit was sampled, and it is not in the FIFO
  assign Stored   = H[5:1] + 5'(H[0] & C >= 2);            // bits in the buffer
  assign Clean    = rules.CleanQ | rules.Edge;
  assign TE       = rules.Edge ? 23'd0 : rules.EdgeQ;
  assign AheadN   = rules.AheadQ - 4'(rules.Done);
  assign Waiting  = rules.PlaceQ == 1 & ~(rules.Done & rules.AheadQ == 0);
  assign Sel      = rules.Mode == 3 ? 4'd0 : 4'd1 << rules.Id;
  assign Base     = cs ^ 4'((Asserted | St == 2) & `MAC.cs_set) << `MAC.cs_id;
  assign AnsAt    = rules.RxAheadQ - 4'(rules.Took);
  assign {Ix2, Sc2, Ic2} = {{2'b0, rules.InterXfr, 1'b0}, {2'b0, rules.SckCs, 1'b0}, {2'b0, rules.InterCs, 1'b0}};
  assign Left2    = {`PHY.scnt, 1'b0} - 9'(!`PHY.cref);  // half periods until this operation ends
  assign Rem      = St == 0 & Asserted ? Sc2 + Ic2 + 11'd3 : Op == SCKCS ? 11'(Left2) + Ic2 + 11'd1 : 11'(Left2);
  always_comb if (~Started | reset) inv_init: assert (reset & ~Req & ~Second & Offset[1:0] == 0);
  always_comb inv_resets: assert (Started ? reset == (Resets != 3) & Resets != 0 : Resets == 0);
  always_comb if (Started & ~reset) begin
    inv_regs:    assert ({`TL.ctrl_sck_div, `TL.ctrl_sck_pol, `TL.ctrl_sck_pha, `TL.ctrl_cs_id, `TL.ctrl_cs_dflt_3, `TL.ctrl_cs_dflt_2, `TL.ctrl_cs_dflt_1, `TL.ctrl_cs_dflt_0, `TL.ctrl_cs_mode,
                          `TL.ctrl_dla_sckcs, `TL.ctrl_dla_cssck, `TL.ctrl_dla_interxfr, `TL.ctrl_dla_intercs, `TL.ctrl_fmt_len, `TL.ctrl_fmt_endian, `TL.ctrl_fmt_iodir} ==
                         {rules.Div, rules.Pol, rules.Pha, rules.Id, rules.Def, rules.Mode, rules.SckCs, rules.CsSck, rules.InterXfr, rules.InterCs, rules.Len, rules.Lsb, rules.Tx});
    inv_marks:   assert ({`TL.ctrl_wm_tx, `TL.ctrl_wm_rx, `TL.ie_rxwm, `TL.ie_txwm} == {1'b0, rules.TxMark, 1'b0, rules.RxMark, rules.Enable});
    inv_zero:    assert (`TL.ctrl_fmt_proto == 0 & `TL.ctrl_extradel_coarse == 0 & `TL.ctrl_sampledel_sd == 0 & `PHY.ctrl_fmt_proto == 0);
    inv_legal:   assert (rules.Mode != 1 & rules.Len inside {[1:8]} & rules.Div >= 2 & CtlDiv >= 2);
    inv_bus:     assert (~(Req & Second) & Offset[1:0] == 0 & rules.LoadRxQ == (Second & ~Write & Offset == 8'h4C) & rules.LoadQ == (Second & ~Write));
    inv_frame:   assert ((~rules.InFrame & ~rules.CleanQ | {rules.FDivQ, rules.FPolQ, rules.FPhaQ, rules.FLsbQ, rules.FTxQ, rules.FLenQ, rules.FIdQ, rules.FDefQ} ==
                         {rules.Div, rules.Pol, rules.Pha, rules.Lsb, rules.Tx, rules.Len, rules.Id, rules.Def}) & (rules.RestQ | rules.FDivQ == rules.Div));
    inv_mode:    assert (`FIF.cs_mode == rules.Mode | rules.WriteQ == 0);
    // the operations
    inv_phy:     assert (Run ? `PHY.scnt <= OpCnt & `PHY.tcnt <= CtlDiv & `PHY.xfr == (Op == XFER) : `PHY.cref);
    inv_ctrl:    assert ({CtlDiv, `PHY.ctrl_sck_pol, `PHY.ctrl_sck_pha} == {rules.Div, rules.Pol, rules.Pha} | St == 0 & ~Asserted & ~Run & TxN == 0 & rules.RestQ & rules.WriteQ == 0);
    inv_mac:     assert (St == 1 ? Op == XFER & Asserted : St == 2 ? Op == SCKCS : St == 0 & (Asserted ? Op inside {CSSCK, XFER, INTERXFR} : Op inside {NONE, INTERCS} & ~`MAC.clear));
    inv_len:     assert (Op == NONE ? OpCnt == 0 : Op == XFER ? OpCnt inside {[1:8]} : Op != INTERXFR | OpCnt != 0);
    if (Op == CSSCK | Op == XFER & Run) inv_cnt: assert (OpCnt == (Op == CSSCK ? rules.CsSck : 8'(rules.Len)) & ~rules.RestQ);
    if (Op == INTERXFR & Run) inv_ix: assert (OpCnt == rules.InterXfr & ~rules.RestQ);
    if (Op == SCKCS & Clean) inv_sc: assert (OpCnt == rules.SckCs & ~rules.RestQ);
    if (Op == INTERCS & Run & Clean) inv_ic: assert (OpCnt == rules.InterCs & ~rules.RestQ);
    if (St == 1 & rules.InterXfr == 0) inv_first: assert (Run & H == 0 & C == 0);
    if (St == 0 & Op == XFER & Run) inv_direct: assert (rules.InterXfr == 0);
    if (Op inside {CSSCK, SCKCS} & ~Run) inv_none: assert (OpCnt == 0);
    if (Op == CSSCK) inv_waits_tx: assert (TxN != 0);
    // the pins
    if (Op inside {CSSCK, XFER, INTERXFR} & ~rules.RestQ) inv_pins: assert (cs == (rules.Def ^ Sel) & `MAC.cs_set == (rules.Mode != 3) & (`MAC.cs_id == rules.Id | rules.Mode == 3) & `FIF.cs_mode == rules.Mode);
    if (Op inside {CSSCK, XFER, INTERXFR} & ~rules.RestQ) inv_clear: assert (`MAC.clear == (Op != CSSCK & rules.Mode == 0));
    if (rules.HeldQ) inv_held: assert (rules.Mode == 2 & Asserted & ~`MAC.clear & cs == (rules.Def ^ Sel) & `MAC.cs_set & `MAC.cs_id == rules.Id & `FIF.cs_mode == 2 & Op inside {XFER, INTERXFR});
    inv_sck:     assert (sck == (Op == XFER & Run ? `PHY.ctrl_sck_pol ^ `PHY.ctrl_sck_pha ^ H[0] : `PHY.ctrl_sck_pol));
    // the bytes
    inv_counts:  assert (TxN <= 8 & RxN <= 8);
    inv_pending: assert (Pend == TxN + 4'(Fly) & rules.PendingQ <= 8 & (~rules.Edge | rules.PendingQ != 0));
    inv_edges:   assert (Cnt == (Fly ? Pha ? 5'(H) + 5'd1 : 5'(H) : 5'd0));
    if (rules.RestQ) inv_rest: assert (Pend == 0 & Raw == 0 & ~rules.Edge & TxN == 0 & ~`FIF.rxen & ~(Op inside {CSSCK, XFER, INTERXFR} & Run) & Op != CSSCK);
    if (Waiting) inv_wait: assert (AheadN < Pend & (AheadN < 4'(Fly) | `FIF.txq.ram_ext.Memory[3'(`FIF.txq.deq_ptr_value + 3'(AheadN - 4'(Fly)))] == rules.Byte));
    // the samples and the answers
    inv_done:    assert (Op == XFER & Run ? `PHY.done == (H == Final & C >= 2) & `FIF.rxen == (~rules.Tx & ~(H == Final & C > 2)) &
                                 `PHY.del_cntr == 12'(H[0] & C == 0) & `PHY.sample_d == (H[0] & C == 1) & `PHY.del_cntr_last == 12'(H[0] & C == 0 & `PHY.scnt == 1) & `PHY.last_d == (H[0] & C == 1 & `PHY.scnt == 1) :
                                 `PHY.done & ~`FIF.rxen & `PHY.del_cntr == 0 & ~`PHY.sample_d & `PHY.del_cntr_last == 0 & ~`PHY.last_d);
    if (Op == XFER & Run) inv_endian: assert (`PHY.ctrl_fmt_endian == rules.Lsb);
    inv_rx:      assert (rules.RxQ + 4'(rules.Last & ~rules.FTx) == RxN + 4'(rules.Took) + 4'(InFlight) & rules.RxQ <= 8 & (~rules.Took | rules.RxQ != 0));
    if (rules.DueQ) inv_due: assert (rules.RxAheadQ < rules.RxQ);
    if (rules.DueQ & ~(rules.Took & rules.RxAheadQ == 0)) begin
      if (AnsAt < RxN) begin if (rules.AnswerLen == 8) inv_ans: assert (`FIF.rxq.ram_ext.Memory[3'(`FIF.rxq.deq_ptr_value + 3'(AnsAt))] == rules.Answer); end
      else begin
        inv_short: assert (InFlight & rules.AnswerLen == rules.Len & rules.AnswerLsb == rules.Lsb);
        if (rules.AnswerLen == 8 & C >= 2) inv_put:  assert (`PHY.io_rx_bits == rules.Answer);
        if (rules.AnswerLen == 8 & C < 2)  inv_miso: assert (rules.Answer[Lsb ? 7 : 0] == MisoQ);
      end
    end
    if (InFlight) inv_age: assert ((rules.Done | rules.Last ? 23'd0 : rules.AgeQ) <= {11'd0, C});
    // the times
    if (Op == XFER & Run & ~Pre) inv_time: assert (TE == {11'd0, C} & Clean);
    if (Op == XFER & ~Run & Clean) inv_idle0: assert (TE >= {10'd0, Pha, 12'd0} & rules.InterXfr == 0);
    if (Op == INTERXFR & Run) inv_time_ix: assert (Clean & TE == {11'(Pha) + 11'(H), C});
    if (Op == INTERXFR & ~Run & Clean) inv_idle1: assert (OpCnt == rules.InterXfr & TE >= {11'(Pha) + Ix2, 12'd0});
    if (Op == SCKCS & Clean) inv_time_sc: assert (TE == {11'(Pha) + Ix2 + 11'(Run ? H : 9'd0), Run ? C : 12'd0} & rules.Mode == 0);
    if (Op inside {NONE, INTERCS} & Pend == 0 & ~rules.RestQ) inv_time_ic: assert (Clean & rules.Mode == 0 & (~Run | TE <= {11'(Pha) + Ix2 + Sc2 + 11'(H) + 11'd1, C}));
    if (Pend == 0 & ~rules.RestQ) inv_quiet: assert (Clean & rules.QuietQ <= TE);
    if (Op == CSSCK & rules.Mode != 3) inv_time_cs: assert (rules.NewCs & rules.CsTime == (Run ? {2'b0, H, C} : 23'd0));
    if (Pre) begin
      if (rules.NewCs) inv_opens: assert (rules.Mode != 3 & rules.CsTime == (rules.CsSck != 0 ? {2'b0, rules.CsSck, 1'b0, C} : C == CtlDiv ? {11'd1, 12'd0} : {11'd0, C + 12'd1}));
      else             inv_next:  assert (rules.Mode != 0 & (~rules.CleanQ | TE >= {Ix2, C}));
    end
    if (rules.Mode != 0 & Clean) inv_open: assert (Op inside {XFER, INTERXFR} & ~Ending);
    if (rules.NewCs & ~rules.Edge) inv_new: assert (rules.RestQ & (rules.ChangedQ | cs == rules.Def) | rules.Mode != 3 & (Op == CSSCK | Pre));
    if (Op == INTERCS & Run & rules.CleanOffQ) inv_off_ic: assert (OpCnt == rules.InterCs & rules.OffQ >= {2'b0, H, C});
    if (Op inside {NONE, INTERCS} & ~Run & rules.CleanOffQ) inv_off: assert (Op == INTERCS & OpCnt == 0 & rules.InterCs == 0 | rules.OffQ.Halves >= Ic2);
    // the end of a hold.  Base: the levels of CS after the release
    if (Base != rules.Def | `MAC.cs_id != rules.Id) inv_late: assert (rules.ChangedQ & (rules.RestQ | rules.Mode == 3 & Base == rules.Def & Asserted & ~Ending) &
                                                                                 (rules.LeftQ != 0 | (Asserted ? rules.Mode == 3 & Base == rules.Def : rules.WriteQ == 0)));
    if (St == 0 & ~Asserted & (cs != rules.Def | `MAC.cs_id != rules.Id)) inv_follows: assert (rules.WriteQ == 0 | Op == INTERCS & (Run ? H == 0 & C == 0 : OpCnt == 0));
    if (Asserted & ~Ending) inv_set: assert (`MAC.cs_set == (rules.Mode != 3) & cs == (rules.Def ^ Sel) & (`MAC.cs_id == rules.Id | rules.Mode == 3));
    if (rules.Mode == 0 & Op inside {XFER, INTERXFR} & (Clean | ~rules.RestQ)) inv_goes_on: assert (Run);
    if (rules.CleanQ & rules.Mode == 2) inv_clean: assert (rules.HeldQ);
    if (rules.ChangedQ) inv_changed: assert ((rules.RestQ | rules.Mode == 3) & ~rules.HeldQ);
    if (Base != rules.Def) inv_unclean: assert (~rules.CleanOffQ & ~rules.TimedQ);
    if (Asserted & Op inside {XFER, INTERXFR} & ~Ending & ~Pre) inv_open2: assert (rules.OpenQ | rules.Edge);
    if (rules.RestQ & Asserted & ~Ending) inv_kept: assert (rules.Mode == 3 | rules.HeldQ);
    if (Asserted & Op inside {XFER, INTERXFR} & rules.Mode == 0) inv_auto: assert (`MAC.clear | `FIF.cs_mode != 0);
    if ((rules.RestQ | ~Clean) & ~Pre & (Ending | Op == INTERCS & Run)) inv_left: assert ({rules.Left, ~rules.TickQ} >= {Rem, ~(Run & Op inside {SCKCS, INTERCS} ? C : 12'd0)});
  end
  for (genvar i = 0; i < 8; i++) begin : bits
    logic [2:0] TxAt;
    assign TxAt = 3'(Stored) + 3'(i);
    always_comb if (Started & ~reset & Op == XFER & Run) begin
      if (Waiting & AheadN == 0 & Fly & Stored + i < 8) inv_bits: assert (`PHY.buffer[7 - i] == rules.Byte[Lsb ? TxAt : ~TxAt]);
      if (Waiting & AheadN == 0 & Fly & i == 0) inv_mosi: assert (mosi == rules.Byte[Lsb ? H[3:1] : ~H[3:1]]);
      if (Raw != 0 & i < Stored & i < Sampled) inv_got: assert (rules.Got[Lsb ? i : 7 - i] == `PHY.buffer[3'(Stored - 1 - i)]);
      if (rules.DueQ & ~(rules.Took & rules.RxAheadQ == 0) & AnsAt >= RxN & rules.AnswerLen == 8 & C < 2 & i < 7) inv_most: assert (rules.Answer[Lsb ? i : 7 - i] == `PHY.buffer[{3'(6 - i)}]);
      if (Raw != 0 & H[0] & C < 2 & i == 0) inv_got_last: assert (rules.Got[Lsb ? H[3:1] : ~H[3:1]] == (C == 0 ? miso : MisoQ));
    end
  end
