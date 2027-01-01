///////////////////////////////////////////
// access_equiv.sv
//
// Purpose: Prove the memory map, access faults, loads, stores and instruction fetch of rv32imc_spec against Sail
//
// A component of the CORE-V-WALLY configurable RISC-V project.
// https://github.com/openhwgroup/cvw
//
// Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
//
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
////////////////////////////////////////////////////////////////////////////////////////////////

// Combinational: one load, store or fetch from any state.  Sail's memory is one arbitrary aligned word (memory.sail).
// The memory maps of config.vh and sail.json are compared for every address, size, load and store.  The accesses that only one of the
// two accepts are listed exactly below, and each kind of them is covered.

`include "config.vh"
import cvw::*;
`include "parameter-defs.vh"

module access_equiv (
  input logic [31:0] Instr
);
  logic [31:0] PC, MemAdr, RdVal, StoreWord, WriteMask, XIn[32], XOut[32], Adr;
  logic        FetchFault, Illegal, Load, Store, Misaligned, AccessFault, RdWrite, Ok;
  logic [4:0]  Rd;
  logic [3:0]  StoreStrb;
  logic [1:0]  MemSize;
  logic        Word, Ram, Clint, ClintReg, Sig, SigReg, SigRefused, Plic, Uart, UartPage, Pwm, PwmPage, Spi, Gpio, GpioPage;
  logic        WrongSize, PageTail, ClintOther, SigOther;
  logic [31:0] DeviceWord;
  logic [63:0] TimeExp, TimeCmpExp;
  logic [3:0]  SigExp;                           // MEI, SEI, MSI and SSI of Sail's interrupt generator

  `include "sail_state.svh"
  sail_toplevel sail_globals(.arg0(Instr), .sail_return(Ok), .*);
  assign XIn[0]  = '0;
  assign XOut[0] = '0;
  assign {XIn[1], XOut[1]} = {in_x1, out_x1};
  assign {XIn[2], XOut[2]} = {in_x2, out_x2};
  assign {XIn[3], XOut[3]} = {in_x3, out_x3};
  assign {XIn[4], XOut[4]} = {in_x4, out_x4};
  assign {XIn[5], XOut[5]} = {in_x5, out_x5};
  assign {XIn[6], XOut[6]} = {in_x6, out_x6};
  assign {XIn[7], XOut[7]} = {in_x7, out_x7};
  assign {XIn[8], XOut[8]} = {in_x8, out_x8};
  assign {XIn[9], XOut[9]} = {in_x9, out_x9};
  assign {XIn[10], XOut[10]} = {in_x10, out_x10};
  assign {XIn[11], XOut[11]} = {in_x11, out_x11};
  assign {XIn[12], XOut[12]} = {in_x12, out_x12};
  assign {XIn[13], XOut[13]} = {in_x13, out_x13};
  assign {XIn[14], XOut[14]} = {in_x14, out_x14};
  assign {XIn[15], XOut[15]} = {in_x15, out_x15};
  assign {XIn[16], XOut[16]} = {in_x16, out_x16};
  assign {XIn[17], XOut[17]} = {in_x17, out_x17};
  assign {XIn[18], XOut[18]} = {in_x18, out_x18};
  assign {XIn[19], XOut[19]} = {in_x19, out_x19};
  assign {XIn[20], XOut[20]} = {in_x20, out_x20};
  assign {XIn[21], XOut[21]} = {in_x21, out_x21};
  assign {XIn[22], XOut[22]} = {in_x22, out_x22};
  assign {XIn[23], XOut[23]} = {in_x23, out_x23};
  assign {XIn[24], XOut[24]} = {in_x24, out_x24};
  assign {XIn[25], XOut[25]} = {in_x25, out_x25};
  assign {XIn[26], XOut[26]} = {in_x26, out_x26};
  assign {XIn[27], XOut[27]} = {in_x27, out_x27};
  assign {XIn[28], XOut[28]} = {in_x28, out_x28};
  assign {XIn[29], XOut[29]} = {in_x29, out_x29};
  assign {XIn[30], XOut[30]} = {in_x30, out_x30};
  assign {XIn[31], XOut[31]} = {in_x31, out_x31};
  assign PC = 32'h80000000;                      // any fetchable address: a load or store does not use the PC
  rv32imc_spec #(P) spec(.Raw(Instr), .PC, .Rs1Val(XIn[Instr[19:15]]), .Rs2Val(XIn[Instr[24:20]]), .LoadWord(ClintReg | SigReg ? DeviceWord : in_w_data),
    .Product('0), .Quotient('0), .Remainder('0), .FetchFault, .Illegal, .Load, .Store, .Misaligned, .AccessFault, .MemAdr, .MemSize, .StoreStrb,
    .StoreWord, .Rd, .RdVal, .RdWrite);

  always_comb begin
    // Only 32-bit loads and stores.  decode_equiv.sv proves which words those are; compressed ones expand to them.
    data_word: assume ((Load | Store) & ~Illegal & Instr[1:0] == 2'b11);
    machine_or_user: assume (in_cur_privilege == Machine | in_cur_privilege == User);
    // step_equiv.sv proves that no instruction changes these
    csrs: assume (in_misa.bits == 32'h40101104 & (in_mstatus.bits & ~64'h221888) == 0 &
                  in_mstatus.bits[12] == in_mstatus.bits[11] & in_menvcfg.bits == 0);
    // The one word of memory is the one accessed
    window: assume (in_w_base == {MemAdr[31:2], 2'b00});
  end

  ///////////////////////////////////////////
  // Memory maps, for aligned accesses
  ///////////////////////////////////////////

  function automatic logic InRange(input logic [31:0] Adr, input logic [63:0] Base, Range);
    InRange = ((Adr ^ Base[31:0]) & ~Range[31:0]) == 32'b0;
  endfunction

  assign Adr      = MemAdr;
  assign Word     = MemSize == 2'b10;
  assign Ram      = InRange(Adr, P.DTIM_BASE, P.DTIM_RANGE);
  assign Clint    = InRange(Adr, P.CLINT_BASE, P.CLINT_RANGE);
  assign Plic     = InRange(Adr, P.PLIC_BASE,  P.PLIC_RANGE);
  assign Spi      = InRange(Adr, P.SPI_BASE,   P.SPI_RANGE);
  assign Uart     = InRange(Adr, P.UART_BASE,  P.UART_RANGE);
  assign Pwm      = InRange(Adr, P.PWM_BASE,   P.PWM_RANGE);
  assign Gpio     = InRange(Adr, P.GPIO_BASE,  P.GPIO_RANGE);
  assign UartPage = InRange(Adr, P.UART_BASE,  64'hFFF);          // a region of Sail has at least a page
  assign PwmPage  = InRange(Adr, P.PWM_BASE,   64'hFFF);
  assign GpioPage = InRange(Adr, P.GPIO_BASE,  64'hFFF);
  // the registers of Sail's CLINT, which takes only words: msip, mtimecmp and mtime
  assign ClintReg = Clint & Word & Adr[15:0] inside {16'h0000, 16'h4000, 16'h4004, 16'hBFF8, 16'hBFFC};
  // Sail's interrupt generator lies in the PLIC.  It takes words at 0 and 4, but at 4 no store that sets a reserved bit.
  assign Sig        = InRange(Adr, P.PLIC_BASE, 64'h1F);
  assign SigReg     = Sig & Word & Adr[4:3] == 2'b00;
  assign SigRefused = SigReg & Adr[2] & Store & (StoreWord & 32'h7FFFF5F5) != 0;

  // Accepted by Sail only: sizes that the device does not take, and the page after a small device
  assign WrongSize  = ((Plic & ~Sig | Spi | Pwm | Gpio) & ~Word) | (Uart & MemSize != 2'b00);
  assign PageTail   = (UartPage & ~Uart) | (PwmPage & ~Pwm) | (GpioPage & ~Gpio);
  // Accepted by the core only: the rest of the CLINT and of the interrupt generator
  assign ClintOther = Clint & ~ClintReg;
  assign SigOther   = Sig & Word & (~SigReg | SigRefused);

  ///////////////////////////////////////////
  // Devices that Sail answers itself: the word that a load gets, and the registers after a store
  ///////////////////////////////////////////
  always_comb
    case ({Sig, Adr[15:0]})
      {1'b0, 16'h0000}: DeviceWord = in_msip;
      {1'b0, 16'h4000}: DeviceWord = in_mtimecmp[31:0];
      {1'b0, 16'h4004}: DeviceWord = in_mtimecmp[63:32];
      {1'b0, 16'hBFF8}: DeviceWord = in_mtime[31:0];
      {1'b0, 16'hBFFC}: DeviceWord = in_mtime[63:32];
      {1'b1, 16'h0000}: DeviceWord = 32'h00010001;               // the version of the interrupt generator
      default:          DeviceWord = 32'b0;
    endcase
  always_comb begin
    TimeExp    = in_mtime;
    TimeCmpExp = in_mtimecmp;
    SigExp     = {in_sig_meip, in_sig_seip, in_sig_msip, in_sig_ssip};
    if (Ok & Store & ClintReg)
      case (Adr[15:0])
        16'h4000: TimeCmpExp[31:0]  = StoreWord;
        16'h4004: TimeCmpExp[63:32] = StoreWord;
        16'hBFF8: TimeExp[31:0]     = StoreWord;
        16'hBFFC: TimeExp[63:32]    = StoreWord;
        default: ;
      endcase
    // bit 31 is the new level of the interrupts whose bits are set
    if (Ok & Store & SigReg & Adr[2])
      SigExp = StoreWord[31] ? SigExp | {StoreWord[11], StoreWord[9], StoreWord[3], StoreWord[1]}
                             : SigExp & ~{StoreWord[11], StoreWord[9], StoreWord[3], StoreWord[1]};
  end

  logic NoStore;                                 // for uncompared.txt
  assign NoStore = ~(Ok & out_w_ram & Store);

  always_comb if ((Load | Store) & ~Illegal) begin
    no_exception: assert (~sail_have_exception);
    if (Misaligned) begin
      misaligned: assert (~Ok & out_w_cause == (Store ? 6 : 4) & out_w_tval == MemAdr);
    end else begin
      sail_only: assert ((Ok & AccessFault) == (WrongSize | PageTail));
      wally_only: assert ((~Ok & ~AccessFault) == (ClintOther | SigOther));
      if (~Ok) fault: assert (out_w_cause == (Store ? 7 : 5) & out_w_tval == MemAdr);
      if (Ram) ram: assert (Ok & ~AccessFault);
      // Sail answers the words of its own devices, and everything else that it accepts is the memory of memory.sail
      if (Ok) answer: assert (out_w_ram == ~(ClintReg | SigReg));
    end
    if (Ok & out_w_ram & Store) begin
      st_adr:  assert (out_w_adr == MemAdr & out_w_size == 32'(1) << MemSize);
      st_strb: assert (StoreStrb == 4'(((5'd1 << out_w_size[2:0]) - 5'd1) << MemAdr[1:0]));    // just the bytes that Sail writes
      st_data: assert (((out_w_write << {MemAdr[1:0], 3'b000}) & WriteMask) == (StoreWord & WriteMask));
    end
    if (~Ok) no_write: assert (~out_w_ram);
    // A store to Sail's own devices changes what a word with the data of the specification changes, and nothing else does
    if (Ok & Store & (ClintReg | SigReg)) dev_strb: assert (StoreStrb == 4'b1111);
    // A load or store changes no register of Sail but rd and those of its own devices, which follow
    rest:     assert (sail_rest);
    memory:   assert (out_w_base == in_w_base & out_w_data == in_w_data);
    dev_msip: assert (out_msip[0] == ((Ok & Store & ClintReg & Adr[15:0] == 16'h0000) ? StoreWord[0] : in_msip[0]) & out_msip[31:1] == in_msip[31:1]);
    dev_time: assert (out_mtime == TimeExp & out_mtimecmp == TimeCmpExp);
    dev_sig:  assert ({out_sig_meip, out_sig_seip, out_sig_msip, out_sig_ssip} == SigExp);
    cov_load:   cover (Ok & Load & Ram & RdWrite & MemSize == 2'b00 & RdVal[31]);
    cov_store:  cover (Ok & Store & Ram & MemSize == 2'b01 & MemAdr[1]);
    cov_mis:    cover (Misaligned & Store);
    cov_fault:  cover (~Ok & ~Misaligned & Load & AccessFault);
    // Every kind of difference between the maps occurs, for loads and stores
    if (~Misaligned) begin
      cov_size_plic:   cover (Ok & AccessFault & Plic & Load);
      cov_size_spi:    cover (Ok & AccessFault & Spi & Store);
      cov_size_pwm:    cover (Ok & AccessFault & Pwm & Load);
      cov_size_gpio:   cover (Ok & AccessFault & Gpio & Store);
      cov_size_uart:   cover (Ok & AccessFault & Uart & Load);
      cov_tail_uart:   cover (Ok & AccessFault & UartPage & ~Uart & Store);
      cov_tail_pwm:    cover (Ok & AccessFault & PwmPage & ~Pwm & Word & Load);
      cov_tail_gpio:   cover (Ok & AccessFault & GpioPage & ~Gpio & Word & Store);
      cov_clint_word:  cover (~Ok & ~AccessFault & Clint & Word & Load);
      cov_clint_size:  cover (~Ok & ~AccessFault & Clint & Adr[15:0] == 16'h4000 & Store);
      cov_sig_offset:  cover (~Ok & ~AccessFault & Sig & Adr[4:3] != 2'b00 & Load);
      cov_sig_reserved: cover (~Ok & ~AccessFault & SigReg & Store);
      cov_dev_load:    cover (Ok & ~AccessFault & ClintReg & Load & RdWrite & RdVal != in_w_data);
      cov_dev_store:   cover (Ok & ~AccessFault & SigReg & Adr[2] & Store & out_sig_meip & ~in_sig_meip);
    end
  end
  assign WriteMask = {{8{StoreStrb[3]}}, {8{StoreStrb[2]}}, {8{StoreStrb[1]}}, {8{StoreStrb[0]}}};
  for (genvar i = 1; i < 32; i++) begin : regs
    always_comb if ((Load | Store) & ~Illegal) begin
      if (Ok) eq_reg: assert (XOut[i] == ((RdWrite & Rd == i) ? RdVal : XIn[i]));
      if (~Ok | Store) keep_reg: assert (XOut[i] == XIn[i]);
    end
  end
endmodule
