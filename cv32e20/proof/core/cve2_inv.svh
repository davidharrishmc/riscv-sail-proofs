  // Some invariants in this file are derived from dv/formal of Ibex
  // (https://github.com/lowRISC/ibex, commit 35c95d7a1324), files thm/ibex.proof and thm/mem.proof.
  // Copyright lowRISC contributors. Copyright 2024 University of Oxford.
  // Licensed under the Apache License, Version 2.0. Changed: rewritten for cve2 (no writeback stage, no PMP, bus errors added).
  // Copyright (C) 2026 David_Harris@hmc.edu
  // The rest of the file and its changes: SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
  // The comment "borrowed from Ibex" marks which ones.

  // Helper invariants of cve2_refine.sv.  They are proved with the theorem and claim nothing that the README needs.

  ///////////////////////////////////////////
  // Control state
  ///////////////////////////////////////////
  logic FlushCsr, Settled, SeenF, Going;
  assign FlushCsr = Csr & SInstr[13:12] != 2'b11 & (SInstr[31:20] inside {12'h300, 12'h304}) & (SInstr[13:12] == 2'b01 | SInstr[19:15] != 0);
  assign Settled  = ~(Fsm inside {RESET, BOOT_SET});
  assign Going    = ValidD & Fsm == DECODE & Multi;          // ID is past the first cycle
  always_comb if (Live) begin
    inv_fsm:   assert (Fsm inside {RESET, BOOT_SET, WAIT_SLEEP, SLEEP, FIRST_FETCH, DECODE, FLUSH, IRQ_TAKEN});
    inv_debug: assert (~`CTL.debug_mode_q & ~`CTL.nmi_mode_q & ~`CTL.do_single_step_q & ~`CTL.enter_debug_mode_prio_q);
    inv_dcsr:  assert (~`CSRF.dcsr_q.step & ~`CSRF.dcsr_q.ebreakm & ~`CSRF.dcsr_q.ebreaku & `CSRF.priv_lvl_q == PRIV_LVL_M);
    inv_trig:  assert (~`CSRF.gen_trigger_regs.tselect_q & ~`CSRF.gen_trigger_regs.tmatch_control_q & `CSRF.gen_trigger_regs.tmatch_value_q[0] == 0);
    inv_mstat: assert (~`CSRF.mstatus_q.mprv & ~`CSRF.mstatus_q.tw);
    inv_legal: assert (`CSRF.mtvec_q[7:0] == 8'h01 & ~`CSRF.mepc_q[0] & ~`CSRF.mcountinhibit_q[1]);
    if (Settled) inv_even: assert (~SpecPC[0]);
    inv_enable: assert (dut.fetch_enable_q | Fsm == RESET);
    inv_busy:  assert (dut.core_busy_q | Fsm inside {RESET, SLEEP});
    if (Fsm inside {RESET, BOOT_SET}) inv_boot: assert (IN == 0 & `PB.valid_req_q == 0 & `PB.fifo_i.valid_q == 0 & ~ValidD);
    // borrowed from Ibex: NoInstrInNonDecode, FirstFetchNoInstr
    if (~(Fsm inside {DECODE, FLUSH})) inv_novalid: assert (~ValidD);
    if (Fsm == FLUSH) begin
      inv_flush: assert (ValidD & (Late | Wfi | FlushCsr));
      inv_excq:  assert (`CTL.exc_req_q == EarlyTrap & (ErrD | `CTL.illegal_insn_q == priv.IllegalInstr));
      inv_errq:  assert (`CTL.load_err_q == (AccErr & Load & ~EarlyTrap) & `CTL.store_err_q == (AccErr & Store & ~EarlyTrap));
      if (HeldD) inv_heldpc: assert (PCD == SpecPC & (~AccErr | GN == 2'd1 + {1'b0, Cross}) & RN == GN);
      else       inv_nogn:   assert (GN == 0 & RN == 0);
    end else inv_errq0: assert (~`CTL.load_err_q & ~`CTL.store_err_q);
    // no fetch before the clock runs, and none open while the core sleeps with its clock stopped
    if (~dut.core_busy_q) inv_idle: assert (IN == 0 & ~`PB.valid_req_q);
  end

  ///////////////////////////////////////////
  // ID
  ///////////////////////////////////////////
  always_comb if (Live) begin
    if (ValidD) begin
      inv_compD: assert (`CORE.instr_is_compressed_id == Comp | ErrD);
      if (~ErrD) inv_cD: assert (`CORE.instr_rdata_c_id == RawD[15:0] & `CORE.illegal_c_insn_id == (Comp & spec.Bad) & `CORE.if_stage_i.instr_rdata_alu_id_o == InstrD);
      if (~ErrD & ~(Comp & spec.Bad)) inv_instrD: assert (InstrD == SInstr);
    end
    inv_multi: assert (~Multi | (ValidD & Fsm == DECODE & ~ErrD & (Mem | MulDiv | Jump | FenceI | (Branch & Taken))));
    inv_brset: assert (`IDS.branch_set_raw_q == (Going & Branch));
    inv_jset:  assert (`IDS.branch_jump_set_done_q == (Going & (Jump | FenceI)));
    if (~(Mem & (Multi | HeldD))) inv_first: assert (GN == 0 & RN == 0);
    inv_err:   assert ((RN != 0 | ~Err0) & (RN == 2'd2 | ~Err1));
    inv_mdcnt: assert (`MDU.count.Cnt <= 6'd36 & (`MDU.count.Cnt == 0 | (Going & MulDiv)) & MdBusy == (Going & MulDiv) & (~MdBusy | `MDU.count.Cnt != 0));
    if (MdBusy) inv_mdargs: assert ({md.FQ, md.AQ, md.BQ} == {MulDivOp, Rs1V, Rs2V});
  end

  ///////////////////////////////////////////
  // Load/store unit.  Borrowed from Ibex, rewritten: Memory and MisStates (the state fits the open answers), LSUHold, LSUHoldWrite and
  // LSUInstrStable (the held control bits are those of the instruction), LSUMaxTwoReqs.
  ///////////////////////////////////////////
  logic [2:0] LS;
  logic       MisQ;
  logic [31:0] AccAdrQ;                                      // AccAdr without the answer of this cycle
  assign AccAdrQ = Cross & ~Err0 ? {MemAdr[31:2] + 30'd1, 2'b00} : MemAdr;
  assign LS   = `LSU.ls_fsm_cs;                              // 0 IDLE, 1 WAIT_GNT_MIS, 2 WAIT_RVALID_MIS, 3 WAIT_GNT, 4 WAIT_RVALID_MIS_GNTS_DONE
  assign MisQ = `LSU.handle_misaligned_q;
  always_comb if (Live) begin
    inv_dn:  assert (DN == GN - RN & GN <= 2'd2 & RN <= GN);
    inv_pmp: assert (~`LSU.pmp_err_q);
    if (Going & Mem)
      case (LS)
        3'd0:    inv_ls0: assert (GN == 2'd1 + {1'b0, Cross} & RN == {1'b0, Cross} & ~MisQ);
        3'd1:    inv_ls1: assert (GN == 0 & RN == 0 & Cross & ~MisQ);
        3'd2:    inv_ls2: assert (GN == 2'd1 & RN == 0 & Cross & MisQ);
        3'd3:    inv_ls3: assert (GN == {1'b0, Cross} & RN == GN & MisQ == Cross);
        3'd4:    inv_ls4: assert (GN == 2'd2 & RN == 0 & Cross & ~MisQ);
        default: inv_ls5: assert (1'b0);
      endcase
    else inv_lsidle: assert (LS == 0 & ~MisQ & DN == 0);
    if ((Going | HeldD) & Mem) begin
      if (GN != 0) begin
        inv_lsctl: assert (`LSU.rdata_offset_q == MemAdr[1:0] & `LSU.data_we_q == Store);
        if (Load) inv_lsld: assert (`LSU.data_type_q == (SInstr[13:12] == 2'b00 ? 2'b10 : SInstr[13:12] == 2'b01 ? 2'b01 : 2'b00) & `LSU.data_sign_ext_q == ~SInstr[14]);
        inv_adlast: assert (`LSU.addr_last_q == (GN == 2'd2 & RN != 0 ? AccAdrQ : MemAdr));
      end
      if (Going) inv_lserr: assert (`LSU.lsu_err_q == (Cross & RN != 0 & Err0));
      if (Load & RN != 0) inv_rdata: assert (~Cross | `LSU.rdata_q == R0[31:8]);
    end
    if (DN != 0) inv_dhit: assert ((~D0Hit | Store) & (DN != 2'd2 | ~D1Hit | Store));
  end

  ///////////////////////////////////////////
  // Front end.  N is the word address of the oldest word in the FIFO; all others follow from it.
  ///////////////////////////////////////////
  logic [1:0]  FCnt, Out, Disc, Keep;                        // words in the FIFO, fetches open, of these to be dropped, to be kept
  logic [31:2] N;
  logic        ReqQ, DropQ, FrontOK;                         // a request waits for its grant, and is to be dropped
  logic [31:0] ExpPC;
  assign FCnt  = {1'b0, `PB.fifo_i.valid_q[0]} + {1'b0, `PB.fifo_i.valid_q[1]} + {1'b0, `PB.fifo_i.valid_q[2]};
  assign Out   = {1'b0, `PB.rdata_outstanding_q[0]} + {1'b0, `PB.rdata_outstanding_q[1]};
  assign Disc  = {1'b0, `PB.branch_discard_q[0]} + {1'b0, `PB.branch_discard_q[1]};
  assign Keep  = Out - Disc;
  assign ReqQ  = `PB.valid_req_q;
  assign DropQ = ReqQ & `PB.discard_req_q;                    // the flag stays for one cycle after the grant
  assign N     = PCF[31:2];
  // what the front end holds matters unless it is about to be sent elsewhere
  assign FrontOK = Settled & ~(ValidD & Fsm == DECODE & (Late | ((Jump | FenceI) & ~Multi) | (Branch & Taken))) & ~HeldD;
  assign ExpPC   = ValidD & Fsm == DECODE ? ExecNextPC : SpecPC;
  assign SeenF   = ValidD & Fsm == DECODE & FenceI ? Visible : Seen;                // for instructions after the one in ID

  function automatic logic GoodWord(input logic [31:2] Adr, input logic [31:0] W, input logic Err, Ok);
    GoodWord = Adr != T | (Err == TErr & (Err | Ok | ~IsV(W)));
  endfunction

  always_comb if (Live) begin
    inv_therm: assert ((`PB.fifo_i.valid_q inside {3'b000, 3'b001, 3'b011, 3'b111}) & `PB.rdata_outstanding_q != 2'b10 &
                       `PB.branch_discard_q != 2'b10 & (`PB.branch_discard_q & ~`PB.rdata_outstanding_q) == 0 & Out == IN);
    inv_req:   assert (~ReqQ | Out != 2'd2);
    inv_cap:   assert ({1'b0, FCnt} + {1'b0, Keep} + {2'b0, ReqQ & ~DropQ} <= 3'd3);
    // a request that is dropped has nothing to be kept before it
    if (ReqQ & DropQ) inv_dropkeep: assert (Keep == 0 & FCnt == 0);
    if (Settled) begin
      inv_fetchadr: assert (`PB.fetch_addr_q[31:2] == N + {28'b0, FCnt} + {28'b0, Keep} + {29'b0, ReqQ & ~DropQ});
      if (ReqQ & ~DropQ) inv_stored: assert (`PB.stored_addr_q[31:2] == N + {28'b0, FCnt} + {28'b0, Keep});
    end
    if (IN != 0 & Disc == 0)           inv_i0: assert (I0Hit == (N + {28'b0, FCnt} == T));
    if (IN == 2'd2 & Disc != 2'd2)     inv_i1: assert (I1Hit == (N + {28'b0, FCnt} + {28'b0, Keep} - 30'd1 == T));
    inv_vis:   assert (~Visible | Seen);
    inv_oldv:  assert (~OldV | DN != 0);
    if (FrontOK) begin
      inv_pcF: assert (PCF == ExpPC);
      if (IN != 0 & Disc == 0 & I0Hit)       inv_ok0: assert (~I0Ok | SeenF);
      if (IN == 2'd2 & Disc != 2'd2 & I1Hit) inv_ok1: assert (~I1Ok | SeenF);
    end
  end
  for (genvar i = 0; i < 3; i++) begin : words
    always_comb if (Live & FrontOK & `PB.fifo_i.valid_q[i]) inv_fifo: assert (GoodWord(N + 30'(i), `PB.fifo_i.rdata_q[i], `PB.fifo_i.err_q[i], SeenF));
  end

  ///////////////////////////////////////////
  // Progress: Rank is an upper bound for the cycles that thm_progress can still count before the next step.
  // IRank bounds the events that the instruction bus can have before the FIFO is full: two for each word that is not granted, one for
  // each open transfer, two for a request that is to be dropped.  Each counted cycle has an event or brings the controller forward.
  ///////////////////////////////////////////
  logic [6:0] Rank, IRank, DRank, WaitRank;
  logic       Ready;                                         // the FIFO has the next instruction
  assign Ready = `PB.fifo_i.valid_q[0] & (~PCF[1] | `PB.fifo_i.valid_q[1] | (`PB.fifo_i.rdata_q[0][17:16] != 2'b11 & ~`PB.fifo_i.err_q[0]));
  assign IRank = 7'd6 - {4'b0, FCnt, 1'b0} - {5'b0, Keep} + {5'b0, Disc} + {5'b0, DropQ, 1'b0};
  assign DRank = (Cross ? 7'd4 : 7'd2) - {5'b0, GN} - {5'b0, RN};
  assign WaitRank = IRank + 7'd38;
  always_comb
    case (Fsm)
      RESET, WAIT_SLEEP: Rank = WaitRank + 7'd2;
      BOOT_SET, SLEEP:   Rank = WaitRank + 7'd1;
      FIRST_FETCH:       Rank = WaitRank;
      IRQ_TAKEN:         Rank = WaitRank - {6'b0, Ready};
      FLUSH:             Rank = HeldD ? 7'd0 : WaitRank + (Wfi ? 7'd3 : 7'd1);
      default:           Rank = ~ValidD ? WaitRank : MulDiv & ~ErrD ? 7'd36 - {1'b0, `MDU.count.Cnt} : Mem ? DRank + IRank + 7'd1 : {6'b0, ~Multi};
    endcase
  always_comb if (Live) begin
    inv_start: assert (dut.core_busy_q | Fsm == SLEEP | ~dut.fetch_enable_q);
    inv_rank:  assert (Idle + Rank <= 7'd52);
  end
