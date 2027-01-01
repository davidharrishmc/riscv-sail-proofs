///////////////////////////////////////////
// pwm_rules.sv
//
// Purpose: Rules for the PWM, written from chapter 14 of the SiFive FU540-C000 Manual v1p4
//
// A component of the CORE-V-WALLY configurable RISC-V project.
// https://github.com/openhwfoundation/cvw
//
// Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
//
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
////////////////////////////////////////////////////////////////////////////////////////////////

// The quotations are from that manual.  It is not a formal specification, and these rules are our reading of it.  What it does not say
// and the rules take from the RTL is marked "own".

// KNOWN_CENTER and KNOWN_CARRY: two rules as SiFive's PWM has them, which is not what the manual says
module pwm_rules #(parameter KNOWN_CENTER = 0, KNOWN_CARRY = 0) (
  input  logic        clk, reset,
  input  logic        Load, Store,
  input  logic [7:0]  Offset,
  input  logic [31:0] StoreData,
  output logic [31:0] LoadData,
  output logic [3:0]  Interrupt, Gpio
);
  // Table 71
  typedef struct packed {
    logic [3:0] Pending, Gang, Reserved4, Center;
    logic [1:0] Reserved2;
    logic       OneShot, Always, Reserved1, Deglitch, ZeroCmp, Sticky;
    logic [3:0] Reserved0, Scale;
  } config_t;
  config_t          Config, ConfigNew;
  logic [30:0]      Count;                                 // "pwmcount[30:0], and bit 31 of pwmcount returns a zero when read"
  logic [3:0][15:0] Compare;
  logic [15:0]      Scaled;
  logic [3:0]       High, Falling;
  logic             CycleEnd, CarryOut, Enabled, Hold;
  logic [46:0]      Next;

  // "The value in pwmscale is the bit position within the pwmcount register of the start of a cmpwidth-bit pwms field"
  assign Scaled = Count[Config.Scale +: 16];
  // "The counter increments by one each cycle only if any of the enabled conditions are true"
  assign Enabled = Config.Always | Config.OneShot;
  // "a carry out of the high bit of the pwms incrementer just before the counter wraps to zero"
  assign Next     = 47'(Count) + 47'd1;
  assign CarryOut = KNOWN_CARRY ? 1'((47'(Count) ^ Next) >> (6'(Config.Scale) + 6'd17)) :       // the carry out of the bit above pwms
                                  &Scaled & Next[Config.Scale +: 16] == 0;

  // "The output of each comparator is high whenever the value of pwms is greater than or equal to the corresponding pwmcmp".  "The center bit
  // changes the comparator to compare with the bitwise inverted pwms value whenever the MSB of pwms is high"
  always_comb
    for (int i = 0; i < 4; i++) begin
      Falling[i] = Config.Center[i] & Scaled[15];
      High[i]    = (Falling[i] ? 16'hffff - Scaled : Scaled) >= Compare[i];
    end

  // "If the pwmzerocomp bit is set, when pwms reaches or exceeds pwmcmp0, pwmcount is cleared to zero and the current PWM cycle is completed.
  // Otherwise, the counter is allowed to wrap around".  Own: in center mode this is the output of comparator 0, and it needs no enable
  assign CycleEnd = Config.ZeroCmp & High[0] | Enabled & CarryOut;

  // "The pwmcmpXip bits are fed to the PLIC".  "When the gang bit is set, comparator X fires and raises its gpio signal.  When comparator X+1 (or
  // pwmcmp0 for pwmcmp3) fires, the output is reset to zero"
  assign Interrupt = Config.Pending;
  assign Gpio      = Config.Pending & ~(Config.Gang & {Config.Pending[0], Config.Pending[3:1]});

  always_comb begin
    ConfigNew = Config;
    // "pwmenoneshot is reset to zero once the counter resets".  Own: also when a write sets it in that cycle
    if (Store & Offset == 8'h00) ConfigNew = StoreData & 32'hff0f_370f;       // the fields that are not reserved
    if (CycleEnd) ConfigNew.OneShot = 1'b0;
    // The comparator results are captured in the pending bits.  "pwmsticky disallows the ip registers from clearing if they are already set".
    // pwmdeglitch: "capture any high output of a PWM comparator in a sticky bit and prevent the output falling again within the same PWM cycle".
    // "In center mode, the deglitch circuit allows one 0-to-1 transition during the first half of the cycle and one 1-to-0 transition during
    // the second half".  Own: a new cycle starts for the pending bits one cycle after the counter resets, when High is that of the new count
    if (~(Store & Offset == 8'h00))
      for (int i = 0; i < 4; i++)
        if (KNOWN_CENTER & Falling[i]) ConfigNew.Pending[i] = High[i];       // neither pwmdeglitch nor pwmsticky acts
        else if (Falling[i]) ConfigNew.Pending[i] = High[i] & (Config.Pending[i] | ~Config.Deglitch) | Config.Pending[i] & Config.Sticky;
        else            ConfigNew.Pending[i] = High[i] | Config.Pending[i] & Hold;
  end

  always_comb begin
    LoadData = 0;
    case (Offset)
      8'h00: LoadData = Config;
      8'h08: LoadData = {1'b0, Count};
      8'h10: LoadData = {16'b0, Scaled};
      default: ;
    endcase
    for (int i = 0; i < 4; i++) if (Offset == 8'(8'h20 + 4*i)) LoadData = {16'b0, Compare[i]};
  end

  always_ff @(posedge clk) begin
    // Figure 6 has a register here, so pwmdeglitch and pwmsticky act on the pending bits one cycle after they are written.  A pending bit
    // that is written together with a new pwmsticky can still fall in that cycle, although the text says that it may not
    Hold <= Config.Deglitch & ~CycleEnd | Config.Sticky;
    if (reset) begin                                       // the manual resets only the two enables.  The other values are own
      Config <= 0; Count <= 0; Compare <= '1;
    end else begin
      Config <= ConfigNew;
      if (CycleEnd)     Count <= 0;
      else if (Enabled) Count <= Next[30:0];
      if (Store) begin                                     // own: a write of a counter wins
        if (Offset == 8'h08) Count <= StoreData[30:0];
        if (Offset == 8'h10) Count <= 31'(StoreData[15:0]) << Config.Scale;
        for (int i = 0; i < 4; i++) if (Offset == 8'(8'h20 + 4*i)) Compare[i] <= StoreData[15:0];
      end
    end
  end
endmodule
