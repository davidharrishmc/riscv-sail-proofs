///////////////////////////////////////////
// uart_rules.sv
//
// Purpose: Rules for the registers, FIFOs and interrupts of the UART, written from chapter 8 of the PC16550D data sheet (June 1995)
//
// A component of the CORE-V-WALLY configurable RISC-V project.
// https://github.com/openhwfoundation/cvw
//
// Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
//
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
////////////////////////////////////////////////////////////////////////////////////////////////

// The quotations are from that data sheet.  It is not a formal specification, and these rules are our reading of it.  What it does not say
// and the rules take from the RTL is marked "own".  The serial side gives the inputs Rx* and Tx*; uart_send.sv and uart_receive.sv have the lines.

module uart_rules (
  input  logic       clk, reset,
  input  logic       Read, Write,                          // of this cycle
  input  logic [2:0] A,
  input  logic [7:0] Din,
  output logic [7:0] Dout,
  input  logic       RxDone,                               // a character has been received
  input  logic [7:0] RxData,
  input  logic [2:0] RxError,                              // break, framing, parity
  input  logic       Pulse,                                // one of the 16 baud pulses of a bit
  input  logic       TxLoad,                               // a character goes to the transmitter shift register
  input  logic       TxBusy,                               // the shift register has a character
  input  logic       TxLastStop,                           // the last stop bit begins (uart_send.sv)
  output logic [7:0] TxNext,
  input  logic       CTSb, DSRb, RIb, DCDb,                // synchronized
  output logic       RTSb, DTRb, OUT1b, OUT2b, INTR, RXRDYb, TXRDYb
);
  logic [7:0]       LCR, SCR, DLL, DLM;
  logic [3:0]       IER, Trigger, Delta;
  logic [1:0]       TriggerSelect;
  logic [4:0]       MCR;
  logic             FifoMode;
  logic [15:0][7:0] Rx, Tx;                                // entry 0 is the oldest.  In the 16450 mode only entry 0 is in use
  logic [15:0][2:0] RxFlags;                               // "this error is associated with the particular character in the FIFO it applies to"
  logic [4:0]       RxCount, TxCount;
  logic             Overrun, FifoError, Squash, ThreQ, TemtQ;
  logic [2:0]       Line;                                  // break, framing and parity error in the line status
  logic             RxTimeout, TxDelay, HadTwo, DmaMode, RxReady, TxReady;
  logic [9:0]       Quiet, FourTimes;                      // baud pulses since the last character was received or read
  logic             CTSbQ, DSRbQ, RIbQ, DCDbQ;

  // The registers of this access.  "DLAB must be set high to access the Divisor Latches"
  logic Dlab, ReadRBR, WriteTHR, ReadLSR, ReadMSR, ReadIIR, WriteFCR, ModeChange, ClearRx, ClearTx;
  assign Dlab       = LCR[7];
  assign ReadRBR    = Read  & A == 0 & ~Dlab;
  assign WriteTHR   = Write & A == 0 & ~Dlab;
  assign ReadIIR    = Read  & A == 2;
  assign WriteFCR   = Write & A == 2;
  assign ReadLSR    = Read  & A == 5;
  assign ReadMSR    = Read  & A == 6;
  // "When changing from the FIFO Mode to the 16450 Mode and vice versa, data is automatically cleared from the FIFOs".  "Writing a 1 to FCR1
  // clears all bytes in the RCVR FIFO", FCR2 those in the XMIT FIFO.  "This bit [0] must be a 1 when other FCR bits are written to"
  assign ModeChange = WriteFCR & Din[0] != FifoMode;
  assign ClearRx    = ModeChange | WriteFCR & Din[0] & Din[1];
  assign ClearTx    = ModeChange | WriteFCR & Din[0] & Din[2];

  // Line status
  logic [4:0] RxSize;
  logic       RxFull, Thre, Temt, Pop, Push, Later;
  assign RxSize = FifoMode ? 5'd16 : 5'd1;
  assign RxFull = RxCount == RxSize & ~ReadRBR;
  assign Pop    = ReadRBR & RxCount != 0;
  // "The character in the shift register is overwritten, but it is not transferred to the FIFO".  In the 16450 mode it "destroys the previous character"
  assign Push   = RxDone & (~FifoMode | ~RxFull);
  // "In the FIFO mode this bit is set when the XMIT FIFO is empty".  TEMT: "THR and TSR are both empty"
  assign Thre   = TxCount == 0 & ~(FifoMode & TxDelay);
  assign Temt   = Thre & ~TxBusy;
  always_comb begin
    Later = 1'b0;                                          // an error behind the character at the top of the FIFO
    for (int i = 1; i < 16; i++) if (i < RxCount & RxFlags[i] != 0) Later = 1'b1;
  end

  // 8.11: a timeout occurs if "at least one character is in the FIFO, the most recent serial character received was longer than 4 continuous character
  // times ago (if 2 stop bits are programmed the second one is included)", and "the most recent CPU read of the FIFO" too.  Own: "longer than" is "at least"
  assign FourTimes = 64 * (10'd7 + 10'(LCR[1:0]) + 10'(LCR[3])) + (~LCR[2] ? 0 : LCR[1:0] == 0 ? 32 : 64);       // 4 characters of 16 pulses a bit
  assign RxTimeout = Quiet >= FourTimes;

  // Table IV, from the highest priority
  logic [3:0] Id;
  logic       ThreIntr;
  assign Trigger  = TriggerSelect == 0 ? 1 : TriggerSelect == 1 ? 4 : TriggerSelect == 2 ? 8 : 14;
  // "Reading the IIR Register (if source of interrupt) or Writing into the Transmitter Holding Register" ends it.  "The first transmitter interrupt
  // after changing FCR0 will be immediate".  Own: enabling it in IER brings it back
  assign ThreIntr = Thre & (~Squash | WriteTHR | ModeChange | Write & A == 1 & ~Dlab & Din[1]);
  always_comb
    if      (IER[2] & (Overrun | Line != 0))                                Id = 4'b0110;
    else if (IER[0] & (FifoMode ? RxCount >= 5'(Trigger) : RxCount != 0))   Id = 4'b0100;
    else if (IER[0] & FifoMode & RxTimeout)                                 Id = 4'b1100;
    else if (IER[1] & ThreIntr)                                             Id = 4'b0010;
    else if (IER[3] & Delta != 0)                                           Id = 4'b0000;
    else                                                                    Id = 4'b0001;

  // Pins 24 and 29.  Mode 0: "in the 16450 Mode or in the FIFO Mode (FCR0 = 1, FCR3 = 0) and there is at least 1 character in the RCVR FIFO or RCVR
  // holding register, the RXRDY pin will be low active", and TXRDY when "there are no characters in the XMIT FIFO or XMIT holding register".
  // Mode 1: RXRDY is low from "the trigger level or the timeout has been reached" until "there are no more characters in the FIFO", and TXRDY from
  // "no characters in the XMIT FIFO" until "the XMIT FIFO is completely full".  Own: in mode 1 the pins follow one cycle later
  assign RXRDYb = FifoMode & DmaMode ? ~RxReady : RxCount == 0;
  assign TXRDYb = FifoMode & DmaMode ? ~TxReady : TxCount != 0;

  // Table II
  always_comb
    if (~Read) Dout = 0;                                   // own
    else case (A)
      0: Dout = Dlab ? DLL : FifoMode & RxCount == 0 ? 8'b0 : Rx[0];       // own: an empty FIFO reads 0
      1: Dout = Dlab ? DLM : {4'b0, IER};
      2: Dout = {FifoMode, FifoMode, 2'b0, Id};
      3: Dout = LCR;
      4: Dout = {3'b0, MCR};
      5: Dout = {FifoError & FifoMode, TemtQ, ThreQ, Line, Overrun, RxCount != 0};
      6: Dout = {~DCDb, ~RIb, ~DSRb, ~CTSb, Delta};        // the complements of the inputs.  With loop, uart_refine.sv gives the bits of the MCR
      7: Dout = SCR;
    endcase

  // 8.8: "When bit 0 is a logic 1, the DTR output is forced to a logic 0".  Loop: "the MODEM Control output pins are forced to their inactive state (high)"
  assign {OUT2b, OUT1b, RTSb, DTRb} = MCR[4] ? 4'b1111 : ~MCR[3:0];
  assign TxNext = Tx[0];

  always_ff @(posedge clk) begin
    INTR <= Id != 4'b0001;                                 // own: one cycle later
    {CTSbQ, DSRbQ, RIbQ, DCDbQ} <= {CTSb, DSRb, RIb, DCDb};
    if (reset) begin                                       // Table I.  Own: LCR is 3 and the divisor 1
      IER <= 0; LCR <= 8'h3; MCR <= 0; SCR <= 0; DLL <= 1; DLM <= 0; FifoMode <= 0; TriggerSelect <= 0; Delta <= 0; Overrun <= 0; Line <= 0;
      TxDelay <= 0; HadTwo <= 0; DmaMode <= 0; RxReady <= 0; TxReady <= 0; FifoError <= 0; Squash <= 0; Quiet <= 0; ThreQ <= 1; TemtQ <= 1; RxCount <= 0; TxCount <= 0; Rx[0] <= 0; RxFlags[0] <= 0;
    end else begin
      if (Write) case (A)
        0: if (Dlab) DLL <= Din;
        1: if (Dlab) DLM <= Din; else IER <= Din[3:0];
        2: begin FifoMode <= Din[0]; if (Din[0]) {TriggerSelect, DmaMode} <= {Din[7:6], Din[3]}; end
        3: LCR <= Din;
        4: MCR <= Din[4:0];
        7: SCR <= Din;
        default: ;
      endcase

      // The receiver
      if (Pop) for (int i = 0; i < 15; i++) {Rx[i], RxFlags[i]} <= {Rx[i+1], RxFlags[i+1]};
      if (ReadLSR & FifoMode) RxFlags[0] <= 0;             // the error at the top of the FIFO has been reported
      if (Push) begin
        if (ClearRx)       {Rx[0], RxFlags[0]} <= {RxData, RxError};       // own: a character that ends as the FIFO is cleared is kept
        else if (FifoMode) {Rx[4'(RxCount - Pop)], RxFlags[4'(RxCount - Pop)]} <= {RxData, RxError};
        else               {Rx[0], RxFlags[0]} <= {RxData, RxError};
      end
      if (ModeChange)    RxCount <= 0;                     // own: this also loses a character that ends in the same cycle
      else if (ClearRx)  RxCount <= 5'(Push);
      else if (FifoMode) RxCount <= RxCount + 5'(Push) - 5'(Pop);
      else               RxCount <= 5'(RxDone | RxCount != 0 & ~ReadRBR);

      // "it is cleared and the timer reset when the CPU reads one character".  "When a timeout interrupt has not occurred the timeout timer is reset
      // after a new character is received"
      if (~FifoMode | RxCount == 0 | Pop | ClearRx | RxDone & ~RxTimeout) Quiet <= 0;
      else if (Pulse & ~RxTimeout)                                        Quiet <= Quiet + 1;

      // "reset whenever the CPU reads the contents of the Line Status Register".  Own: an error in that cycle is kept
      Overrun <= Overrun & ~ReadLSR | RxDone & RxFull;     // "OE is indicated to the CPU as soon as it happens"
      // "This error is revealed to the CPU when its associated character is at the top of the FIFO"
      Line <= Line & {3{~ReadLSR}};
      if (Push & (~FifoMode | ClearRx | RxCount == 5'(Pop))) Line <= Line & {3{~ReadLSR}} | RxError;
      else if (Pop & FifoMode & RxCount > 1 & ~ClearRx)      Line <= Line & {3{~ReadLSR}} | RxFlags[1];
      // "LSR7 is set when there is at least one parity error, framing error or break indication in the FIFO.  LSR7 is cleared when the CPU reads
      // the LSR, if there are no subsequent errors in the FIFO"
      FifoError <= FifoMode & (FifoError & ~ReadLSR | Later | RxCount != 0 & RxFlags[0] != 0 & ~ReadLSR | Push & RxError != 0);
      // "for test": a write of the LSR
      if (Write & A == 5) begin {TemtQ, ThreQ, Line, Overrun} <= Din[6:1]; FifoError <= FifoError; end
      else {TemtQ, ThreQ} <= {Temt, Thre};                 // own: one cycle later

      // "The transmitter FIFO empty indications will be delayed 1 character time minus the last stop bit time whenever the following occurs: THRE = 1 and
      // there have not been at least two bytes at the same time in the transmit FIFO, since the last THRE = 1".  "The first transmitter interrupt after
      // changing FCR0 will be immediate".  Own: so is the one after clearing the FIFO with FCR2, and the time counts from the load of the shift register
      if (ClearTx | ~FifoMode)      TxDelay <= 0;
      else if (TxLoad)              TxDelay <= TxCount == 1 & ~HadTwo;
      else if (TxLastStop)          TxDelay <= 0;
      HadTwo  <= FifoMode & ~ClearTx & TxCount != 0 & (HadTwo | TxCount >= 2);
      RxReady <= FifoMode & (RxCount >= 5'(Trigger) | RxTimeout | RxReady & RxCount != 0);
      TxReady <= TxCount == 0 | ~FifoMode | TxReady & TxCount != 16;

      // The transmitter.  Own: in the 16450 mode a character that is written before the last one has left the holding register takes its place
      if (TxLoad) for (int i = 0; i < 15; i++) Tx[i] <= Tx[i+1];
      if (WriteTHR & ~FifoMode) Tx[0] <= Din;
      if (WriteTHR & FifoMode & TxCount != 16) Tx[4'(TxCount - TxLoad)] <= Din;
      if (ClearTx)       TxCount <= 0;
      else if (FifoMode) TxCount <= TxCount + 5'(WriteTHR & TxCount != 16) - 5'(TxLoad);   // own: a write to a full FIFO is lost
      else               TxCount <= 5'(WriteTHR | TxCount != 0 & ~TxLoad);
      Squash <= (Squash & ~(WriteTHR | ModeChange | Write & A == 1 & ~Dlab & Din[1])) | ReadIIR & Id == 4'b0010;

      // "set to a logic 1 whenever a control input from the MODEM changes state", for RI "from a low to a high state".  "reset to logic 0 whenever the
      // CPU reads the MODEM Status Register".  Own: a change in that cycle is kept
      Delta <= Write & A == 6 ? Din[3:0] : Delta & {4{~ReadMSR}} | {DCDb != DCDbQ, RIb & ~RIbQ, DSRb != DSRbQ, CTSb != CTSbQ};
    end
  end
endmodule
