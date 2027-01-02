// Refinement of cve2_top to cve2_spec and cve2_priv: environment, theorem and inductive invariant.
// Names: thm_* is what the README claims, inv_* are the helpers that make it inductive, env_* are the assumptions.
// Origin of the structure: cv32e40p-v1/proof/core/cv_refine.sv
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

`define CORE dut.u_cve2_core
`define IDS  dut.u_cve2_core.id_stage_i
`define CTL  dut.u_cve2_core.id_stage_i.controller_i
`define CSRF dut.u_cve2_core.cs_registers_i
`define LSU  dut.u_cve2_core.load_store_unit_i
`define PB   dut.u_cve2_core.if_stage_i.prefetch_buffer_i
`define ALU  dut.u_cve2_core.ex_block_i.alu_i
`define MDU  dut.u_cve2_core.ex_block_i.gen_multdiv_fast.multdiv_i
module cve2_refine import cve2_pkg::*; import cve2_priv_pkg::*; (
  input logic        clk_i, rst_ni,
  input logic        test_en_i, fetch_enable_i,                                       // free in every cycle, as all inputs
  input prim_ram_1p_pkg::ram_1p_cfg_t ram_cfg_i,
  input logic [31:0] hart_id_i, boot_addr_i, dm_halt_addr_i, dm_exception_addr_i,
  input logic        instr_gnt_i, instr_rvalid_i, instr_err_i, data_gnt_i, data_rvalid_i, data_err_i,
  input logic [31:0] instr_rdata_i, data_rdata_i,
  input logic        x_issue_ready_i, x_result_valid_i,
  input x_issue_resp_t x_issue_resp_i,
  input x_result_t   x_result_i,
  input logic        irq_software_i, irq_timer_i, irq_external_i, irq_nm_i, debug_req_i,
  input logic [15:0] irq_fast_i,
  input logic [31:2] AnyT,                                   // picks the tracked word
  input logic        AnyHalf, AnyErr,                        // picks the tracked half of it, and if its fetch fails
  input logic [15:0] AnyV,                                   // picks the tracked value of that half
  input logic [31:0] AnyMem, AnyHart, AnyBoot,
  input logic [3:0]  AnyKeep                                 // bytes that a failed store has not written
);
  ///////////////////////////////////////////
  // Core
  ///////////////////////////////////////////
  logic          instr_req_o, data_req_o, data_we_o;
  logic [31:0]   instr_addr_o, data_addr_o, data_wdata_o;
  logic [3:0]    data_be_o;
  logic          x_issue_valid_o, x_commit_valid_o, x_result_ready_o, debug_halted_o, core_sleep_o;
  x_issue_req_t  x_issue_req_o;
  x_register_t   x_register_o;
  x_commit_t     x_commit_o;
  crash_dump_t   crash_dump_o;

  cve2_top #(.MHPMCounterNum(10), .MHPMCounterWidth(40), .RV32E(1'b0), .RV32M(RV32MFast), .XInterface(1'b0)) dut(
    .clk_i(clk_i), .rst_ni(rst_ni), .test_en_i(test_en_i), .ram_cfg_i(ram_cfg_i), .hart_id_i(hart_id_i), .boot_addr_i(boot_addr_i),
    .instr_req_o(instr_req_o), .instr_gnt_i(instr_gnt_i), .instr_rvalid_i(instr_rvalid_i), .instr_addr_o(instr_addr_o),
    .instr_rdata_i(instr_rdata_i), .instr_err_i(instr_err_i),
    .data_req_o(data_req_o), .data_gnt_i(data_gnt_i), .data_rvalid_i(data_rvalid_i), .data_we_o(data_we_o), .data_be_o(data_be_o),
    .data_addr_o(data_addr_o), .data_wdata_o(data_wdata_o), .data_rdata_i(data_rdata_i), .data_err_i(data_err_i),
    .x_issue_valid_o(x_issue_valid_o), .x_issue_ready_i(x_issue_ready_i), .x_issue_req_o(x_issue_req_o), .x_issue_resp_i(x_issue_resp_i),
    .x_register_o(x_register_o), .x_commit_valid_o(x_commit_valid_o), .x_commit_o(x_commit_o),
    .x_result_valid_i(x_result_valid_i), .x_result_ready_o(x_result_ready_o), .x_result_i(x_result_i),
    .irq_software_i(irq_software_i), .irq_timer_i(irq_timer_i), .irq_external_i(irq_external_i), .irq_fast_i(irq_fast_i), .irq_nm_i(irq_nm_i),
    .debug_req_i(debug_req_i), .debug_halted_o(debug_halted_o), .dm_halt_addr_i(dm_halt_addr_i), .dm_exception_addr_i(dm_exception_addr_i),
    .crash_dump_o(crash_dump_o), .fetch_enable_i(fetch_enable_i), .core_sleep_o(core_sleep_o));

  // The run starts in reset.  Reset may also be asserted again at any time.
  logic        Started = 1'b0;
  logic [31:2] T;                                            // word address of the tracked word
  logic        Half, TErr;
  logic [15:0] V;
  logic [31:0] Hart, BootAdr;
  always_ff @(posedge clk_i) begin
    Started <= 1'b1;
    if (~Started) {T, Half, TErr, V, Hart, BootAdr} <= {AnyT, AnyHalf, AnyErr, AnyV, AnyHart, AnyBoot};
  end
  always_comb if (~Started) env_reset: assume (~rst_ni);
  always_comb if (rst_ni) env_const: assume (hart_id_i == Hart & boot_addr_i == BootAdr);
  always_comb if (rst_ni) env_nodebug: assume (~debug_req_i & ~irq_nm_i);

  ///////////////////////////////////////////
  // Taps
  ///////////////////////////////////////////
  // the states of cve2_controller, whose type is local to it
  localparam logic [3:0] RESET = 4'd0, BOOT_SET = 4'd1, WAIT_SLEEP = 4'd2, SLEEP = 4'd3, FIRST_FETCH = 4'd4, DECODE = 4'd5, FLUSH = 4'd6, IRQ_TAKEN = 4'd7;
  logic [3:0]  Fsm;
  logic        Tick, ValidD, Enter, Multi, ErrD, Err2D, IrqNow;
  logic [31:0] InstrD, PCD, PCF, RawD, IP;
  logic [31:0][31:0] RF;
  assign Tick   = dut.clock_en | test_en_i;                  // the core's clock ticks
  assign Fsm    = `CTL.ctrl_fsm_cs;
  assign ValidD = `CORE.instr_valid_id;
  assign InstrD = `CORE.instr_rdata_id;
  assign PCD    = `CORE.pc_id;
  assign PCF    = `CORE.pc_if;
  assign ErrD   = `CORE.instr_fetch_err;
  assign Err2D  = `CORE.instr_fetch_err_plus2;
  assign Multi  = `IDS.id_fsm_q;                             // ID is past the first cycle of its instruction
  assign Enter  = Tick & `CORE.if_stage_i.instr_new_id_d & ~`CORE.pc_set;             // an instruction goes from IF to ID
  assign RF     = {`CORE.register_file_i.rf_reg_q, 32'b0};
  assign IrqNow = `CORE.csr_save_if & `CORE.csr_save_cause;
  assign IP     = {irq_fast_i, 4'b0, irq_external_i, 3'b0, irq_timer_i, 3'b0, irq_software_i, 3'b0};

  // the instruction in ID as it was fetched
  always_ff @(posedge clk_i) if (Tick & `CORE.if_stage_i.if_id_pipe_reg_we) RawD <= `CORE.if_stage_i.fetch_rdata;

  ///////////////////////////////////////////
  // Specification machine
  ///////////////////////////////////////////
  csrs_t             SpecCSR, NextCSR;
  logic [31:0]       SpecPC, SpecPCN;
  logic [31:1][31:0] SpecRF;
  logic              Seen;                                   // the tracked half has held V since the last FENCE.I

  logic [31:0] SInstr, NextPC, ExecNextPC, RdVal, ExecVal, MemAdr, CsrVal, CsrNew, Rs1V, Rs2V, W0, W1, AccAdr;
  logic        Comp, Illegal, Sys, Csr, Fence, FenceI, Jump, Branch, Taken, RdWrite, Load, Store, MulDiv, Cross;
  logic [4:0]  Rd;
  logic [5:0]  IntCode;
  logic [2:0]  MulDivOp;
  logic [7:0]  Strb;
  logic [63:0] StoreData;
  logic        Trap, InstrTrap, EarlyTrap, Mret, Wfi, IntEnabled, CsrWrite, Mem;

  // bus transfers of the instruction in ID
  logic [1:0]  GN, RN;                                       // transfers granted, and answered
  logic [31:0] R0;                                           // answer to the first
  logic        Err0, Err1, AccErr, First0, First1, Fault;    // the first and the second failed; First0, First1: with the answer of this cycle
  assign W0     = RN == 2'd0 ? data_rdata_i : R0;            // valid in the cycle of the last answer
  assign W1     = data_rdata_i;
  assign First0 = Err0 | (data_rvalid_i & data_err_i & RN == 2'd0);
  assign First1 = Err1 | (data_rvalid_i & data_err_i & RN != 2'd0);
  assign AccErr = Mem & Fault;
  cve2_fault fault(.Err0(First0), .Err1(First1), .Cross, .MemAdr, .AccErr(Fault), .AccAdr);

  assign Mem  = (Load | Store) & ~ErrD;
  assign Rs1V = SInstr[19:15] == 0 ? '0 : SpecRF[SInstr[19:15]];
  assign Rs2V = SInstr[24:20] == 0 ? '0 : SpecRF[SInstr[24:20]];
  cve2_spec spec(.Raw(RawD), .PC(SpecPC), .Rs1Val(Rs1V), .Rs2Val(Rs2V), .Word0(W0), .Word1(W1), .MulDivRes(`MDU.multdiv_result_o),
    .Instr(SInstr), .Compressed(Comp), .Illegal, .Sys, .Csr, .Fence, .FenceI, .NextPC(ExecNextPC), .Jump, .Branch, .Taken,
    .RdWrite, .Rd, .RdVal(ExecVal), .Load, .Store, .MulDiv, .MulDivOp, .MemAdr, .Cross, .Strb, .StoreData);
  cve2_priv priv(.S(SpecCSR), .PC(SpecPC), .Raw(RawD), .Instr(SInstr), .Rs1Val(Rs1V), .Compressed(Comp), .Illegal, .Sys, .Csr, .Store,
    .FetchErr(ErrD), .FetchErr2(Err2D), .AccErr, .AccAdr, .ExecNextPC, .HpmVal(`CORE.csr_rdata), .HartId(Hart), .IP, .TakeInt(IrqNow),
    .N(NextCSR), .NextPC, .Trap, .InstrTrap, .EarlyTrap, .Mret, .Wfi, .IntEnabled, .IntCode, .CsrWrite, .CsrVal, .CsrNew);
  assign RdVal = Csr ? CsrVal : ExecVal;

  // the machine steps when an instruction is done in ID, or in the next cycle for traps and MRET, or when an interrupt is taken
  logic Late, Boot, StepDone, StepTrap, StepMret, StepInt, Step;
  assign Late     = InstrTrap | Mret;
  assign Boot     = Tick & Fsm inside {RESET, BOOT_SET};
  assign StepDone = Tick & `CORE.instr_id_done & ~Late;
  assign StepTrap = Tick & `CORE.csr_save_cause & ~IrqNow;
  assign StepInt  = Tick & IrqNow;
  assign StepMret = Tick & `CORE.csr_restore_mret_id;
  assign Step     = StepDone | StepTrap | StepInt | StepMret;
  assign SpecPCN  = Boot ? {boot_addr_i[31:2], 2'b00} : Step ? NextPC : SpecPC;

  function automatic logic IsV(input logic [31:0] W);        // the tracked half of word W is V
    IsV = (Half ? W[31:16] : W[15:0]) == V;
  endfunction

  logic Visible, VisibleN;                                   // a fetch of the tracked word may return V
  always_ff @(posedge clk_i)
    if (~rst_ni) begin
      SpecRF  <= '0;
      SpecCSR <= '0;
      SpecCSR.Inhibit <= 13'h1ffd;
      Seen    <= 1'b1;
    end else begin
      SpecPC <= SpecPCN;
      if (Step) SpecCSR <= NextCSR;
      if (Tick & ~SpecCSR.Inhibit[0] & ~(StepDone & CsrWrite & SInstr[31:20] inside {12'hB00, 12'hB80})) SpecCSR.Cycle <= SpecCSR.Cycle + 64'd1;
      if (Boot) SpecCSR.TvecBase <= boot_addr_i[31:8];
      if (StepDone & RdWrite) SpecRF[Rd] <= RdVal;
      Seen <= (Seen & ~(Boot | (StepDone & FenceI))) | VisibleN;
    end

  ///////////////////////////////////////////
  // Data bus: answers in order, one for each grant, at least a cycle after it.  Their data is arbitrary.
  // Memory is what the granted stores make of it; a store that fails may have written any of its bytes.
  ///////////////////////////////////////////
  logic        GrantD, GrantI, D0Hit, D1Hit, OldV, OldVN;    // the oldest and the second open transfer is a store to the tracked word
  logic [1:0]  DN;                                           // transfers without answer
  logic [31:0] BusMem, BusMemN, BusOld;                      // tracked word, and before the last store to it
  assign GrantD = data_req_o & data_gnt_i;
  assign GrantI = instr_req_o & instr_gnt_i;
  always_comb begin
    BusMemN = BusMem;
    if (data_rvalid_i & data_err_i & D0Hit)
      for (int b = 0; b < 4; b++) if (AnyKeep[b]) BusMemN[8*b+:8] = BusOld[8*b+:8];
    if (GrantD & data_we_o & data_addr_o[31:2] == T)
      for (int b = 0; b < 4; b++) if (data_be_o[b]) BusMemN[8*b+:8] = data_wdata_o[8*b+:8];
  end
  // V was in the tracked half when a store that may still be on its way was granted
  assign OldVN    = (OldV | (GrantD & IsV(BusMem))) & (DN + {1'b0, GrantD} != {1'b0, data_rvalid_i});
  assign Visible  = IsV(BusMem) | OldV;
  assign VisibleN = IsV(BusMemN) | OldVN;
  always_ff @(posedge clk_i)
    if (~rst_ni) begin
      {DN, OldV, D0Hit, D1Hit, GN, RN, Err0, Err1} <= '0;
      BusMem <= AnyMem;
    end else begin
      DN     <= DN + {1'b0, GrantD} - {1'b0, data_rvalid_i};
      BusMem <= BusMemN;
      OldV   <= OldVN;
      if (GrantD & data_we_o & data_addr_o[31:2] == T) BusOld <= BusMem;
      if (data_rvalid_i) D0Hit <= D1Hit;
      if (GrantD) begin
        if (DN == {1'b0, data_rvalid_i}) D0Hit <= data_we_o & data_addr_o[31:2] == T;
        else                             D1Hit <= data_we_o & data_addr_o[31:2] == T;
      end
      if (Step) {GN, RN, Err0, Err1} <= '0;
      else begin
        GN <= GN + {1'b0, GrantD};
        RN <= RN + {1'b0, data_rvalid_i};
        if (data_rvalid_i & RN == 2'd0) {Err0, R0} <= {data_err_i, data_rdata_i};
        if (data_rvalid_i & RN != 2'd0) Err1 <= data_err_i;
      end
    end
  always_comb if (rst_ni & data_rvalid_i) env_drsp: assume (DN != 2'd0);

  ///////////////////////////////////////////
  // Instruction bus: likewise.  A fetch of the tracked word returns a value it has held since the grant, and always or never fails.
  ///////////////////////////////////////////
  logic [1:0] IN;
  logic       I0Hit, I1Hit, I0Ok, I1Ok;                      // the transfer is for T, and T has held V since its grant
  always_ff @(posedge clk_i)
    if (~rst_ni) IN <= 2'd0;
    else begin
      IN   <= IN + {1'b0, GrantI} - {1'b0, instr_rvalid_i};
      I0Ok <= I0Ok | Visible;
      I1Ok <= I1Ok | Visible;
      if (instr_rvalid_i) {I0Hit, I0Ok} <= {I1Hit, I1Ok | Visible};
      if (GrantI) begin
        if (IN == {1'b0, instr_rvalid_i}) {I0Hit, I0Ok} <= {instr_addr_o[31:2] == T, Visible};
        else                              {I1Hit, I1Ok} <= {instr_addr_o[31:2] == T, Visible};
      end
    end
  always_comb if (rst_ni & instr_rvalid_i) begin
    env_irsp:   assume (IN != 2'd0);
    env_ierr:   assume (~I0Hit | instr_err_i == TErr);
    env_ifetch: assume (~(I0Hit & IsV(instr_rdata_i)) | instr_err_i | I0Ok | Visible);
  end

  ///////////////////////////////////////////
  // Theorem
  ///////////////////////////////////////////
  logic Live, HeldD;
  assign Live  = rst_ni & Started;
  assign HeldD = Fsm == FLUSH & Late;                        // the instruction is past DECODE and has not stepped

  // the bits of Raw are what memory holds or has held at PC, as far as the tracked half and value tell
  function automatic logic Fetched(input logic [31:0] PC, Raw);
    Fetched = Seen | (~(PC[31:1] == {T, Half} & Raw[15:0] == V) & ~(Raw[1:0] == 2'b11 & PC[31:1] + 31'd1 == {T, Half} & Raw[31:16] == V));
  endfunction
  // the fetch at PC has failed as the tracked word tells: in the first half, in the second alone, or not at all
  logic Hit0, Hit1, FetchOk;
  assign Hit0 = SpecPC[31:2] == T;
  assign Hit1 = SpecPC[1] & SpecPC[31:2] + 30'd1 == T;
  always_comb
    if (ErrD & ~Err2D) FetchOk = ~Hit0 | TErr;
    else if (ErrD)     FetchOk = SpecPC[1] & ~Comp & (~Hit0 | ~TErr) & (~Hit1 | TErr) & (Seen | ~(SpecPC[31:1] == {T, Half} & RawD[15:0] == V));
    else               FetchOk = Fetched(SpecPC, RawD) & (~Hit0 | ~TErr) & (~Hit1 | Comp | ~TErr);

  always_comb if (Live) begin
    // the instruction in ID is the one that the machine has next, from its first cycle on
    if (ValidD & Fsm == DECODE) begin
      thm_pc:    assert (PCD == SpecPC);
      thm_fetch: assert (FetchOk);
    end
    if (StepDone | StepTrap | StepMret) thm_valid: assert (ValidD & PCD == SpecPC & (Fsm == DECODE | HeldD));
    // no instruction starts while an enabled interrupt waits, also if the instruction that completes in this cycle has enabled it
    if (Enter)    thm_nowint: assert (~IntEnabled & ~(Step & NextCSR.MIE & (IP & NextCSR.IE) != 0));
    if (StepInt)  thm_int:  assert (IntEnabled & ~ValidD);
    if (StepTrap) thm_trap: assert (HeldD & InstrTrap);
    if (StepMret) thm_mret: assert (HeldD & Mret & ~InstrTrap);
    thm_one: assert ($onehot0({StepDone, StepTrap, StepMret, StepInt, Boot}));
    if (Fsm == SLEEP & Tick & `CTL.ctrl_fsm_ns != SLEEP) thm_wake: assert ((IP & SpecCSR.IE) != 0);
    // data transfers are those of the machine's load or store, in order
    if (data_req_o) begin
      thm_xfer: assert (Fsm == DECODE & ValidD & Mem & data_we_o == Store & GN <= {1'b0, Cross});
      thm_adr:  assert (data_addr_o == {MemAdr[31:2] + {28'b0, GN}, 2'b00} & data_be_o == (GN[0] ? Strb[7:4] : Strb[3:0]));
      if (Store) thm_wdata: assert (((data_wdata_o ^ (GN[0] ? StoreData[63:32] : StoreData[31:0])) & {{8{data_be_o[3]}}, {8{data_be_o[2]}}, {8{data_be_o[1]}}, {8{data_be_o[0]}}}) == 0);
    end
    // when the machine steps, all its transfers have been made and answered, also after an error
    if (Step) thm_count: assert (~GrantD & GN == (Mem & ~IrqNow ? 2'd1 + {1'b0, Cross} : 2'd0) & GN == RN + {1'b0, data_rvalid_i});
    thm_nospare: assert (~data_rvalid_i | (ValidD & Mem));
  end

  // registers and CSRs are equal in every cycle
  for (genvar r = 1; r < 32; r++) begin : regs
    always_comb if (Live) thm_reg: assert (SpecRF[r] == RF[r]);
  end
  csrs_t DutCSR;
  logic  HeldCounted;                                        // the core has counted this MRET, the machine steps later
  assign HeldCounted = HeldD & Mret & ~InstrTrap & ~SpecCSR.Inhibit[2];
  always_comb begin
    DutCSR.MIE       = `CSRF.mstatus_q.mie;
    DutCSR.MPIE      = `CSRF.mstatus_q.mpie;
    DutCSR.IE        = {`CSRF.mie_q.irq_fast, 4'b0, `CSRF.mie_q.irq_external, 3'b0, `CSRF.mie_q.irq_timer, 3'b0, `CSRF.mie_q.irq_software, 3'b0};
    DutCSR.TvecBase  = `CSRF.mtvec_q[31:8];
    DutCSR.Scratch   = `CSRF.mscratch_q;
    DutCSR.EPC       = `CSRF.mepc_q;
    DutCSR.Tval      = `CSRF.mtval_q;
    DutCSR.CauseInt  = `CSRF.mcause_q[6];
    DutCSR.CauseCode = `CSRF.mcause_q[5:0];
    DutCSR.Inhibit   = `CSRF.mcountinhibit_q;
    DutCSR.Cycle     = `CSRF.mcycle_counter_i.counter_q;
    DutCSR.Instret   = `CSRF.minstret_counter_i.counter_q;
  end
  always_comb if (Live) begin
    thm_status:  assert ({DutCSR.MIE, DutCSR.MPIE, DutCSR.IE} == {SpecCSR.MIE, SpecCSR.MPIE, SpecCSR.IE} & `CSRF.mstatus_q.mpp == PRIV_LVL_M);
    thm_tvec:    assert (DutCSR.TvecBase == SpecCSR.TvecBase);
    thm_trapcsrs: assert ({DutCSR.Scratch, DutCSR.EPC, DutCSR.Tval, DutCSR.CauseInt, DutCSR.CauseCode} ==
                          {SpecCSR.Scratch, SpecCSR.EPC, SpecCSR.Tval, SpecCSR.CauseInt, SpecCSR.CauseCode});
    thm_inhibit: assert (DutCSR.Inhibit == SpecCSR.Inhibit);
    thm_cycle:   assert (DutCSR.Cycle == SpecCSR.Cycle);
    thm_instret: assert (DutCSR.Instret == SpecCSR.Instret + {63'b0, HeldCounted});
  end

  // what the multiplier and divider are given; md_protocol.sv has the rest of the promises, and multdiv_model.sv the contract
  logic        MdBusy, MdEn;                                 // an operation has started and is not finished
  logic [33:0] ImdQ[2];
  assign MdEn = `MDU.mult_en_i | `MDU.div_en_i;
  md_protocol md(.clk_i, .rst_ni, .Live, .Tick, .mult_en(`MDU.mult_en_i), .div_en(`MDU.div_en_i), .mult_sel(`MDU.mult_sel_i), .div_sel(`MDU.div_sel_i),
    .valid(`MDU.valid_o), .operator(`MDU.operator_i), .signed_mode(`MDU.signed_mode_i), .alu_operator(`ALU.operator_i), .F(MulDivOp), .A(`MDU.op_a_i), .B(`MDU.op_b_i), .Busy(MdBusy));
  imd_regs imd(.clk_i, .rst_ni, .Tick, .we(`CORE.ex_block_i.imd_val_we_o), .d(`CORE.ex_block_i.imd_val_d_o), .q(ImdQ));
  always_comb if (Live) begin
    if (MdEn) thm_md: assert (Fsm == DECODE & ValidD & MulDiv & ~ErrD & MdBusy == Multi & `MDU.op_a_i == Rs1V & `MDU.op_b_i == Rs2V);
    if (Step & MulDiv & StepDone) thm_mddone: assert (MdEn & `MDU.valid_o);
    thm_imd: assert ({ImdQ[1], ImdQ[0]} == {`CORE.ex_block_i.imd_val_q_i[1], `CORE.ex_block_i.imd_val_q_i[0]});
  end

  // at most one branch of each "unique case (1'b1)" matches, as synthesis may assume.  assertpmux in core.sby does the same for every parallel
  // mux.  The items of all other unique cases are constants, and check.sh runs slang to show that none occurs twice in a case.
  always_comb if (Live) begin
    if (ValidD & ~ErrD) thm_unique_id: assert ($onehot0({`IDS.lsu_req_dec, `IDS.multdiv_en_dec, `IDS.branch_in_dec, `IDS.jump_in_dec, `IDS.alu_multicycle_dec, `IDS.illegal_insn_dec}));
    thm_unique_ctl: assert ($onehot0({`CTL.instr_fetch_err_prio, `CTL.illegal_insn_prio, `CTL.ecall_insn_prio, `CTL.ebrk_insn_prio, `CTL.store_err_prio, `CTL.load_err_prio}));
    thm_unique_csr: assert ($onehot0({`CSRF.csr_save_cause_i, `CSRF.csr_restore_dret_i, `CSRF.csr_restore_mret_i}) & $onehot0({`CSRF.csr_save_if_i, `CSRF.csr_save_id_i}));
    thm_unique_alu: assert ($onehot0({`ALU.multdiv_sel_i, `ALU.adder_op_a_shift1, `ALU.adder_op_a_shift2, `ALU.adder_op_a_shift3}) &
                            $onehot0({`ALU.multdiv_sel_i, `ALU.adder_op_b_negate}) & $onehot0({`ALU.bwlogic_or, `ALU.bwlogic_and}));
  end

  // the other outputs
  always_comb if (Live) begin
    thm_xif:   assert (~x_issue_valid_o & ~x_commit_valid_o & ~x_result_ready_o & x_issue_req_o == '0 & x_register_o == '0 & x_commit_o == '0);
    thm_dbg:   assert (~debug_halted_o);
    thm_sleep: assert (~core_sleep_o | (Fsm inside {RESET, SLEEP} & IN == 0 & DN == 0 & ~instr_req_o & ~data_req_o));
  end

  // crash_dump_o: outputs.txt says in which cycles nothing is claimed about a part of it
  logic [31:0] LastAdr;                                      // of the last load or store that is done; after an error, the address in mtval
  always_ff @(posedge clk_i)
    if (~rst_ni)                   LastAdr <= '0;
    else if (Step & Mem & ~IrqNow) LastAdr <= AccAdr;
  always_comb if (Live) begin
    thm_crash_epc: assert (crash_dump_o.exception_addr == SpecCSR.EPC);
    if (ValidD & Fsm == DECODE) thm_crash_pc: assert (crash_dump_o.current_pc == SpecPC);
    if (~ValidD & ~(Fsm inside {RESET, BOOT_SET})) thm_crash_next: assert (crash_dump_o.next_pc == SpecPC);
    if (GN == 0) thm_crash_adr: assert (crash_dump_o.last_data_addr == LastAdr);
  end

  // OBI: a request stays as it is until it is granted
  logic        IWait, DWait, DWeQ;
  logic [31:0] IAdrQ, DAdrQ, DWdataQ;
  logic [3:0]  DBeQ;
  always_ff @(posedge clk_i) begin
    IWait <= rst_ni & instr_req_o & ~instr_gnt_i;
    DWait <= rst_ni & data_req_o & ~data_gnt_i;
    {IAdrQ, DAdrQ, DWdataQ, DBeQ, DWeQ} <= {instr_addr_o, data_addr_o, data_wdata_o, data_be_o, data_we_o};
  end
  always_comb if (Live) begin
    if (IWait) thm_obi_i: assert (instr_req_o & instr_addr_o == IAdrQ);
    if (DWait) thm_obi_d: assert (data_req_o & {data_addr_o, data_be_o, data_we_o} == {DAdrQ, DBeQ, DWeQ} & (~data_we_o | data_wdata_o == DWdataQ));
    if (instr_req_o) thm_ialign: assert (instr_addr_o[1:0] == 2'b00);
    thm_open: assert (IN <= 2'd2 & DN <= 2'd2);
  end

  ///////////////////////////////////////////
  // Progress: from one step to the next at most BOUND cycles pass that are not the environment's fault
  ///////////////////////////////////////////
  localparam BOUND = 53;
  logic       BusEvent, BusOpen, EnvWait;
  logic [6:0] Idle;
  assign BusEvent = GrantI | GrantD | instr_rvalid_i | data_rvalid_i;
  assign BusOpen  = instr_req_o | data_req_o | IN != 0 | DN != 0;
  assign EnvWait  = (BusOpen & ~BusEvent) | (Fsm == SLEEP & (IP & SpecCSR.IE) == 0) | (Fsm == RESET & ~dut.fetch_enable_q);
  always_ff @(posedge clk_i)
    if (~rst_ni | Step) Idle <= '0;
    else if (~EnvWait)  Idle <= Idle + 7'd1;
  always_comb if (Live) thm_progress: assert (Idle < BOUND);

  // Only for searches from reset (mutants.sh): a narrow environment, which leaves runs out.  No proof is built with it.
  `ifdef GUIDE
  localparam int G = `GUIDE;                  // 1 interrupts, 2 slow data bus, 4 bus errors, 8 slow fetch, 16 only OP-IMM, SYSTEM and FENCE, 32 no memory access,
                                              // 64 small programs: ADDI, SLLI, WFI, MRET and the CSRs of traps, with x0 and x1; 128 test_en_i free,
                                              // 256 one program: enable an interrupt in mie, WFI, then a loop, with the interrupt from the time the clock has stopped
                                              // 512 one program: enable interrupts, a jump to the upper half of a word, then NOPs; 1024 without thm_wakes; 2048 only OP-IMM, stores and FENCE
  logic        GSlept;
  logic [31:0] GAdr;                          // address of the fetch that waits for its answer
  always_ff @(posedge clk_i)
    if (~rst_ni) GSlept <= 1'b0;
    else begin
      GSlept <= GSlept | (Fsm == SLEEP & ~Tick);
      if (GrantI) GAdr <= instr_addr_o;
    end
  // with that program the core is never idle for long; a tighter form of thm_progress, for a search in fewer steps
  always_comb if (Live & G[8] & ~G[10]) thm_wakes: assert (Idle < 20);
  always_comb if (Started) begin
    guide_run:  assume (rst_ni & fetch_enable_i & (~test_en_i | G[7]) & boot_addr_i == 32'h80);
    guide_irq:  assume (G[0] | IP == 0);
    guide_dbus: assume (G[1] | (data_gnt_i & data_rvalid_i == (DN != 0)));
    guide_err:  assume (G[2] | (~instr_err_i & ~data_err_i));
    guide_ibus: assume (instr_gnt_i | G[3]);
    guide_irsp: assume (G[3] | instr_rvalid_i == (IN != 0));
    guide_sys:  assume (~G[4] | instr_rdata_i[6:0] inside {7'b0010011, 7'b1110011, 7'b0001111});
    guide_small: assume (~G[6] | instr_rdata_i inside {32'h10500073, 32'h30200073} |
                         instr_rdata_i[11:8] == 0 & instr_rdata_i[1:0] == 2'b11 &
                         (instr_rdata_i[6:2] == 5'b00100 & instr_rdata_i[19:16] == 0 & instr_rdata_i[13:12] inside {2'b00, 2'b01} & ~instr_rdata_i[14] |
                          instr_rdata_i[6:2] == 5'b11100 & instr_rdata_i[13:12] != 0 & instr_rdata_i[31:20] inside {12'h300, 12'h304, 12'h305, 12'h341, 12'h342, 12'h344}));
    guide_prog: assume (~G[8] | instr_rdata_i == (GAdr == 32'h80 ? 32'hfff00093 : GAdr == 32'h84 ? 32'h30409073 : GAdr == 32'h88 ? 32'h10500073 : 32'h0000006f));
    guide_half: assume (~G[9] | instr_rdata_i == (GAdr == 32'h80 ? 32'hfff00093 : GAdr == 32'h84 ? 32'h30409073 : GAdr == 32'h88 ? 32'h30046073 : GAdr == 32'h8c ? 32'h0060006f : 32'h00000013));
    guide_wake: assume (~G[8] | IP == {20'b0, GSlept, 11'b0});
    guide_store: assume (~G[11] | instr_rdata_i[6:0] inside {7'b0010011, 7'b0100011, 7'b0001111});
    guide_nomem: assume (~G[5] | !(instr_rdata_i[6:0] inside {7'b0000011, 7'b0100011}));
  end
  `endif

  `include "cve2_inv.svh"
  `ifdef COVER
  `include "cve2_cover.svh"
  `endif
endmodule
