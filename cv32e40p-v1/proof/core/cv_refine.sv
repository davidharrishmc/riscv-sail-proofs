// Refinement of cv32e40p_core to cv_spec and cv_priv: environment, theorem and inductive invariant.
// Names: thm_* is what the README claims, inv_* are the helpers that make it inductive, env_* are the assumptions.
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

`ifndef LEVEL
 `define LEVEL 3
`endif
module cv_refine import cv32e40p_pkg::*; import cv32e40p_apu_core_pkg::*; import cv_priv_pkg::*; (
  input logic        clk_i, rst_ni,
  input logic        pulp_clock_en_i, scan_cg_en_i, fetch_enable_i, debug_req_i,      // free in every cycle, as all inputs
  input logic [31:0] boot_addr_i, mtvec_addr_i, dm_halt_addr_i, dm_exception_addr_i, hart_id_i, irq_i,
  input logic        instr_gnt_i, instr_rvalid_i, data_gnt_i, data_rvalid_i,
  input logic [31:0] instr_rdata_i, data_rdata_i,
  input logic        apu_master_gnt_i, apu_master_valid_i,
  input logic [31:0] apu_master_result_i,
  input logic [APU_NUSFLAGS_CPU-1:0] apu_master_flags_i,
  input logic [31:2] AnyT,                                   // picks the tracked word
  input logic        AnyHalf,                                // picks the tracked half of it
  input logic [15:0] AnyV,                                   // picks the tracked value of that half
  input logic [31:0] AnyMem, AnyHart, AnyW0, AnyW1, AnyRes
);
  localparam int LEVEL = `LEVEL;                              // 1: RV32I only, 2: + C, M, misaligned, 3: everything

  ///////////////////////////////////////////
  // Core
  ///////////////////////////////////////////
  logic        instr_req_o, data_req_o, data_we_o;
  logic [31:0] instr_addr_o, data_addr_o, data_wdata_o;
  logic [3:0]  data_be_o;
  logic        irq_ack_o, core_sleep_o, debug_havereset_o, debug_running_o, debug_halted_o;
  logic [4:0]  irq_id_o;

  cv32e40p_core #(.PULP_XPULP(0), .PULP_CLUSTER(0), .FPU(0), .PULP_ZFINX(0), .NUM_MHPMCOUNTERS(1)) dut(.*,
    .apu_req_o(), .apu_gnt_i(apu_master_gnt_i), .apu_operands_o(), .apu_op_o(), .apu_flags_o(),
    .apu_rvalid_i(apu_master_valid_i), .apu_result_i(apu_master_result_i), .apu_flags_i(apu_master_flags_i));

  // The run starts in reset.  Reset may also be asserted again at any time.
  logic        Started = 1'b0;
  logic [31:2] T;                                            // word address of the tracked word
  logic        Half;
  logic [15:0] V;
  logic [31:0] Hart;
  always_ff @(posedge clk_i) begin
    Started <= 1'b1;
    if (~Started) {T, Half, V, Hart} <= {AnyT, AnyHalf, AnyV, AnyHart};
  end
  always_comb if (~Started) env_reset: assume (~rst_ni);
  always_comb if (rst_ni) env_hart: assume (hart_id_i == Hart);

  ///////////////////////////////////////////
  // Taps
  ///////////////////////////////////////////
  logic        Tick, Issue, ValidD, BrTaken, JumpDone, ExReady, ExValid, SecondE, FirstE, IrqNow;
  ctrl_state_e Fsm, FsmN;
  logic [31:0] InstrD, PCD, PCF;
  logic [1:0]  LsuCnt;
  logic [31:0][31:0] RF;
  assign Tick     = dut.sleep_unit_i.clock_en | scan_cg_en_i;                      // the core's clock ticks
  assign Fsm      = dut.id_stage_i.controller_i.ctrl_fsm_cs;
  assign FsmN     = dut.id_stage_i.controller_i.ctrl_fsm_ns;
  assign ValidD   = dut.instr_valid_id;
  assign InstrD   = dut.instr_rdata_id;
  assign PCD      = dut.pc_id;
  assign PCF      = dut.pc_if;
  assign Issue    = dut.id_valid & dut.is_decoding;
  assign BrTaken  = dut.branch_in_ex & dut.branch_decision;
  assign JumpDone = dut.id_stage_i.controller_i.jump_done_q;
  assign ExReady  = dut.ex_ready;
  assign ExValid  = dut.ex_valid;
  assign SecondE  = dut.data_misaligned_ex;                                        // EX has the second half of a misaligned access
  assign FirstE   = dut.data_misaligned;                                           // or the first
  assign LsuCnt   = dut.load_store_unit_i.cnt_q;
  assign RF       = dut.id_stage_i.register_file_i.mem;
  assign IrqNow   = dut.csr_save_cause & dut.csr_cause[5];

  // the instruction in ID as it was fetched
  logic [31:0] RawD;
  always_ff @(posedge clk_i)
    if (Tick & dut.if_stage_i.if_valid & dut.if_stage_i.instr_valid) RawD <= dut.if_stage_i.instr_aligned;

  ///////////////////////////////////////////
  // Specification machine
  ///////////////////////////////////////////
  csrs_t             SpecCSR, NextCSR;
  logic [63:0]       SpecCycle, SpecCycleN;
  logic [31:0]       SpecPC, SpecMem, SpecMemN;
  logic [31:1][31:0] SpecRF;
  logic              Seen;                                   // the tracked half has held V since the last FENCE.I
  logic              InhLag;                                 // mcountinhibit[0] one tick ago
  logic              Undefined, UndefinedQ;                  // nothing is claimed any more

  logic [31:0] SInstr, NextPC, ExecNextPC, RdVal, ExecVal, MemAdr, CsrVal, CsrNew, Rs1V, Rs2V, W0, W1;
  logic        Comp, Illegal, Sys, Csr, Fence, FenceI, Jump, Branch, Taken, RdWrite, Load, Store, MulDiv, Cross;
  logic [4:0]  Rd, IntCode;
  logic [2:0]  MulDivOp;
  logic [7:0]  Strb;
  logic [63:0] StoreData, Count3N;
  logic        Trap, InstrTrap, Mret, Wfi, IntEnabled, Status, CsrWrite;

  assign Rs1V = SInstr[19:15] == 0 ? '0 : SpecRF[SInstr[19:15]];
  assign Rs2V = SInstr[24:20] == 0 ? '0 : SpecRF[SInstr[24:20]];
  assign W0   = MemAdr[31:2] == T ? SpecMem : AnyW0;
  assign W1   = MemAdr[31:2] + 30'd1 == T ? SpecMem : AnyW1;
  cv_spec spec(.Raw(RawD), .PC(SpecPC), .Rs1Val(Rs1V), .Rs2Val(Rs2V), .Word0(W0), .Word1(W1), .MulDivRes(AnyRes),
    .Instr(SInstr), .Compressed(Comp), .Illegal, .Sys, .Csr, .Fence, .FenceI, .NextPC(ExecNextPC), .Jump, .Branch, .Taken,
    .RdWrite, .Rd, .RdVal(ExecVal), .Load, .Store, .MulDiv, .MulDivOp, .MemAdr, .Cross, .Strb, .StoreData);
  // mhpmcounter3 is not specified: a CSR access gets the value that the core has in the next cycle
  assign Count3N = dut.cs_registers_i.mhpmcounter_write_increment[3] ? dut.cs_registers_i.mhpmcounter_increment[3] : dut.cs_registers_i.mhpmcounter_q[3];
  cv_priv priv(.S(SpecCSR), .PC(SpecPC), .Instr(SInstr), .Rs1Val(Rs1V), .Illegal, .Sys, .Csr, .ExecNextPC, .Cycle(SpecCycleN), .Count3(Count3N),
    .HartId(Hart), .IPInt(dut.mip), .IPRead(irq_i & IRQS), .TakeInt(IrqNow), .N(NextCSR), .NextPC, .Trap, .InstrTrap, .Mret, .Wfi,
    .IntEnabled, .IntCode, .Status, .CsrWrite, .CsrVal, .CsrNew);
  assign RdVal = Csr ? CsrVal : ExecVal;

  // the machine steps when an instruction leaves ID, or later for those that work on a flushed pipeline
  logic Late, StepIssue, StepTrap, StepMret, StepFence, StepWfi, Step, Boot;
  assign Late      = InstrTrap | Mret | Fence | Wfi;
  assign StepIssue = Tick & Issue & ~Late;
  assign StepTrap  = Tick & dut.csr_save_cause;
  assign StepMret  = Tick & dut.csr_restore_mret_id;
  assign StepFence = Tick & Fsm == FLUSH_WB & dut.pc_set & dut.pc_mux_id == PC_FENCEI;
  assign StepWfi   = Tick & Fsm == SLEEP & FsmN == FIRST_FETCH;
  assign Step      = StepIssue | StepTrap | StepMret | StepFence | StepWfi;
  assign Boot      = Tick & Fsm == BOOT_SET;

  for (genvar b = 0; b < 4; b++) begin : specmem
    always_comb begin
      SpecMemN[8*b+:8] = SpecMem[8*b+:8];
      if (StepIssue & Store & Strb[b]   & MemAdr[31:2] == T)         SpecMemN[8*b+:8] = StoreData[8*b+:8];
      if (StepIssue & Store & Strb[b+4] & MemAdr[31:2] + 30'd1 == T) SpecMemN[8*b+:8] = StoreData[32+8*b+:8];
    end
  end
  function automatic logic IsV(input logic [31:0] W);        // the tracked half of word W is V
    IsV = (Half ? W[31:16] : W[15:0]) == V;
  endfunction

  always_ff @(posedge clk_i)
    if (~rst_ni) begin
      SpecRF    <= '0;
      SpecCSR   <= '0;
      SpecCSR.Inhibit  <= 4'b1101;
      SpecCSR.TvecMode <= 1'b1;
      SpecMem   <= AnyMem;
      Seen      <= Started ? IsV(AnyMem) : (AnyHalf ? AnyMem[31:16] : AnyMem[15:0]) == AnyV;
      SpecCycle <= '0;
      InhLag    <= 1'b1;
      UndefinedQ <= 1'b0;
    end else begin
      UndefinedQ <= Undefined;
      if (Tick) {SpecCycle, InhLag} <= {SpecCycleN, SpecCSR.Inhibit[0]};
      if (Boot) begin
        SpecPC <= {boot_addr_i[31:2], 2'b00};
        SpecCSR.TvecBase <= mtvec_addr_i[31:8];
      end
      if (Step) begin
        SpecPC  <= NextPC;
        SpecCSR <= NextCSR;
        SpecMem <= SpecMemN;
        Seen    <= (Seen & ~(StepFence & FenceI)) | IsV(SpecMemN);
        if (StepIssue & RdWrite) SpecRF[Rd] <= RdVal;
      end
    end

  // where the claim ends: the first debug request, and in the lower levels everything that belongs to a higher one
  logic Outside;
  assign Outside   = (LEVEL < 3 & (IrqNow | (ValidD & ~BrTaken & (InstrTrap | Mret | Wfi | FenceI | Csr)))) |
                     (LEVEL < 2 & ValidD & ~BrTaken & (Comp | MulDiv | Cross));
  assign Undefined = UndefinedQ | debug_req_i | Outside;

  ///////////////////////////////////////////
  // What EX and WB must do for the steps already made
  ///////////////////////////////////////////
  typedef struct packed {
    logic        Load, Store, Csr, Branch, Taken, MulDiv, RdWrite, Cross, CsrWrite, Status;
    logic [4:0]  Rd;
    logic [2:0]  F3;
    logic [11:0] CsrAdr;
    logic [31:0] Val, Adr, W0, W1, Rs1, Rs2, CsrNew;
    logic [7:0]  Strb;
    logic [63:0] Data;
  } rec_t;
  rec_t        E, W;
  logic        ValidE, W2nd, W1st;                           // the access in WB is the second, the first half of a misaligned one
  logic [1:0]  GrantsE;                                      // bus transfers of the instruction in EX so far
  logic        GrantD, GrantI;
  assign GrantD = data_req_o & data_gnt_i;
  assign GrantI = instr_req_o & instr_gnt_i;
  always_ff @(posedge clk_i)
    if (~rst_ni) {ValidE, GrantsE} <= '0;
    else begin
      if (StepIssue) begin
        ValidE <= 1'b1;
        GrantsE <= 2'd0;
        E <= '{Load: Load, Store: Store, Csr: Csr, Branch: Branch, Taken: Taken, MulDiv: MulDiv, RdWrite: RdWrite, Cross: Cross, CsrWrite: CsrWrite,
               Status: Csr & Status, Rd: Rd, F3: SInstr[14:12], CsrAdr: SInstr[31:20], Val: RdVal, Adr: MemAdr, W0: W0, W1: W1, Rs1: Rs1V, Rs2: Rs2V,
               CsrNew: CsrNew, Strb: Strb, Data: StoreData};
      end else begin
        if (Tick & ExReady & ~FirstE) ValidE <= 1'b0;
        if (GrantD) GrantsE <= GrantsE + 2'd1;
      end
    end
  always_ff @(posedge clk_i) if (Tick & ExValid) {W, W2nd, W1st} <= {E, SecondE, FirstE};

  // mcycle counts the ticks of the core's clock; a write replaces the half it names
  always_comb begin
    SpecCycleN = SpecCycle;
    if (Tick & ~InhLag) SpecCycleN = SpecCycle + 64'd1;
    if (Tick & ValidE & E.CsrWrite & E.CsrAdr == 12'hB00) SpecCycleN = {SpecCycle[63:32], E.CsrNew};
    if (Tick & ValidE & E.CsrWrite & E.CsrAdr == 12'hB80) SpecCycleN = {E.CsrNew, SpecCycle[31:0]};
  end

  ///////////////////////////////////////////
  // Data bus: responses in order, one for each grant, at least a cycle after it
  ///////////////////////////////////////////
  logic [1:0]  DN;                                           // transfers without response
  logic        D0We, D1We, OldV;
  logic [3:0]  D0Be, D1Be;                                   // the byte lanes that the transfer asks for
  logic [31:0] D0, D1, BusMem, NewD;                         // tracked word as the granted stores left it
  assign NewD = data_addr_o[31:2] == T ? BusMem : SecondE ? E.W1 : E.W0;   // the machine took these values at its step
  function automatic logic [31:0] Lanes(input logic [31:0] D, input logic [3:0] Be);
    Lanes = D & {{8{Be[3]}}, {8{Be[2]}}, {8{Be[1]}}, {8{Be[0]}}};
  endfunction
  always_ff @(posedge clk_i)
    if (~rst_ni) begin
      DN     <= 2'd0;
      OldV   <= 1'b0;
      BusMem <= AnyMem;
    end else begin
      DN <= DN + {1'b0, GrantD} - {1'b0, data_rvalid_i};
      if (data_rvalid_i) {D0We, D0Be, D0} <= {D1We, D1Be, D1};
      if (GrantD) begin
        if (DN - {1'b0, data_rvalid_i} == 2'd0) {D0We, D0Be, D0} <= {data_we_o, data_be_o, NewD};
        else                                    {D1We, D1Be, D1} <= {data_we_o, data_be_o, NewD};
        if (data_we_o & data_addr_o[31:2] == T)
          for (int b = 0; b < 4; b++) if (data_be_o[b]) BusMem[8*b+:8] <= data_wdata_o[8*b+:8];
      end
      // V was in the tracked half when a store that may still be on its way was granted
      OldV <= (OldV | (GrantD & IsV(BusMem))) & (DN + {1'b0, GrantD} != {1'b0, data_rvalid_i});
    end
  always_comb if (rst_ni & data_rvalid_i) begin
    env_drsp:  assume (DN != 2'd0);
    env_rdata: assume (D0We | Lanes(data_rdata_i, D0Be) == Lanes(D0, D0Be));   // any value in the other lanes, and after a store
  end

  ///////////////////////////////////////////
  // Instruction bus: likewise.  A fetch of the tracked word returns a value it has held since the grant.
  ///////////////////////////////////////////
  logic [1:0] IN;
  logic       I0Hit, I1Hit, I0Ok, I1Ok, Visible;             // the transfer is for T, and T has held V since its grant
  assign Visible = IsV(BusMem) | OldV;
  always_ff @(posedge clk_i)
    if (~rst_ni) IN <= 2'd0;
    else begin
      IN <= IN + {1'b0, GrantI} - {1'b0, instr_rvalid_i};
      I0Ok <= I0Ok | Visible;
      I1Ok <= I1Ok | Visible;
      if (instr_rvalid_i) {I0Hit, I0Ok} <= {I1Hit, I1Ok | Visible};
      if (GrantI) begin
        if (IN - {1'b0, instr_rvalid_i} == 2'd0) {I0Hit, I0Ok} <= {instr_addr_o[31:2] == T, Visible};
        else                                     {I1Hit, I1Ok} <= {instr_addr_o[31:2] == T, Visible};
      end
    end
  always_comb if (rst_ni & instr_rvalid_i) begin
    env_irsp:  assume (IN != 2'd0);
    env_ifetch: assume (~(I0Hit & IsV(instr_rdata_i)) | I0Ok | Visible);
  end

  // the results of the multiplier and divider: units/ proves that their RTL gives them under the rules of mdu_rule.sv, which thm_mulrule and thm_divrule prove.
  // The rules watch the clock of the units.
  logic MulRule, DivRule, MulDone, DivDone;
  mul_rule mulrule(.clk(dut.ex_stage_i.mult_i.clk), .rst_n(rst_ni), .Valid(ValidE & E.MulDiv & ~E.F3[2]), .F3(E.F3), .State(dut.ex_stage_i.mult_i.State), .A(E.Rs1), .B(E.Rs2),
    .enable_i(dut.ex_stage_i.mult_i.enable_i), .multicycle_o(dut.ex_stage_i.mult_i.multicycle_o), .operator_i(dut.ex_stage_i.mult_i.operator_i),
    .short_signed_i(dut.ex_stage_i.mult_i.short_signed_i), .op_a_i(dut.ex_stage_i.mult_i.op_a_i), .op_b_i(dut.ex_stage_i.mult_i.op_b_i), .op_c_i(dut.ex_stage_i.mult_i.op_c_i),
    .result_o(dut.ex_stage_i.mult_i.result_o), .Rule(MulRule), .Done(MulDone));
  div_rule divrule(.clk(dut.ex_stage_i.alu_i.clk), .rst_n(rst_ni), .Valid(ValidE & E.MulDiv & E.F3[2]), .F3(E.F3), .State(dut.ex_stage_i.alu_i.alu_div_i.State), .A(E.Rs1), .B(E.Rs2),
    .enable_i(dut.ex_stage_i.alu_i.enable_i), .operator_i(dut.ex_stage_i.alu_i.operator_i), .vector_mode_i(dut.ex_stage_i.alu_i.vector_mode_i),
    .operand_a_i(dut.ex_stage_i.alu_i.operand_a_i), .operand_b_i(dut.ex_stage_i.alu_i.operand_b_i), .Rule(DivRule), .Done(DivDone));
  always_comb begin
    if (MulDone) env_mul: assume (dut.ex_stage_i.mult_i.AnyResult == E.Val);
    if (DivDone) env_div: assume (dut.ex_stage_i.alu_i.alu_div_i.AnyResult == E.Val);
  end

  ///////////////////////////////////////////
  // Theorem
  ///////////////////////////////////////////
  logic Live, LiveD, HeldD;
  assign Live  = rst_ni & ~Undefined;
  assign LiveD = ValidD & ~BrTaken;                          // the instruction in ID is on the program's path
  assign HeldD = (Fsm == FLUSH_EX & InstrTrap) | (Fsm inside {FLUSH_EX, FLUSH_WB, WAIT_SLEEP, SLEEP} & (Mret | Fence | Wfi) & ~InstrTrap);  // it is past ID and has not stepped

  // the bits of Raw are what memory holds or has held at PC, as far as the tracked half and value tell
  function automatic logic Fetched(input logic [31:0] PC, Raw);
    Fetched = Seen | (~(PC[31:1] == {T, Half} & Raw[15:0] == V) & ~(Raw[1:0] == 2'b11 & PC[31:1] + 31'd1 == {T, Half} & Raw[31:16] == V));
  endfunction

  always_comb if (Live) begin
    if (Tick & Issue | IrqNow & Fsm == DECODE) thm_pc: assert (LiveD & PCD == SpecPC);
    if (Tick & Issue) begin
      thm_instr: assert (Fetched(SpecPC, RawD));
      thm_nowint: assert (~IntEnabled);                      // no enabled interrupt is left waiting
    end
    if (StepTrap) thm_trap: assert (IrqNow ? IntEnabled & dut.csr_cause[4:0] == IntCode : HeldD & InstrTrap);
    if (StepMret) thm_mret: assert (HeldD & Mret & ~InstrTrap);
    if (StepFence) thm_fence: assert (HeldD & Fence & ~InstrTrap);
    if (StepWfi) thm_wfi: assert (HeldD & Wfi & ~InstrTrap & (irq_i & SpecCSR.IE) != 0);
    thm_one: assert ($onehot0({StepIssue, StepTrap, StepMret, StepFence, StepWfi, Boot}));
    // data transfers are those of the machine's loads and stores, in program order
    if (GrantD) begin
      thm_xfer: assert (ValidE & (E.Load | E.Store) & data_we_o == E.Store & GrantsE == {1'b0, SecondE} & (~SecondE | E.Cross));
      thm_adr:  assert (data_addr_o == (SecondE ? {E.Adr[31:2] + 30'd1, 2'b00} : E.Adr) & data_be_o == (SecondE ? E.Strb[7:4] : E.Strb[3:0]));
      if (E.Store) thm_wdata: assert (((data_wdata_o ^ (SecondE ? E.Data[63:32] : E.Data[31:0])) & {{8{data_be_o[3]}}, {8{data_be_o[2]}}, {8{data_be_o[1]}}, {8{data_be_o[0]}}}) == 0);
    end
    // when an instruction leaves EX all its transfers have been granted
    if (Tick & ValidE & ExReady & ~FirstE)
      thm_count: assert (GrantsE + {1'b0, GrantD} == ((E.Load | E.Store) ? 2'd1 + {1'b0, E.Cross} : 2'd0));
  end

  // registers: what EX and WB still have to write, on top of the register file, gives the machine's registers
  logic LoadW;                                               // WB waits for load data
  assign LoadW = dut.ex_stage_i.regfile_we_lsu;
  for (genvar r = 1; r < 32; r++) begin : regs
    always_comb if (Live) thm_reg: assert (SpecRF[r] == (ValidE & E.RdWrite & E.Rd == r ? E.Val : LoadW & W.RdWrite & W.Rd == r ? W.Val : RF[r]));
  end
  always_comb if (Live) begin
    if (Tick & ValidE & E.RdWrite & ~E.Load & ExReady)
      thm_exres: assert (dut.regfile_alu_we_fw ? dut.regfile_alu_waddr_fw == {1'b0, E.Rd} & dut.regfile_alu_wdata_fw == E.Val : E.Csr & RF[E.Rd] == E.Val);
    if (LoadW & data_rvalid_i & ~W1st) thm_wbres: assert (~W.RdWrite | (dut.regfile_we_wb & dut.regfile_waddr_fw_wb_o == {1'b0, W.Rd} & dut.regfile_wdata == W.Val));
  end

  // the multiplier and the divider are given what mdu_rule.sv says, from start to end
  always_comb if (Live) begin
    thm_mulrule: assert (MulRule);
    thm_divrule: assert (DivRule);
  end

  // CSRs, with the write that EX is still making
  csrs_t       DutCSR;
  logic        WrE;
  logic [31:0] NewE;
  logic [11:0] AdrE;
  assign WrE  = dut.cs_registers_i.csr_we_int;
  assign AdrE = dut.csr_addr;
  assign NewE = dut.cs_registers_i.csr_wdata_int;
  always_comb begin
    DutCSR.MIE       = dut.cs_registers_i.mstatus_q.mie;
    DutCSR.MPIE      = dut.cs_registers_i.mstatus_q.mpie;
    DutCSR.IE        = dut.cs_registers_i.mie_q;
    DutCSR.TvecBase  = dut.cs_registers_i.mtvec_q;
    DutCSR.TvecMode  = dut.cs_registers_i.mtvec_mode_q[0];
    DutCSR.Scratch   = dut.cs_registers_i.mscratch_q;
    DutCSR.EPC       = dut.cs_registers_i.mepc_q;
    DutCSR.CauseInt  = dut.cs_registers_i.mcause_q[5];
    DutCSR.CauseCode = dut.cs_registers_i.mcause_q[4:0];
    DutCSR.Inhibit   = dut.cs_registers_i.mcountinhibit_q[3:0];
    DutCSR.Event3    = dut.cs_registers_i.mhpmevent_q[3][15:0];
    // an instruction is counted in the cycle after it leaves ID
    DutCSR.Instret   = dut.cs_registers_i.mhpmcounter_q[2] + {63'b0, dut.mhpmevent_minstret & ~DutCSR.Inhibit[2]};
    if (WrE)
      case (AdrE)
        12'h300: {DutCSR.MPIE, DutCSR.MIE} = {NewE[7], NewE[3]};
        12'h304: DutCSR.IE = NewE & IRQS;
        12'h305: {DutCSR.TvecBase, DutCSR.TvecMode} = {NewE[31:8], NewE[0]};
        12'h320: DutCSR.Inhibit = NewE[3:0] & 4'b1101;
        12'h323: DutCSR.Event3 = NewE[15:0];
        12'h340: DutCSR.Scratch = NewE;
        12'h341: DutCSR.EPC = {NewE[31:1], 1'b0};
        12'h342: {DutCSR.CauseInt, DutCSR.CauseCode} = {NewE[31], NewE[4:0]};
        12'hB02: DutCSR.Instret = {dut.cs_registers_i.mhpmcounter_q[2][63:32], NewE};
        12'hB82: DutCSR.Instret = {NewE, dut.cs_registers_i.mhpmcounter_q[2][31:0]};
        default: ;
      endcase
  end
  logic HeldCounted;                                         // the core has counted this instruction, the machine steps later
  assign HeldCounted = HeldD & ~InstrTrap & ~SpecCSR.Inhibit[2];
  always_comb if (Live) begin
    thm_status: assert ({DutCSR.MIE, DutCSR.MPIE, DutCSR.IE} == {SpecCSR.MIE, SpecCSR.MPIE, SpecCSR.IE});
    thm_tvec:   assert ((DutCSR.TvecBase == SpecCSR.TvecBase | Fsm inside {RESET, BOOT_SET}) & DutCSR.TvecMode == SpecCSR.TvecMode);
    thm_trapcsrs: assert ({DutCSR.Scratch, DutCSR.EPC, DutCSR.CauseInt, DutCSR.CauseCode} == {SpecCSR.Scratch, SpecCSR.EPC, SpecCSR.CauseInt, SpecCSR.CauseCode});
    thm_ctrl:   assert ({DutCSR.Inhibit, DutCSR.Event3} == {SpecCSR.Inhibit, SpecCSR.Event3});
    thm_instret: assert (DutCSR.Instret == SpecCSR.Instret + {63'b0, HeldCounted});
    thm_cycle:  assert (dut.cs_registers_i.mhpmcounter_q[0] == SpecCycle);
  end

  // Only for searches from reset (mutants.sh): a narrow environment, which leaves runs out.  No proof is built with it.
  `ifdef GUIDE
  localparam int G = `GUIDE % 8;               // 1 interrupts, 2 interrupts and slow data bus, 3 slow data bus, 4 neither
  localparam bit SIMPLE = `GUIDE / 8 % 2;      // 8: only 32-bit loads, OP-IMM, jumps and branches
  localparam bit SLOW = `GUIDE / 16 % 2;       // 16: slow fetch
  localparam bit SYS = `GUIDE / 32 % 2;        // 32: only OP-IMM, SYSTEM and FENCE instructions
  localparam bit LINE = `GUIDE / 64 % 2;       // 64: only loads and OP-IMM
  localparam bit LDSYS = `GUIDE / 128 % 2;     // 128: only loads and SYSTEM
  always_comb if (Started) begin
    guide_run: assume (rst_ni & fetch_enable_i & ~scan_cg_en_i & ~debug_req_i & boot_addr_i == 32'h80);
    guide_bus: assume (instr_gnt_i & (SLOW | instr_rvalid_i == (IN != 0)) & (G == 2 | G == 3 | (data_gnt_i & data_rvalid_i == (DN != 0))));
    guide_irq: assume (G == 1 | G == 2 | irq_i == 0);
    guide_code: assume (~SIMPLE | instr_rdata_i[6:0] inside {7'b0000011, 7'b0010011, 7'b1100111, 7'b1101111, 7'b1100011});
    guide_sys:  assume (~SYS | instr_rdata_i[6:0] inside {7'b0010011, 7'b1110011, 7'b0001111});
    guide_line: assume (~LINE | instr_rdata_i[6:0] inside {7'b0000011, 7'b0010011});
    guide_ldsys: assume (~LDSYS | instr_rdata_i[6:0] inside {7'b0000011, 7'b1110011});
  end
  `endif

  // outputs of the interrupt and debug interface, and the interrupt lines as the core samples them
  logic [31:0] IrqQ;
  always_ff @(posedge clk_i) if (~rst_ni) IrqQ <= '0; else if (Tick) IrqQ <= irq_i;
  always_comb if (Live) begin
    thm_mip: assert (dut.mip == (IrqQ & IRQS));
    thm_ack: assert (irq_ack_o == (StepTrap & IrqNow) & (~irq_ack_o | irq_id_o == IntCode));
    thm_dbg: assert (~debug_halted_o);
    // with no store left in EX the bus has all that the machine stored
    if (~(ValidE & E.Store)) thm_mem: assert (BusMem == SpecMem);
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
  localparam BOUND = 220;
  logic       BusEvent, BusOpen, EnvWait;
  logic [8:0] Idle;
  assign BusEvent = GrantI | GrantD | instr_rvalid_i | data_rvalid_i;
  assign BusOpen  = instr_req_o | data_req_o | IN != 0 | DN != 0;
  assign EnvWait  = (BusOpen & ~BusEvent) | (Fsm == SLEEP & (irq_i & SpecCSR.IE) == 0) | (Fsm == RESET & ~dut.fetch_enable);
  always_ff @(posedge clk_i)
    if (~rst_ni | Step) Idle <= '0;
    else if (~EnvWait)  Idle <= Idle + 9'd1;
  always_comb if (Live) thm_progress: assert (Idle < BOUND);

  `include "cv_inv.svh"
  `ifdef COVER
  `include "cv_cover.svh"
  `endif
endmodule
