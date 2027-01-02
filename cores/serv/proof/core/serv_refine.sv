// Refinement of serv_rf_top, with a model of its multiplier and divider, to serv_spec and serv_priv: environment, theorem and inductive invariant.
// Names: thm_* is what the README claims, inv_* are the helpers that make it inductive, env_* are the assumptions.
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

module serv_refine import serv_priv_pkg::*; (
  input logic        clk, rst,                               // free in every cycle, as all inputs
  input logic        timer_irq,
  input logic [31:0] ibus_rdt, dbus_rdt,
  input logic        ibus_ack, dbus_ack,
  input logic [31:2] AnyT,                                   // picks the tracked word
  input logic [31:0] AnyMem, AnyW, AnyRes
);
  ///////////////////////////////////////////
  // Core
  ///////////////////////////////////////////
  logic [31:0] ibus_adr, dbus_adr, dbus_dat, ext_rs1, ext_rs2, ext_rd;
  logic        ibus_cyc, dbus_cyc, dbus_we, ext_ready, mdu_valid;
  logic [3:0]  dbus_sel;
  logic [2:0]  ext_funct3;

  serv_rf_top #(.RESET_PC(32'd0), .COMPRESSED(1), .MDU(1), .WITH_CSR(1), .W(1)) dut(.clk, .i_rst(rst), .i_timer_irq(timer_irq),
    .o_ibus_adr(ibus_adr), .o_ibus_cyc(ibus_cyc), .i_ibus_rdt(ibus_rdt), .i_ibus_ack(ibus_ack),
    .o_dbus_adr(dbus_adr), .o_dbus_dat(dbus_dat), .o_dbus_sel(dbus_sel), .o_dbus_we(dbus_we), .o_dbus_cyc(dbus_cyc), .i_dbus_rdt(dbus_rdt), .i_dbus_ack(dbus_ack),
    .o_ext_rs1(ext_rs1), .o_ext_rs2(ext_rs2), .o_ext_funct3(ext_funct3), .i_ext_rd(ext_rd), .i_ext_ready(ext_ready), .o_mdu_valid(mdu_valid));
  mdu_model mdu(.i_clk(clk), .i_rst(rst), .i_mdu_rs1(ext_rs1), .i_mdu_rs2(ext_rs2), .i_mdu_op(ext_funct3), .i_mdu_valid(mdu_valid),
    .o_mdu_ready(ext_ready), .o_mdu_rd(ext_rd));

  // The run starts in reset.  Reset may also be asserted again, but not in the cycle in which a division finishes.
  // Every assumption stands alone, with its condition in its text and not in an "if" around it: ../common/assumptions.py compares the text, and refuses any other condition.
  logic        Started = 1'b0;
  logic        RstQ;                                         // the cycle before was in reset
  logic [31:2] T;                                            // word address of the tracked word
  always_ff @(posedge clk) begin
    Started <= 1'b1;
    RstQ    <= rst;
    if (~Started) T <= AnyT;
  end
  always_comb env_reset: assume (Started | rst);
  always_comb env_divreset: assume (~rst | ~mdu.div_ready);

  ///////////////////////////////////////////
  // Phases of an instruction
  ///////////////////////////////////////////
  typedef enum logic [2:0] {FETCH, RD1, RD2, PASS1, WAIT, TR1, TR2, PASS2} phase_t;   // TR1, TR2: read mtvec after a misaligned address
  phase_t      Ph;
  logic [4:0]  K;                                            // bit number in a pass
  logic [1:0]  Tail;                                         // cycles since the fetch began, up to 2: the last register writes are still on their way
  logic        Boot;                                         // no instruction since reset
  logic        Ack;                                          // the core takes an instruction
  logic        Done;                                         // and finishes it
  assign Ack  = dut.cpu.wb_ibus_ack;
  assign Done = dut.cpu.ctrl_pc_en & dut.cpu.cnt_done;

  ///////////////////////////////////////////
  // Specification machine.  The state is that before the instruction, until Done
  ///////////////////////////////////////////
  csrs_t             S, N;
  logic [31:0]       SpecPC, SpecMem, BusMem;
  logic [31:1][31:0] SpecRF;
  logic [31:0]       Raw;                                    // the instruction as the core took it
  logic              IrqQ;                                   // the interrupt line in that cycle
  logic              Undefined, UndefinedQ;                  // a step that serv_priv.sv does not cover has begun

  logic [31:0] SInstr, ExecNextPC, NextPC, ExecVal, MemAdr, StoreData, CsrVal, CsrNew, Rs1V, Rs2V, Word;
  logic        Comp, Illegal, Sys, Csr, Fence, FenceI, Jump, Branch, Taken, RdWrite, Load, Store, MulDiv, Misaligned, Trap, Mret, Covered, Alias, TakeInt;
  logic [4:0]  Rd;
  logic [2:0]  MulDivOp;
  logic [3:0]  Strb;
  assign Rs1V = SInstr[19:15] == 0 ? '0 : SpecRF[SInstr[19:15]];
  assign Rs2V = SInstr[24:20] == 0 ? '0 : SpecRF[SInstr[24:20]];
  assign Word = MemAdr[31:2] == T ? SpecMem : AnyW;
  assign TakeInt = IrqQ & S.MIE & S.MTIE;
  serv_spec spec(.Raw, .PC(SpecPC), .Rs1Val(Rs1V), .Rs2Val(Rs2V), .Word, .MulDivRes(AnyRes),
    .Instr(SInstr), .Compressed(Comp), .Illegal, .Sys, .Csr, .Fence, .FenceI, .NextPC(ExecNextPC), .Jump, .Branch, .Taken,
    .RdWrite, .Rd, .RdVal(ExecVal), .Load, .Store, .MulDiv, .MulDivOp, .MemAdr, .Misaligned, .Strb, .StoreData);
  serv_priv priv(.S, .PC(SpecPC), .Instr(SInstr), .Rs1Val(Rs1V), .Illegal, .Sys, .Csr, .Store, .Misaligned, .MemAdr, .ExecNextPC, .IntTval(32'd0), .TakeInt,
    .N, .NextPC, .Trap, .Mret, .CsrVal, .CsrNew, .Covered, .Alias);

  // what the instruction has to do, computed in RD1
  typedef struct packed {
    logic [31:0] I, A, B, Val, Adr, Word, Data, NextPC, CsrNew;
    logic [3:0]  Strb;
    logic        Comp, Int, Trap, Mis, Mret, Csr, Load, Store, Fence, MulDiv, Jump, Branch, Taken, RdWrite, Alias;
    logic [4:0]  Rd;
    csrs_t       N;
  } rec_t;
  rec_t        E;
  logic [31:0] IntTval;                                      // what the core writes to mtval for an interrupt
  always_ff @(posedge clk) begin
    if (Ph == RD1)
      E <= '{I: SInstr, A: Rs1V, B: Rs2V, Val: Csr ? CsrVal : ExecVal, Adr: MemAdr, Word: MulDiv ? AnyRes : Word, Data: StoreData, NextPC: NextPC, CsrNew: CsrNew,
             Strb: Strb, Comp: Comp, Int: TakeInt, Trap: Trap, Mis: Misaligned & ~TakeInt, Mret: Mret & ~TakeInt, Csr: Csr & ~TakeInt, Load: Load, Store: Store,
             Fence: Fence, MulDiv: MulDiv, Jump: Jump, Branch: Branch, Taken: Taken, RdWrite: RdWrite & ~Trap, Alias: Alias, Rd: Rd, N: N};
    if (Ph == PASS2) IntTval[K] <= dut.wdata0;
  end
  csrs_t NewCSR;
  always_comb begin
    NewCSR = E.N;
    if (E.Int) NewCSR.Tval = {dut.wdata0, IntTval[30:0]};
  end

  // the register file after this cycle
  logic [35:0][31:0] RF, RFN;
  for (genvar r = 0; r < 36; r++)
    for (genvar p = 0; p < 16; p++) begin : rf
      assign RF[r][2*p+:2]  = dut.rf_ram.memory[16*r+p];
      assign RFN[r][2*p+:2] = dut.wen & dut.waddr == 10'(16*r+p) ? dut.wdata : RF[r][2*p+:2];
    end

  always_ff @(posedge clk)
    if (rst) begin
      SpecPC <= 32'd0;
      SpecMem <= AnyMem;
      UndefinedQ <= 1'b0;
    end else begin
      UndefinedQ <= Undefined;
      if (Ack) {Raw, IrqQ} <= {dut.cpu.wb_ibus_rdt, timer_irq};
      if (Ack & Boot) begin                                  // registers and CSRs that have no reset start with the value that the core has
        for (int r = 1; r < 32; r++) SpecRF[r] <= RFN[r];
        S.Scratch   <= RFN[32];
        S.Tvec      <= RFN[33];
        S.EPC       <= RFN[34];
        S.Tval      <= RFN[35];
        S.MIE       <= dut.cpu.mret ? dut.cpu.gen_csr.csr.mstatus_mpie : dut.cpu.gen_csr.csr.mstatus_mie;
        S.MPIE      <= dut.cpu.gen_csr.csr.mstatus_mpie;
        S.MTIE      <= 1'b0;
        S.CauseInt  <= ~dut.cpu.trap & dut.cpu.gen_csr.csr.mcause31;
        S.CauseCode <= dut.cpu.gen_csr.csr.mcause3_0;
      end
      if (Done) begin
        SpecPC <= E.NextPC;
        S      <= NewCSR;
        if (E.RdWrite) SpecRF[E.Rd] <= E.Val;
        if (E.Store & ~E.Trap & E.Adr[31:2] == T)
          for (int b = 0; b < 4; b++) if (E.Strb[b]) SpecMem[8*b+:8] <= E.Data[8*b+:8];
      end
    end

  // The claim ends at the steps in the table of ../../README.md, which is in serv_rows.sv.  Ended decides what is claimed.
  // Undefined is the same from serv_priv.sv, which is the file that is compared with Sail
  assign Undefined = UndefinedQ | (Ph == RD1 & ~Covered);
  logic Inside, Ended, EndedQ;
  serv_rows rows(.Instr(SInstr), .Rs1Val(Rs1V), .EPC(S.EPC), .Illegal, .TakeInt, .Inside);
  always_ff @(posedge clk) EndedQ <= ~rst & Ended;
  assign Ended = EndedQ | (Ph == RD1 & ~Inside);
  always_comb if (~rst) thm_covered: assert (Undefined == Ended);

  ///////////////////////////////////////////
  // Phases, as the specification expects them
  ///////////////////////////////////////////
  logic [4:0] Op, Sh;                                        // opcode and shift amount of E
  logic [2:0] F3;
  logic       IsShift, IsSlt, IsRight, Two, Bus;
  assign Op = E.I[6:2];
  assign F3 = E.I[14:12];
  assign Sh = Op[3] ? E.B[4:0] : E.I[24:20];
  assign IsShift = Op inside {5'b00100, 5'b01100} & ~E.MulDiv & F3[1:0] == 2'b01;
  assign IsSlt   = Op inside {5'b00100, 5'b01100} & ~E.MulDiv & F3[2:1] == 2'b01;
  assign IsRight = IsShift & F3[2];
  assign Bus     = (E.Load | E.Store | E.Fence) & ~E.Trap;
  assign Two     = ~E.Int & (IsShift | IsSlt | E.MulDiv | E.Load | E.Store | E.Fence | E.Jump | E.Branch);
  always_ff @(posedge clk)
    if (rst) begin
      Ph <= FETCH;
      {Boot, Tail, K} <= {1'b1, 2'd0, 5'd0};
    end else begin
      if (Ph == FETCH & Tail != 2'd2) Tail <= Tail + 2'd1;
      K <= Ph inside {PASS1, PASS2} ? K + 5'd1 : 5'd0;
      case (Ph)
        FETCH: if (Ack) {Ph, Boot} <= {RD1, 1'b0};
        RD1:   Ph <= RD2;
        RD2:   Ph <= Two ? PASS1 : PASS2;
        PASS1: if (K == 5'd31) Ph <= E.Mis ? TR1 : (Bus | E.MulDiv | (IsRight & Sh != 0)) ? WAIT : PASS2;
        WAIT:  if (dut.rf_wreq) Ph <= PASS2;
        TR1:   Ph <= TR2;
        TR2:   Ph <= PASS2;
        PASS2: if (K == 5'd31) {Ph, Tail} <= {FETCH, 2'd0};
      endcase
    end

  ///////////////////////////////////////////
  // Buses: an answer comes only to a request, and the memory gives what was stored
  ///////////////////////////////////////////
  always_ff @(posedge clk)
    if (rst) BusMem <= AnyMem;
    else if (dbus_ack & dbus_we & dbus_adr[31:2] == T)
      for (int b = 0; b < 4; b++) if (dbus_sel[b]) BusMem[8*b+:8] <= dbus_dat[8*b+:8];
  always_comb begin
    env_iack:   assume (~ibus_ack | (ibus_cyc & Tail != 2'd0));                              // not in the first cycle of the request: see bugs/README.md
    env_irdata: assume (~ibus_ack | ibus_adr[31:2] != T | ibus_rdt == BusMem);
    env_dack:   assume (~dbus_ack | dbus_cyc);
    env_drdata: assume (~dbus_ack | dbus_we | E.Fence | dbus_rdt == (dbus_adr[31:2] == T ? BusMem : E.Word));   // the machine took this value in RD1.  FENCE may read anything
    env_mdu:    assume (~mdu.o_mdu_ready | mdu.o_mdu_rd == E.Val);   // on the outputs of the model itself.  units/ proves it under thm_mduhold
  end

  logic MduRule;
  mdu_rule mdurule(.clk, .rst, .Valid(mdu_valid), .Ready(ext_ready), .Op(ext_funct3), .A(ext_rs1), .B(ext_rs2), .Rule(MduRule));

  ///////////////////////////////////////////
  // Theorem
  ///////////////////////////////////////////
  logic Live, Idle, Xfer;
  logic [31:0] PC4;
  assign Live = ~rst & ~Ended;
  // Live stands before every claim below, so a smaller Live would weaken them all.  This fails then
  always_comb thm_live: assert (Live == (~rst & ~Ended));
  assign Idle = Ph == FETCH & ~Boot & Tail == 2'd2;          // no write is on its way
  assign PC4  = SpecPC + 32'd4;
  always_ff @(posedge clk) if (Ph == RD1) Xfer <= 1'b0; else if (dbus_ack) Xfer <= 1'b1;
  logic [1:0] Fetched;                                       // answers of the instruction memory for this instruction
  always_ff @(posedge clk) if (rst | Ack) Fetched <= 2'd0; else if (ibus_ack) Fetched <= Fetched + 2'd1;
  logic        OpenI, OpenD;                                 // the cycle before had a request without answer
  logic [31:0] LastI;
  logic [68:0] LastD;
  always_ff @(posedge clk) begin
    OpenI <= ~rst & ibus_cyc & ~ibus_ack;
    OpenD <= ~rst & dbus_cyc & ~dbus_ack;
    LastI <= ibus_adr;
    LastD <= {dbus_we, dbus_sel, dbus_adr, dbus_dat};
  end
  always_comb begin
    // no request in reset, but in its first cycle a data request can still be there: it is not gated by reset, and the state is not reset yet
    if (rst) thm_rstfetch: assert (~ibus_cyc);
    if (Started & RstQ & rst) thm_rstdata: assert (~dbus_cyc);
    // that request is the one of the load, store or FENCE that reset interrupts.  Nothing is said about the data of a store
    if (Started & ~RstQ & rst & ~EndedQ & dbus_cyc) thm_rstfirst: assert (Ph == WAIT & Bus & ~Xfer & dbus_we == E.Store & dbus_adr[1:0] == 2'b00 &
      (E.Fence | (dbus_adr[31:2] == E.Adr[31:2] & dbus_sel == E.Strb)));
  end
  always_comb if (Live) begin
    // fetches: one at PC, and at a halfword address always a second one, at PC + 4.  All 32 bits, so bit 1 of both is that of the PC
    if (ibus_cyc) thm_iadr: assert (Ph == FETCH & Fetched <= {1'b0, SpecPC[1]} & ibus_adr == (Fetched[0] ? PC4 : SpecPC));
    if (Ack) thm_ack: assert (Ph == FETCH & Fetched == {1'b0, SpecPC[1]});
    // a request stays, without a change, until its answer
    if (OpenI) thm_ihold: assert (ibus_cyc & ibus_adr == LastI);
    if (OpenD) thm_dhold: assert (dbus_cyc & {dbus_we, dbus_sel, dbus_adr, dbus_dat} == LastD);
    if (Ph == RD1) begin
      thm_instr: assert ((SpecPC[31:2] != T | Raw[15:0] == (SpecPC[1] ? SpecMem[31:16] : SpecMem[15:0])) &
                         (Raw[1:0] != 2'b11 | (SpecPC[1] ? PC4[31:2] != T | Raw[31:16] == SpecMem[15:0] : SpecPC[31:2] != T | Raw[31:16] == SpecMem[31:16])));
      thm_int:   assert (dut.cpu.new_irq == TakeInt);
    end
    if (Done) thm_done: assert (Ph == PASS2 & K == 5'd31 & Xfer == Bus);
    // state between two instructions
    if (Ph == FETCH) begin
      thm_pc:  assert (dut.cpu.wb_ibus_adr == SpecPC);
      thm_mem: assert (BusMem == SpecMem);
    end
    if (Idle) begin
      thm_csrfile: assert (RF[32] == S.Scratch & RF[33] == S.Tvec & RF[34] == S.EPC & RF[35] == S.Tval);
      thm_csrs:    assert ({dut.cpu.gen_csr.csr.mstatus_mie, dut.cpu.gen_csr.csr.mstatus_mpie, dut.cpu.gen_csr.csr.mie_mtie, dut.cpu.gen_csr.csr.mcause31, dut.cpu.gen_csr.csr.mcause3_0} ==
                           {S.MIE, S.MPIE, S.MTIE, S.CauseInt, S.CauseCode});
    end
    // data transfers: those of the instruction, once
    if (dbus_cyc) begin
      thm_xfer: assert (Ph == WAIT & Bus & ~Xfer & dbus_we == E.Store);
      thm_adr:  assert (dbus_adr[1:0] == 2'b00 & (E.Fence | dbus_adr[31:2] == E.Adr[31:2]));
      if (~E.Fence) thm_sel: assert (dbus_sel == E.Strb);
      if (E.Store) thm_wdata: assert (((dbus_dat ^ E.Data) & {{8{E.Strb[3]}}, {8{E.Strb[2]}}, {8{E.Strb[1]}}, {8{E.Strb[0]}}}) == 0);
    end
    if (mdu_valid) thm_mdurule: assert (Ph == WAIT & E.MulDiv & ext_rs1 == E.A & ext_rs2 == E.B & ext_funct3 == F3);
    if (ext_ready) thm_mduready: assert (mdu_valid);
    thm_mduhold: assert (MduRule);                           // units/ assumes this
  end
  for (genvar r = 1; r < 32; r++) begin : regs
    always_comb if (Live & Idle) thm_reg: assert (RF[r] == SpecRF[r]);
  end

  // Progress: from one step to the next at most BOUND cycles pass that are not waiting for a bus
  localparam BOUND = 110;
  logic [6:0] Age;
  always_ff @(posedge clk)
    if (rst | Done) Age <= '0;
    else if (~((ibus_cyc & ~ibus_ack) | (dbus_cyc & ~dbus_ack))) Age <= Age + 7'd1;
  always_comb if (Live) thm_progress: assert (Age < BOUND);

  `ifdef GUIDE
  // Only for the searches of mutants.sh, their controls included: one reset, memories that answer soon, and given instructions
  logic [1:0] Nth;                                           // instructions since reset, up to 3
  always_ff @(posedge clk) if (rst) Nth <= '0; else if (Done & Nth != 2'd3) Nth <= Nth + 2'd1;
  always_comb begin
    if (Started) guide_once: assume (~rst);
    if (Ph == RD1 & Nth == 2'd0) guide_first:  assume ((SInstr & `MASK0) == `INSTR0 & ~Comp);
    if (Ph == RD1 & Nth == 2'd1) guide_second: assume ((SInstr & `MASK1) == `INSTR1 & ~Comp);
    if (ibus_cyc & Tail == 2'd2) guide_iack: assume (ibus_ack);
    if (dbus_cyc) guide_dack: assume (dbus_ack);
  end
  `endif
  `include "serv_inv.svh"
  `ifdef COVER
  `include "serv_cover.svh"
  `endif
endmodule
