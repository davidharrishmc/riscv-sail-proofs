///////////////////////////////////////////
// gpio_rules.sv
//
// Purpose: Rules for the GPIO, written from chapter 17 of the SiFive FU540-C000 Manual v1p4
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

module gpio_rules #(parameter LATE = 0, FUNCTION_ENABLES = 0) (      // LATE: the synchronizer has one more flop.  FUNCTION_ENABLES: a hardware function also sets the enables of its pin
  input  logic        clk, reset,
  input  logic        Load, Store,
  input  logic [7:0]  Offset,
  input  logic [31:0] StoreData,
  output logic [31:0] LoadData,
  input  logic [31:0] In,                                  // the pins as inputs
  input  logic [31:0] Function,                            // what the other device of a pin drives (own: PWM comparator i has pin i)
  input  logic [63:0] StartSync,                           // the flops of the synchronizer have no reset.  Their first value
  input  logic [31:0] StartValue,
  output logic [31:0] Out, OutEnable,
  output logic        Interrupt
);
  // the order of Table 104 from rise_ie: enable and pending bits of rise, fall, high and low
  logic [31:0]      InputEnable, OutputEnable, OutputValue, FunctionEnable, FunctionSelect, Invert;
  logic [3:0][31:0] Enable, Pending, Condition;
  logic [31:0]      Pin, PinQ, Sync1, Sync2, Value, Driven;
  logic [3:0]       Active;
  logic             Started = 1'b0;

  // "Reading the input_val register returns the actual value of the pin gated by input_en".  The value of a pin that is an output is what
  // it drives.  "Inputs are synchronized before being sampled": own is that this takes 3 cycles in all
  assign Pin = (OutEnable & Out | ~OutEnable & In) & InputEnable & ~(FUNCTION_ENABLES ? 32'(Active) : 32'd0);
  always_ff @(posedge clk) begin
    Started <= 1'b1;
    PinQ    <= Pin;
    if (~Started) {Sync1, Sync2, Value} <= {StartSync, StartValue};
    else          {Sync1, Sync2, Value} <= {LATE ? PinQ : Pin, Sync1, Sync2};
  end

  // "The interrupt can be driven by rising or falling edges, or by level values"
  assign Condition = {~Value, Value, Value & ~Sync2, Sync2 & ~Value};
  // "interrupts can be enabled for each GPIO bit individually"
  assign Interrupt = |(Enable & Pending);

  // iof_en and iof_sel: "I/O function enable" and "select".  Own: only pins 3:0 have a function, and only function 0
  assign Active    = FunctionEnable[3:0] & ~FunctionSelect[3:0];
  assign Driven    = {OutputValue[31:4], Active & Function[3:0] | ~Active & OutputValue[3:0]};
  // "The software-writable out_xor register is combined with the output to invert it"
  assign Out       = Driven ^ Invert;
  assign OutEnable = OutputEnable | (FUNCTION_ENABLES ? 32'(Active) : 32'd0);

  always_comb begin
    LoadData = 0;                                          // own: also at pue and ds, which this GPIO does not have
    case (Offset)
      8'h00: LoadData = Value;
      8'h04: LoadData = InputEnable;
      8'h08: LoadData = OutputEnable;
      8'h0C: LoadData = OutputValue;                       // "Reading the output_val register returns the written value"
      8'h38: LoadData = FunctionEnable;
      8'h3C: LoadData = FunctionSelect;
      8'h40: LoadData = Invert;
      default: ;
    endcase
    for (int i = 0; i < 4; i++) begin
      if (Offset == 8'(8'h18 + 8*i)) LoadData = Enable[i];
      if (Offset == 8'(8'h1C + 8*i)) LoadData = Pending[i];
    end
  end

  always_ff @(posedge clk)
    if (reset) {InputEnable, OutputEnable, OutputValue, FunctionEnable, FunctionSelect, Invert, Enable, Pending} <= 0;   // "reset to 0"
    else begin
      // "Once the interrupt is pending, it will remain set until a 1 is written to the *_ip register at that bit".  Own: a condition in the
      // cycle of the write sets the bit again
      for (int i = 0; i < 4; i++) begin
        Pending[i] <= Pending[i] | Condition[i];
        if (Store & Offset == 8'(8'h1C + 8*i)) Pending[i] <= Pending[i] & ~StoreData | Condition[i];
        if (Store & Offset == 8'(8'h18 + 8*i)) Enable[i]  <= StoreData;
      end
      if (Store) case (Offset)
        8'h04: InputEnable    <= StoreData;
        8'h08: OutputEnable   <= StoreData;
        8'h0C: OutputValue    <= StoreData;
        8'h38: FunctionEnable <= StoreData;
        8'h3C: FunctionSelect <= StoreData;
        8'h40: Invert         <= StoreData;
        default: ;
      endcase
    end
endmodule
