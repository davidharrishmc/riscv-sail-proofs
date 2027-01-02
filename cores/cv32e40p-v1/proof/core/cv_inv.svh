// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
  // Helper invariants of cv_refine.sv.  They are proved with the theorem and claim nothing that the README needs.

  ///////////////////////////////////////////
  // Control state
  ///////////////////////////////////////////
  logic Flushed, Redirect, FrontOK, MemE;
  assign MemE     = E.Load | E.Store;
  // states with an empty pipeline behind ID
  assign Flushed  = Fsm inside {RESET, BOOT_SET, FIRST_FETCH, FLUSH_WB, XRET_JUMP, WAIT_SLEEP, SLEEP};
  // the front end is about to be sent elsewhere, so what it holds does not matter
  assign Redirect = Fsm inside {RESET, BOOT_SET, XRET_JUMP} | BrTaken | (Fsm inside {FLUSH_EX, FLUSH_WB} & (InstrTrap | Mret | Fence));
  assign FrontOK  = ~Redirect;
  always_comb if (Live) begin
    inv_fsm:   assert (Fsm inside {RESET, BOOT_SET, FIRST_FETCH, DECODE, FLUSH_EX, FLUSH_WB, XRET_JUMP, WAIT_SLEEP, SLEEP});
    inv_debug: assert (~dut.debug_mode & ~dut.id_stage_i.controller_i.debug_req_q & ~dut.id_stage_i.controller_i.debug_req_entry_q &
                       ~dut.id_stage_i.controller_i.debug_force_wakeup_q & ~dut.debug_single_step & ~dut.debug_ebreakm & ~dut.debug_ebreaku & ~dut.trigger_match);
    inv_trig:  assert (dut.cs_registers_i.tmatch_control_rdata == 32'h28001040 & dut.cs_registers_i.tmatch_value_rdata == 0);
    inv_first: assert (~dut.is_fetch_failed_id & ~dut.id_stage_i.controller_i.data_err_q);
    inv_even:  assert (~SpecCSR.EPC[0] & (~SpecPC[0] | Fsm inside {RESET, BOOT_SET}));
    inv_legal: assert (~dut.cs_registers_i.mepc_q[0] & (dut.cs_registers_i.mie_q & ~IRQS) == 0 & ~dut.cs_registers_i.mcountinhibit_q[1]);
    inv_lag:   assert (InhLag == dut.cs_registers_i.mcountinhibit_q[0]);
    inv_mode:  assert (~dut.cs_registers_i.mtvec_mode_q[1]);
    inv_fetchen: assert (dut.sleep_unit_i.fetch_enable_q | Fsm == RESET);
    inv_busy:  assert (dut.sleep_unit_i.core_busy_q | Fsm inside {RESET, SLEEP});
    if (Fsm != DECODE) inv_validD: assert (~ValidD);
    if (Flushed) inv_flushed: assert (~ValidE & LsuCnt == 0 & ~LoadW);
    if (Fsm == FLUSH_EX) inv_flushex: assert (~ValidE | (E.Csr & E.Status & ~Late));
    if (Fsm inside {FLUSH_EX, FLUSH_WB}) inv_class: assert (Late | (Csr & Status));
    if (Fsm inside {WAIT_SLEEP, SLEEP}) inv_sleep: assert (Wfi & ~InstrTrap);
    // the clock stops only when no bus transfer is open
    if (~dut.sleep_unit_i.core_busy_q) inv_idle: assert (IN == 0 & dut.if_stage_i.prefetch_buffer_i.instruction_obi_i.state_q == 0 & LsuCnt == 0);
    if (Fsm == FLUSH_WB & InstrTrap) inv_trapPC: assert (SpecPC == {SpecCSR.TvecBase, 8'b0});
    if (Fsm == XRET_JUMP) inv_retPC: assert (SpecPC == SpecCSR.EPC);
    if (Fsm == XRET_JUMP) inv_xret: assert (Mret & ~InstrTrap);
    if (Fsm inside {RESET, BOOT_SET}) inv_boot: assert (IN == 0 & dut.if_stage_i.prefetch_buffer_i.instruction_obi_i.state_q == 0);
    if (Fsm inside {FLUSH_EX, FLUSH_WB}) inv_illq: assert (dut.id_stage_i.controller_i.illegal_insn_q == (InstrTrap & dut.id_stage_i.illegal_insn_dec));
  end

  ///////////////////////////////////////////
  // Front end.  N is the word address of the next word that the aligner takes; all others follow from it.
  ///////////////////////////////////////////
  logic [2:0]  AState;
  logic [1:0]  FCnt, PCnt, Flush, Keep;                      // words in the FIFO, transfers open, of these to be dropped, to be kept
  logic [31:2] N, TransAdr, HoldAdr;
  logic        BranchWait, Hold;                             // Hold: a request waits for its grant in the OBI interface
  logic [15:0] HalfQ;
  logic [31:0] ExpPC;
  assign AState     = dut.if_stage_i.aligner_i.state;
  assign HalfQ      = dut.if_stage_i.aligner_i.r_instr_h;
  assign FCnt       = dut.if_stage_i.prefetch_buffer_i.fifo_i.status_cnt_q;
  assign PCnt       = dut.if_stage_i.prefetch_buffer_i.prefetch_controller_i.cnt_q;
  assign Flush      = dut.if_stage_i.prefetch_buffer_i.prefetch_controller_i.flush_cnt_q;
  assign TransAdr   = dut.if_stage_i.prefetch_buffer_i.prefetch_controller_i.trans_addr_q[31:2];
  assign BranchWait = dut.if_stage_i.prefetch_buffer_i.prefetch_controller_i.state_q;
  assign Hold       = dut.if_stage_i.prefetch_buffer_i.instruction_obi_i.state_q;
  assign HoldAdr    = dut.if_stage_i.prefetch_buffer_i.instruction_obi_i.gen_no_trans_stable.obi_addr_q[31:2];
  assign Keep       = PCnt - Flush;
  assign N          = PCF[31:2] + {29'b0, AState == 3'd1};
  // where IF must be: after the instruction in ID, or where the machine is
  assign ExpPC = LiveD ? (Jump & JumpDone ? ExecNextPC : PCD + (Comp ? 32'd2 : 32'd4)) : (HeldD & Wfi) ? PCD + 32'd4 : SpecPC;

  function automatic logic GoodWord(input logic [31:2] Adr, input logic [31:0] W);
    GoodWord = Seen | ~(Adr == T & IsV(W));
  endfunction

  always_comb if (Live) begin
    inv_astate: assert (AState < 3'd4 & PCF[0] == 1'b0 & PCF[1] == AState[0] & ~dut.if_stage_i.aligner_i.hwlp_update_pc_q);
    if (AState == 3'd2) inv_aready: assert (~dut.if_stage_i.aligner_i.aligner_ready_q);
    inv_cnt:    assert ({1'b0, PCnt} == {1'b0, IN} + {2'b0, Hold} & Flush <= PCnt & FCnt <= 2'd2 & {1'b0, FCnt} + {1'b0, PCnt} <= 3'd4 & {1'b0, FCnt} + {1'b0, Keep} <= 3'd2 & PCnt <= 2'd2);
    inv_fptr:   assert (dut.if_stage_i.prefetch_buffer_i.fifo_i.write_pointer_q == dut.if_stage_i.prefetch_buffer_i.fifo_i.read_pointer_q + FCnt[0]);
    if (~(Fsm inside {RESET, BOOT_SET})) begin
      if (BranchWait) inv_bwait: assert (TransAdr == N & FCnt == 0 & Keep == 0);
      else            inv_trans: assert (TransAdr + 30'd1 == N + {28'b0, FCnt} + {28'b0, Keep});
    end else inv_front0: assert (FCnt == 0 & PCnt == 0 & Flush == 0 & ~BranchWait);
    if (Hold & Keep != 0) inv_hold: assert (HoldAdr + 30'd1 == N + {28'b0, FCnt} + {28'b0, Keep});
    // open transfers, oldest first; the first Flush of them do not matter
    if (IN != 0 & Flush == 0) inv_i0: assert (I0Hit == (N + {28'b0, FCnt} == T));
    if (IN == 2'd2 & Flush < 2'd2) inv_i1: assert (I1Hit == (N + {28'b0, FCnt} + (Flush == 0 ? 30'd1 : 30'd0) == T));
    inv_seen: assert (~IsV(SpecMem) | Seen);
    inv_vis:  assert (~Visible | Seen);
    inv_oldv: assert (~OldV | DN != 0);
    if (FrontOK) begin
      if (IN != 0 & Flush == 0 & I0Hit)           inv_ok0: assert (~I0Ok | Seen);
      if (IN == 2'd2 & Flush < 2'd2 & I1Hit)      inv_ok1: assert (~I1Ok | Seen);
      if (FCnt != 0)    inv_fifo0: assert (GoodWord(N, dut.if_stage_i.prefetch_buffer_i.fifo_i.mem_q[dut.if_stage_i.prefetch_buffer_i.fifo_i.read_pointer_q]));
      if (FCnt == 2'd2) inv_fifo1: assert (GoodWord(N + 30'd1, dut.if_stage_i.prefetch_buffer_i.fifo_i.mem_q[~dut.if_stage_i.prefetch_buffer_i.fifo_i.read_pointer_q]));
      if (AState == 3'd1) inv_half: assert (Seen | ~(PCF[31:1] == {T, Half} & HalfQ == V));
      if (~(LiveD & Jump & ~JumpDone)) inv_pcF: assert (PCF == ExpPC);
    end
  end

  ///////////////////////////////////////////
  // ID
  ///////////////////////////////////////////
  logic RetainD;                                             // ID still decodes the last instruction
  assign RetainD = ValidD | Fsm inside {FLUSH_EX, FLUSH_WB, XRET_JUMP, WAIT_SLEEP, SLEEP};
  always_comb if (Live & RetainD) begin
    inv_compD: assert (dut.is_compressed_id == Comp & dut.illegal_c_insn_id == (Comp & spec.Bad));
    if (~dut.illegal_c_insn_id) inv_instrD: assert (InstrD == SInstr);
    if (LiveD | HeldD) inv_pcD: assert (PCD == SpecPC);
    if (LiveD) inv_rawD: assert (Fetched(PCD, RawD));
    if (LiveD & JumpDone) inv_jump: assert (Jump);
  end

  ///////////////////////////////////////////
  // EX
  ///////////////////////////////////////////
  logic [1:0] MulState3;
  logic [2:0] MulState;
  logic [1:0] DivState;
  assign MulState = dut.ex_stage_i.mult_i.State;
  assign DivState = dut.ex_stage_i.alu_i.alu_div_i.State;
  always_comb if (Live) begin
    inv_req:   assert (dut.data_req_ex == (ValidE & MemE) & dut.regfile_we_ex == (ValidE & E.Load) & dut.branch_in_ex == (ValidE & E.Branch));
    inv_mdu:   assert (dut.mult_en_ex == (ValidE & E.MulDiv & ~E.F3[2]) & (dut.alu_en_ex & dut.alu_operator_ex[6:2] == 5'b01100) == (ValidE & E.MulDiv & E.F3[2]));
    inv_apu:   assert (~dut.apu_en_ex);
    inv_vec:   assert (dut.alu_vec_mode_ex == 0 & ~dut.alu_is_clpx_ex & ~dut.alu_is_subrot_ex);
    inv_second: assert (~SecondE | (ValidE & E.Cross));
    if (~ValidE) inv_bubble: assert (~dut.regfile_alu_we_ex & dut.csr_op == CSR_OP_READ);
    if (MulState != 0) inv_mstate: assert (MulState <= 3'd4 & ValidE & E.MulDiv & ~E.F3[2] & E.F3 != 0);
    if (DivState != 0) inv_dstate: assert (DivState <= 2'd2 & ValidE & E.MulDiv & E.F3[2]);
    if (ValidE) begin
      inv_oneE: assert ($onehot0({E.Load, E.Store, E.Csr, E.Branch, E.MulDiv}) & (~E.Taken | E.Branch) & (~E.RdWrite | E.Rd != 0) & (~E.Cross | MemE) & (~E.CsrWrite | E.Csr) & E.RdWrite == (E.Rd != 0 & ~E.Store & ~E.Branch));
      if (E.RdWrite & ~E.Load) inv_weE: assert (dut.regfile_alu_waddr_ex == {1'b0, E.Rd} & (dut.regfile_alu_we_ex | (E.Csr & RF[E.Rd] == E.Val)));
      else                     inv_nweE: assert (~dut.regfile_alu_we_ex | dut.regfile_alu_waddr_ex == 0);
      if (E.RdWrite & ~E.Load & ~E.MulDiv & dut.regfile_alu_we_ex) inv_valE: assert (dut.regfile_alu_wdata_fw == E.Val);
      if (E.Branch) inv_brE: assert (dut.branch_decision == E.Taken);
      if (E.Branch & E.Taken) inv_targE: assert (dut.jump_target_ex == SpecPC);
      if (~E.Csr) inv_csrop: assert (dut.csr_op == CSR_OP_READ);
      if (E.Csr) begin
        inv_status: assert (E.Status == ~(E.CsrAdr inside {12'h301, 12'h304, 12'h340, 12'h343, 12'h344, [12'h7A0:12'h7AF], [12'hF11:12'hF14]}) &
                            (~E.Status | Fsm == FLUSH_EX) & E.CsrAdr[11:4] != 8'h7B & (E.CsrAdr[11:10] != 2'b11 | ~E.CsrWrite));
        inv_csr:  assert (dut.csr_access_ex & AdrE == E.CsrAdr & WrE == E.CsrWrite);
        if (E.CsrWrite & E.CsrAdr != 12'h344) inv_csrn: assert (NewE == E.CsrNew);
      end else inv_nocsr: assert (~dut.csr_access_ex);
      if (MemE) begin
        inv_mem:  assert (dut.data_we_ex == E.Store & dut.data_type_ex == (E.F3[1:0] == 2'b00 ? 2'b10 : E.F3[1:0] == 2'b01 ? 2'b01 : 2'b00) & dut.data_reg_offset_ex == 0);
        inv_adrE: assert (dut.load_store_unit_i.data_addr_int == E.Adr + (SecondE ? 32'd4 : 32'd0));
        inv_firstE: assert (FirstE == (E.Cross & ~SecondE));
        inv_shape: assert (E.F3[1:0] != 2'b11 & E.Strb == ({4'b0, {2{E.F3[1]}}, |E.F3[1:0], 1'b1} << E.Adr[1:0]) & E.Cross == |E.Strb[7:4]);
        if (E.Load) inv_ldE: assert (dut.regfile_waddr_ex == {1'b0, E.Rd} & E.RdWrite == (E.Rd != 0) & dut.data_sign_ext_ex == {1'b0, ~E.F3[2]});
        if (E.Load & E.Adr[31:2] == T) inv_w0E: assert (E.W0 == SpecMem);
        if (E.Load & E.Cross & E.Adr[31:2] + 30'd1 == T) inv_w1E: assert (E.W1 == SpecMem);
        if (E.Store) inv_stE: assert (dut.alu_operand_c_ex == E.Rs2 & E.Data == ({32'b0, E.Rs2} << {E.Adr[1:0], 3'b0}));
        inv_f3E:  assert (~E.Store | ~E.F3[2]);
        inv_opE:  assert (dut.useincr_addr_ex);
        if (~SecondE) inv_sumE: assert (dut.regfile_alu_wdata_fw == E.Adr);      // the second half starts from it
        if (E.Load) inv_lvalE: assert (~E.RdWrite | E.Val == LoadVal(E.F3, E.Adr[1:0], E.W0, E.W1));
      end
      if (E.MulDiv) begin
        inv_mdE: assert (dut.regfile_alu_we_ex | ~E.RdWrite);
      end
      inv_grant: assert (GrantsE == {1'b0, SecondE} + {1'b0, LsuCnt == 2'd2});
    end
  end

  function automatic logic [31:0] LoadVal(input logic [2:0] F3, input logic [1:0] Off, input logic [31:0] A, B);
    logic [31:0] S;
    S = 32'({B, A} >> {Off, 3'b0});
    case (F3)
      3'b000:  LoadVal = {{24{S[7]}}, S[7:0]};
      3'b001:  LoadVal = {{16{S[15]}}, S[15:0]};
      3'b100:  LoadVal = {24'b0, S[7:0]};
      3'b101:  LoadVal = {16'b0, S[15:0]};
      default: LoadVal = S;
    endcase
  endfunction

  ///////////////////////////////////////////
  // WB and the data bus
  ///////////////////////////////////////////
  logic [31:0] PendMem;                                      // the tracked word after the store that EX has not sent yet
  for (genvar b = 0; b < 4; b++) begin : pend
    always_comb begin
      PendMem[8*b+:8] = BusMem[8*b+:8];
      if (ValidE & E.Store & GrantsE == 0 & E.Strb[b] & E.Adr[31:2] == T)                     PendMem[8*b+:8] = E.Data[8*b+:8];
      if (ValidE & E.Store & GrantsE != 2'd2 & (GrantsE == 0 | E.Cross) & E.Strb[b+4] & E.Adr[31:2] + 30'd1 == T) PendMem[8*b+:8] = E.Data[32+8*b+:8];
    end
  end
  always_comb if (Live) begin
    inv_dn:  assert (DN == LsuCnt & LsuCnt <= 2'd2 & (LsuCnt != 2'd2 | (ValidE & MemE)));
    inv_pend: assert (PendMem == SpecMem);
    if (LoadW) inv_loadw: assert (LsuCnt != 0 & W.Load & dut.ex_stage_i.regfile_waddr_lsu == {1'b0, W.Rd} & W.RdWrite == (W.Rd != 0));
    // the core waits with a result for the register that a load in WB still writes
    if (LoadW & ValidE & E.RdWrite & ~E.Load) inv_waw: assert (E.Rd != W.Rd);
    // the load hazard check compares with the last load that entered EX
    if (LoadW & ~(ValidE & E.Load)) inv_lastld: assert (dut.regfile_waddr_ex == {1'b0, W.Rd});
    if (LsuCnt != 0) begin
      inv_wmem: assert ((W.Load | W.Store) & ~(W.Load & W.Store) & LoadW == W.Load & D0We == W.Store & dut.load_store_unit_i.data_we_q == W.Store);
      inv_w1st: assert (W1st == (ValidE & SecondE) & ~(W1st & W2nd) & (~(W1st | W2nd) | W.Cross) & (W1st | W2nd | ~W.Cross));
      if (W1st) inv_same: assert (E == W);
      if (W.Load) begin
        inv_wq:  assert (D0 == (W2nd ? W.W1 : W.W0) & D0Be == (W2nd ? W.Strb[7:4] : W.Strb[3:0]) & dut.load_store_unit_i.rdata_offset_q == W.Adr[1:0] & dut.load_store_unit_i.data_sign_ext_q == {1'b0, ~W.F3[2]} &
                         dut.load_store_unit_i.data_type_q == (W.F3[1:0] == 2'b00 ? 2'b10 : W.F3[1:0] == 2'b01 ? 2'b01 : 2'b00));
        inv_wval: assert (~W.RdWrite | W.Val == LoadVal(W.F3, W.Adr[1:0], W.W0, W.W1));
        if (W2nd) inv_rq: assert (Lanes(dut.load_store_unit_i.rdata_q, W.Strb[3:0]) == Lanes(W.W0, W.Strb[3:0]));
      end
      if (W.Load | W.Store) inv_wshape: assert (W.F3[1:0] != 2'b11 & W.Strb == ({4'b0, {2{W.F3[1]}}, |W.F3[1:0], 1'b1} << W.Adr[1:0]) & W.Cross == |W.Strb[7:4]);
    end
    if (LsuCnt == 2'd2) inv_d1: assert (D1We == E.Store & (~E.Load | (D1 == (SecondE ? E.W1 : E.W0) & D1Be == (SecondE ? E.Strb[7:4] : E.Strb[3:0]))));
    if (LsuCnt == 0 & ValidE) inv_not2nd: assert (~SecondE | Lanes(dut.load_store_unit_i.rdata_q, E.Strb[3:0]) == Lanes(E.W0, E.Strb[3:0]) | E.Store);
  end

  ///////////////////////////////////////////
  // Progress: Rank bounds the cycles to the next step that the environment does not cause.  Every bus event and every idle cycle lowers it.
  ///////////////////////////////////////////
  logic [3:0] Phase;                                         // control states to the next step; each leaves room for a new fetch
  logic [8:0] IWork, DWork, UWork, Rank;
  always_comb begin
    case (Fsm)
      RESET:      Phase = ~dut.sleep_unit_i.fetch_enable_q ? 4'd12 : ~dut.sleep_unit_i.core_busy_q ? 4'd11 : 4'd10;
      BOOT_SET:   Phase = 4'd9;
      FIRST_FETCH, XRET_JUMP: Phase = 4'd8;
      DECODE:     Phase = LiveD ? (Jump & ~JumpDone ? 4'd6 : 4'd5) : BrTaken ? 4'd8 : 4'd7;
      FLUSH_EX:   Phase = Late ? 4'd4 : 4'd9;
      FLUSH_WB:   Phase = (InstrTrap | ~Late) ? 4'd8 : 4'd3;
      WAIT_SLEEP: Phase = 4'd2;
      default:    Phase = 4'd1;
    endcase
    IWork = 9'd3 * (9'd2 - {7'b0, FCnt} - {7'b0, Keep}) + {7'b0, Keep} + {7'b0, Flush} + {8'b0, Hold};
    UWork = ~E.MulDiv ? 9'd0 : ~E.F3[2] ? (E.F3 == 0 ? 9'd0 : 9'd5 - {6'b0, MulState}) : DivState == 2'd0 ? 9'd67 : DivState == 2'd1 ? 9'd2 + {3'b0, dut.ex_stage_i.alu_i.alu_div_i.Cnt} : 9'd1;
    // a trapping instruction leaves EX disabled for a cycle
    DWork = {8'b0, Fsm == FLUSH_EX & ~ValidE & ~dut.alu_en_ex} + {7'b0, DN} + (ValidE ? 9'd2 + UWork + (MemE ? 9'd3 * (9'd1 + {8'b0, E.Cross} - {7'b0, GrantsE}) : 9'd0) : 9'd0);
    Rank  = 9'd12 * {5'b0, Phase} + (AState == 3'd3 ? 9'd4 : 9'd0) + IWork + DWork;
  end
  always_comb if (Live) inv_rank: assert (Idle + Rank < BOUND & Rank < BOUND);
