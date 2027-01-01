// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// What chapter 16 of the FU540-C000 Manual v1p4 promises to software and to a device on the pins.  Only the bus and the pins are seen, so the same file runs on any controller.
// The quotations are from that manual.  A time is a number of half periods of SCK (sckdiv + 1 cycles each) and of cycles.  SLACK: cycles that a controller may take in addition
// Conditions on software: settings are written only at rest, when all bytes have been sent and the delays have passed (16.1 says that hardware waits for that).  Options:
//   ENV_HOLD  : csmode, csid and csdef also at any time after the first edge of the last frame
//   ENV_FRAME : all settings also between the first and the last edge of a frame; with ONLY, one register
//   KNOWN_*   : the differences of SiFive's controller, see README.md
`ifndef BEFORE
  `define BEFORE 0
`endif
module spi_manual #(parameter SLACK = 1, MIN_DIV = 2) (
  input logic        clk, reset, Started,
  input logic        Load, Store,                          // a read is decided, and a write acts at the end of this cycle
  input logic [7:0]  Offset,
  input logic [31:0] Data, Loaded,                         // Loaded: of the read in the last cycle
  input logic        sck, mosi, miso,
  input logic [3:0]  cs,
  input logic        irq,
  input logic        Pick,                                 // the bytes that are followed
  output logic       Shift,                                // the device may change MISO now
  output logic       Allowed, Kept                         // the conditions on software: a setting may be written now; all hold
);
  ///////////////////////////////////////////
  // The registers as software wrote them, 16.4 to 16.15
  ///////////////////////////////////////////
  logic [11:0] Div;   logic Pol, Pha;   logic [1:0] Id, Mode, Enable;   logic [3:0] Def;   logic [7:0] CsSck, SckCs, InterCs, InterXfr;
  logic [3:0]  Len;   logic Lsb, Tx;    logic [2:0] TxMark, RxMark;
  logic        Setting, Write, Timed;
  assign Setting = Store & Offset inside {8'h00, 8'h04, 8'h10, 8'h14, 8'h18, 8'h28, 8'h2C, 8'h40};
  assign Timed   = Store & Offset inside {8'h00, 8'h14, 8'h28, 8'h2C};   // it changes a time or the meaning of the levels of CS
  assign Write   = Store & Offset == 8'h48;
  always_ff @(posedge clk)
    if (reset | ~Started) begin
      Div <= 3; {Pol, Pha} <= 0; Id <= 0; Mode <= 0; Def <= '1; CsSck <= 1; SckCs <= 1; InterCs <= 1; InterXfr <= 0; Len <= 8; Lsb <= 0; Tx <= 0; TxMark <= 0; RxMark <= 0; Enable <= 0;
    end else if (Store) case (Offset)
      8'h00: Div <= Data[11:0];      8'h04: {Pol, Pha} <= Data[1:0];   8'h10: Id <= Data[1:0];   8'h14: Def <= Data[3:0];   8'h18: Mode <= Data[1:0];
      8'h28: {SckCs, CsSck} <= {Data[23:16], Data[7:0]};               8'h2C: {InterXfr, InterCs} <= {Data[23:16], Data[7:0]};
      8'h40: {Len, Tx, Lsb} <= {Data[19:16], Data[3:2]};               8'h50: TxMark <= Data[2:0]; 8'h54: RxMark <= Data[2:0]; 8'h70: Enable <= Data[1:0];
      default: ;
    endcase
  // a read returns what was written; the fields are those of the tables
  logic        LoadQ, LoadRxQ;
  logic [31:0] Register, Fields;
  logic [3:0]  PendingQ;                                   // bytes that were written and not sent
  always_ff @(posedge clk) begin
    LoadQ <= Load & ~reset & Started; LoadRxQ <= Load & Offset == 8'h4C & ~reset & Started; Fields <= '1;
    case (Offset)
      8'h00: Register <= {20'b0, Div};                     8'h04: Register <= {30'b0, Pol, Pha};    8'h10: Register <= {30'b0, Id};    8'h14: Register <= {28'b0, Def};
      8'h18: Register <= {30'b0, Mode};                    8'h28: Register <= {8'b0, SckCs, 8'b0, CsSck};   8'h2C: Register <= {8'b0, InterXfr, 8'b0, InterCs};
      8'h40: Register <= {12'b0, Len, 12'b0, Tx, Lsb, 2'b0};   8'h48: begin Register <= 0; Fields <= PendingQ == 0 ? '1 : 32'hFF; end       // "The data field returns 0x0 when read"
      8'h50: Register <= {29'b0, TxMark};                  8'h54: Register <= {29'b0, RxMark};      8'h70: Register <= {30'b0, Enable};
      default: Fields <= 0;
    endcase
  end

  ///////////////////////////////////////////
  // Edges of SCK, and the settings of this frame: those at its first edge
  ///////////////////////////////////////////
  logic        SckQ, MosiQ, PolQ, Edge, Leading, Sample, Last, Done, First, InFrame, RestQ;
  logic [3:0]  CsQ;
  logic [4:0]  CountQ;                                     // edges of this frame so far
  logic [11:0] FDivQ, FDiv;   logic FPhaQ, FPha, FLsbQ, FLsb, FTxQ, FTx, FPolQ, FPol;   logic [3:0] FLenQ, FLen;   logic [1:0] FIdQ, FId;   logic [3:0] FDefQ, FDef;
  assign InFrame = CountQ != 0;
  assign First   = ~InFrame & sck != Pol & SckQ == Pol & PolQ == Pol;
  assign {FPol, FPha, FLsb, FTx, FLen, FId, FDef} = First ? {Pol, Pha, Lsb, Tx, Len, Id, Def} : {FPolQ, FPhaQ, FLsbQ, FTxQ, FLenQ, FIdQ, FDefQ};
  assign FDiv    = First | RestQ ? Div : FDivQ;
  assign Edge    = First | InFrame & sck != SckQ;
  assign Leading = Edge & ~CountQ[0];
  assign Sample  = Edge & (Leading ^ FPha);                // Table 84
  assign Done    = Edge & CountQ + 5'd1 == {FLen, 1'b0};
  assign Last    = Sample & CountQ[4:1] + 4'd1 == FLen;    // the last bit has been received.  The manual does not say when it reaches the FIFO

  ///////////////////////////////////////////
  // Times, up to their limit
  ///////////////////////////////////////////
  typedef struct packed {logic [10:0] Halves; logic [11:0] Cycles;} time_t;
  logic [11:0] Slow;                                       // the delays after a frame in which sckdiv was written may have the old or the new divisor
`ifdef ENV_FRAME
  assign Slow = FDiv > Div ? FDiv : Div;
`else
  assign Slow = FDiv;
`endif
  function automatic time_t after(time_t t, logic [11:0] div);    // one cycle later
    after = t.Cycles >= div ? {t.Halves + 11'(~&t.Halves), 12'd0} : {t.Halves, t.Cycles + 12'd1};
  endfunction
  time_t       EdgeQ, CsTimeQ, CsTime, OffQ, QuietQ, WriteQ, AgeQ; // EdgeQ: since the last edge, without one in this cycle.  CsTime: since the selected pin became active
  logic        NewCsQ, NewCs, Active, ActiveQ, CleanQ, CleanOffQ, TimedQ;  // NewCs: it became active after the last edge.  Clean: no setting was written since the last edge, or since no pin is active
  logic [10:0] Waits;
  assign Active = cs != Def;
  assign NewCs  = NewCsQ | cs[Id] != CsQ[Id] & cs[Id] != Def[Id];
  assign CsTime = cs[Id] != CsQ[Id] ? 0 : CsTimeQ;         // CS and SCK may change together
  assign Waits  = 11'({SckCs, 1'b0}) + 11'({InterCs, 1'b0}) + 11'({InterXfr, 1'b0});
  always_ff @(posedge clk) begin
    {SckQ, MosiQ, PolQ, CsQ, ActiveQ} <= {sck, mosi, Pol, cs, Active};
    {FDivQ, FPolQ, FPhaQ, FLsbQ, FTxQ, FLenQ, FIdQ, FDefQ} <= {FDiv, FPol, FPha, FLsb, FTx, FLen, FId, FDef};
    if (reset | ~Started) begin
      {EdgeQ, CsTimeQ, OffQ, QuietQ, WriteQ, AgeQ} <= '1; {NewCsQ, CleanQ, CleanOffQ, TimedQ} <= 0; RestQ <= 1; CountQ <= 0; PendingQ <= 0;
    end else begin
      CountQ    <= Done ? 0 : CountQ + 5'(Edge);
      PendingQ  <= PendingQ + 4'(Write) - 4'(Done);
      EdgeQ     <= Edge ? after(0, FDiv) : after(EdgeQ, FDiv);
      CsTimeQ   <= after(CsTime, FDiv);
      NewCsQ    <= NewCs & ~Edge & cs[Id] != Def[Id];
      OffQ      <= Active ? 0 : after(OffQ, FDiv);
      QuietQ    <= Edge | PendingQ != 0 ? 0 : after(QuietQ, Slow);
      WriteQ    <= Setting ? 0 : after(WriteQ, FDiv);
      AgeQ      <= Done | Last ? 0 : after(AgeQ, Slow);
      CleanQ    <= ~Setting & (CleanQ | Edge);
      TimedQ    <= ~Timed & (TimedQ | Edge);
      CleanOffQ <= ~Timed & (CleanOffQ | Active & TimedQ);   // a new csdef gives the level a new meaning, and is no deassertion
      RestQ     <= ~Write & (RestQ | PendingQ == 0 & ~InFrame & ~Edge & QuietQ.Halves > Waits + 11'd4);
    end
  end
  assign Shift = Edge & ~Sample | ~InFrame & ~Edge & EdgeQ.Halves != 0;      // the device holds its last bit for half a period

  ///////////////////////////////////////////
  // The bytes: the picked one has AheadQ before it.  The answers: RxQ are in the FIFO or on the way to it
  ///////////////////////////////////////////
  typedef enum logic [1:0] {NONE, WAITS, SENT} place_t;
  place_t      PlaceQ;
  logic [3:0]  AheadQ, BitNum, RxQ, RxAheadQ, AnswerLen;
  logic [7:0]  Byte, Got, GotQ, Answer, Mask;
  logic        Mine, Expect, AnswerLsb, Took, DueQ;
  assign Mine   = PlaceQ == WAITS & AheadQ == 0;
  assign BitNum = CountQ[4:1];
  assign Expect = FLsb ? Byte[BitNum[2:0]] : Byte[~BitNum[2:0]];   // 16.10, 16.11: the first bit is the most significant one, and values are left-aligned; or the other way round
  always_comb begin Got = GotQ; if (Sample) Got[FLsb ? BitNum[2:0] : ~BitNum[2:0]] = miso; end
  always_comb for (int i = 0; i < 8; i++) Mask[i] = AnswerLsb ? i < AnswerLen : 7 - i < AnswerLen;
  assign Took   = LoadRxQ & ~Loaded[31];
  always_ff @(posedge clk)
    if (reset | ~Started) begin PlaceQ <= NONE; AheadQ <= 0; RxQ <= 0; RxAheadQ <= 0; DueQ <= 0; GotQ <= 0; end
    else begin
      GotQ <= Done | ~InFrame & ~Edge ? 0 : Got;
      if (PlaceQ == NONE & Write & Pick) begin PlaceQ <= WAITS; AheadQ <= PendingQ - 4'(Done); Byte <= Data[7:0]; end
      else if (PlaceQ == WAITS & Done) begin if (AheadQ != 0) AheadQ <= AheadQ - 1; else PlaceQ <= SENT; end
`ifdef SIMULATION                                            // the proof follows any one byte; a simulation follows one after the other
      else if (PlaceQ == SENT & ~DueQ) PlaceQ <= NONE;
`endif
      RxQ <= RxQ + 4'(Last & ~FTx) - 4'(Took);
      if (Mine & Last & ~FTx) begin Answer <= Got; {AnswerLen, AnswerLsb} <= {FLen, FLsb}; RxAheadQ <= RxQ - 4'(Took); DueQ <= 1; end
      else if (DueQ & Took) begin if (RxAheadQ == 0) DueQ <= 0; else RxAheadQ <= RxAheadQ - 1; end
    end

  ///////////////////////////////////////////
  // 16.8: "In HOLD mode, the CS pin is deasserted only when one of the following conditions occur: A different value is written to csmode or csid.  A write to csdef changes the
  // state of the selected pin."
  ///////////////////////////////////////////
  logic        HeldQ;
  always_ff @(posedge clk)
    if (reset | ~Started) HeldQ <= 0;
    else if (Store & (Offset == 8'h18 & Data[1:0] != Mode | Offset == 8'h10 & Data[1:0] != Id | Offset == 8'h14 & Data[Id] != Def[Id])) HeldQ <= 0;
`ifdef KNOWN_OTHERPIN                                       // SiFive ends the hold also when csdef changes another pin
    else if (Store & Offset == 8'h14 & Data[3:0] != Def) HeldQ <= 0;
`endif
    else if (First & Mode == 2) HeldQ <= 1;

  // After software has ended a hold, sckcs and intercs run while the settings may be written again.  Left: how long they can still run, with the longest delays that were set since
  logic        OpenQ, DelayQ, ChangedQ;                    // a frame came in this mode of CS; delay0 or delay1 was written; csid or csdef is new
  logic [10:0] LeftQ, Left;                                // half periods until the delays have passed
  logic [11:0] TickQ;
  assign Left = DelayQ & LeftQ != 0 & LeftQ < 11'd1025 ? 11'd1025 : LeftQ;      // 1025: the longest sckcs and intercs
  always_ff @(posedge clk)
    if (reset | ~Started) {OpenQ, DelayQ, ChangedQ, LeftQ, TickQ} <= '0;
    else begin
      OpenQ  <= (OpenQ | Edge) & ~(Store & Offset == 8'h18 & Data[1:0] != Mode);
      DelayQ <= Store & Offset inside {8'h28, 8'h2C};
      ChangedQ <= Store & (Offset == 8'h10 & Data[1:0] != Id | Offset == 8'h14 & Data[3:0] != Def) | ChangedQ & (LeftQ != 0 | Mode == 3);
      if (Store & Offset inside {8'h10, 8'h14, 8'h18} & Mode != 0 & OpenQ & Left <= Waits + 11'd5) {LeftQ, TickQ} <= {Waits + 11'd5, 12'd0};
      else {LeftQ, TickQ} <= Left == 0 ? 23'd0 : TickQ >= FDiv ? {Left - 11'd1, 12'd0} : {Left, TickQ + 12'd1};
    end

  ///////////////////////////////////////////
  // Conditions on software
  ///////////////////////////////////////////
  logic Check, HoldOk, NewQ;
  always_ff @(posedge clk) NewQ <= ~reset & Started & ~RestQ & (NewQ | Setting);       // a setting was written during a frame that has not ended
  assign Check = Started & ~reset;
  assign HoldOk = (InFrame | EdgeQ.Halves < 11'({SckCs, 1'b0}) + 11'd2) & PendingQ <= 1;    // from the first edge of the last frame until its sckcs has passed
  always_comb begin
    Allowed = RestQ;
`ifdef ENV_HOLD
    if (Offset inside {8'h10, 8'h14, 8'h18} & HoldOk) Allowed = 1;
`endif
`ifdef ENV_FRAME
`ifdef GAP                                                   // at any time that is not at rest, so also between two frames
    Allowed = 1;
`elsif LAST_FRAME                                             // only in a frame after which no byte waits, and no byte is written until it has ended
    if (InFrame & ~Done & PendingQ == 1) Allowed = 1;
`else
    if (InFrame & ~Done & 6'(CountQ) + 6'(`BEFORE) < 6'({FLen, 1'b0})) Allowed = 1;       // BEFORE: how many edges before the last one
`endif
  `ifdef ONLY                                               // one register only
    if (`ifdef GAP ~RestQ `else InFrame `endif & Offset != 8'(`ONLY)) Allowed = 0;
  `endif
`endif
    Kept = 1;
    if (Setting & ~Allowed) Kept = 0;
`ifdef LAST_FRAME
    if (Write & NewQ) Kept = 0;
`endif
`ifdef KNOWN_HELD
    if (Store & Offset inside {8'h00, 8'h04} & Mode != 0) Kept = 0;                               // SiFive ignores a new sckdiv or sckmode in HOLD and OFF, until CS is released
`endif
`ifdef KNOWN_RELEASED
    // SiFive takes csid, csdef, sckdiv and sckmode over only when it is idle and no byte waits.  So after a hold, software waits for the delays
    if (LeftQ != 0 & Store & (Offset inside {8'h00, 8'h04} | Offset == 8'h48 & ChangedQ)) Kept = 0;
`endif
    if (Store & ~(Offset inside {8'h00, 8'h04, 8'h10, 8'h14, 8'h18, 8'h28, 8'h2C, 8'h40, 8'h48, 8'h4C, 8'h50, 8'h54, 8'h70, 8'h74})) Kept = 0; // no reserved register: SiFive has its sample delay at 0x38 and 0x3C
    if (Store & Offset == 8'h00 & Data[11:0] < MIN_DIV) Kept = 0;                                 // the sampling of the SiFive version needs 2
    if (Store & Offset == 8'h18 & Data[1:0] == 1) Kept = 0;                                       // Table 88
    if (Store & Offset == 8'h40 & ~(Data[19:16] inside {[1:8]} & Data[1:0] == 0)) Kept = 0;       // 16.10.  The manual allows 0 too; it is not compared
    if (Write & (PendingQ >= 8 | Data[31])) Kept = 0;                                             // no byte is lost, and the reserved bits are 0
    if (Store & Offset inside {8'h50, 8'h54} & Data[3]) Kept = 0;
    if (Last & RxQ >= 8) Kept = 0;                                                                // and no answer
  end
`ifndef SIMULATION
  always_comb if (Check) own_software: assume (Kept);
`endif

  ///////////////////////////////////////////
  // The rules
  ///////////////////////////////////////////
  logic [2:0]  SteadyQ;                                    // cycles without an access
  always_ff @(posedge clk) SteadyQ <= Load | Store | reset ? 0 : SteadyQ + 3'(~&SteadyQ);
  logic [10:0] Before, Behind;                             // half periods of cssck, and of sckcs
  logic        Mono, Released;
  assign Before   = {2'b0, CsSck, 1'b0} + 11'(!Pha);
  assign Behind   = {2'b0, SckCs, 1'b0} + 11'(FPhaQ)
`ifdef KNOWN_INTERXFR
    + {2'b0, InterXfr, 1'b0}                               // SiFive waits interxfr in AUTO too, before sckcs
`endif
    ;
  assign Mono     = ((First ? cs : CsQ) ^ FDef) == (Mode == 3 ? 4'd0 : 4'd1 << FId);        // the selected pin, and no other.  With a delay of 0, CS and SCK change together
  assign Released = cs[FIdQ] != CsQ[FIdQ] & CsQ[FIdQ] != FDefQ[FIdQ] & EdgeQ != '1 & ~First;       // the pin of the last frame leaves its active level
`ifdef ENV_HOLD
  `define ENV_ANY
`endif
`ifdef ENV_FRAME
  `define ENV_ANY
`endif
`ifdef SIMULATION
  `define WHEN always_ff @(posedge clk)
`else
  `define WHEN always_comb
`endif
  `WHEN if (Check) begin
    if (LoadQ) m_register: assert (((Loaded ^ Register) & Fields) == 0);
    // 16.5, Table 83, when the controller had time to follow the last write
`ifndef ENV_FRAME
    if (WriteQ.Halves > Waits + 11'd4 & ~InFrame & ~Edge) m_idle: assert (sck == Pol);
`endif
    // 16.4, Table 84, 16.10, 16.11: each byte, once and in order, and its bits are stable around the edge at which the device samples
    if (Edge) m_written: assert (PendingQ != 0);
    if (Sample & Mine) m_bit: assert (MosiQ == Expect & mosi == Expect);
    if (Edge & InFrame) m_half: assert (EdgeQ == {11'd1, 12'd0});
`ifndef ENV_ANY
    // Table 88.  AUTO: "Assert/deassert CS at the beginning/end of each frame"
    if (Edge) m_select: assert (Mono);
    if (Mode == 0 & First) m_auto: assert (NewCs);
    // 16.9
    if (First & Mode != 3 & NewCs) m_cssck: assert (CsTime.Halves == Before & CsTime.Cycles <= SLACK);
    if (ActiveQ & ~Active & Mode == 0 & CleanQ & ~Setting) m_sckcs: assert (Edge ? Behind == 0 : EdgeQ.Halves == Behind & EdgeQ.Cycles <= SLACK);
    if (~ActiveQ & Active & CleanOffQ) m_intercs: assert (OffQ.Halves >= {2'b0, InterCs, 1'b0});
    if (First & ~NewCs & CleanQ) m_interxfr: assert (EdgeQ.Halves > {2'b0, InterXfr, 1'b0});
    // 16.8.  The selected pin stays active in a hold; and without one no pin stays active when all is sent
    if (HeldQ) m_hold: assert ((cs ^ Def) == 4'd1 << Id);
    if (RestQ & WriteQ.Halves > Waits + 11'd4 & LeftQ == 0) m_end: assert (((cs ^ Def) & ~(Mode == 2 ? 4'd1 << Id : 4'd0)) == 0);
`else
    // 16.1: "Hardware interlocks ensure that the current transfer completes before mode transitions and control register updates take effect"
    if (InFrame & ~Done) m_held: assert (cs == CsQ);
`ifdef ENV_HOLD
    // 16.9, "the delay between the last trailing edge of SCK and the deassertion of CS", here for every deassertion
    if (Released & ~InFrame) m_sckcs_any: assert (EdgeQ.Halves >= {2'b0, SckCs, 1'b0} + 11'(FPhaQ));
`endif
`endif
    // 16.12, Table 94
    if (Took) m_received: assert (RxQ != 0);
    if (Took & DueQ & RxAheadQ == 0 & AnswerLen == 8) m_answer: assert (Loaded[7:0] == Answer);
`ifndef KNOWN_SHORT
    if (Took & DueQ & RxAheadQ == 0 & AnswerLen != 8) m_answer_short: assert (((Loaded[7:0] ^ Answer) & Mask) == 0);
`endif
    if (LoadRxQ & Loaded[31]) m_arrives: assert (RxQ == 0 | AgeQ.Halves < 4);
    // 16.15, for FIFOs that do not change
    if (PendingQ == 0 & AgeQ.Halves > 4 & QuietQ.Halves > 4 & SteadyQ > 4) m_irq: assert (irq == (Enable[0] & TxMark > 0 | Enable[1] & RxQ > 4'(RxMark)));
  end

`ifdef COVERS
  `include "spi_covers.svh"
`else
  `WHEN if (Check) begin
    cov_frame:  cover (Done & Mine & Byte == 8'h1d & FLen == 3);
    cov_answer: cover (Took & DueQ & RxAheadQ == 0 & Answer == 8'hA0 & AnswerLen == 3);
    cov_two:    cover (First & ~NewCs & CleanQ);
    cov_cs:     cover (ActiveQ & ~Active & Mode == 0 & CleanQ);
    cov_irq:    cover (irq & RxQ == 1 & ~Enable[0]);
  end
`endif
endmodule
