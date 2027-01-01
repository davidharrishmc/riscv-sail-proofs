// Purpose: Prove that cv_priv agrees with the official Sail step function on traps, CSR access, MRET, WFI and interrupts
// Adapted from the rv32imc proof of CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

// Combinational: one call of Sail's try_step from any state that satisfies the invariant below, on any word.
// The proof also shows that the step keeps the invariant, so the result holds for any number of steps.
import cv_priv_pkg::*;

// The invariant: what cv_priv leaves out is constant, and what it holds is what Sail holds
module sail_abstract import cv_priv_pkg::*; (
  input  logic [63:0]       mstatus, medeleg, menvcfg, instret,
  input  logic [31:0]       misa, mie, mip, mideleg, mtvec, mcause, mepc, mscratch, inhibit,
  input  logic [63:0]       mhpmevent[32], mhpmcounter[32],
  input  logic              elp, Machine,
  input  logic [15:0]       CustomIE,      // mie[31:16], for platform use, which Sail does not have
  output csrs_t             S,
  output logic              Ok
);
  logic HpmOk;
  assign S = '{MIE: mstatus[3], MPIE: mstatus[7], IE: {CustomIE, mie[15:0]}, TvecBase: mtvec[31:8], TvecMode: mtvec[0], Scratch: mscratch, EPC: mepc,
               CauseInt: mcause[31], CauseCode: mcause[4:0], Inhibit: inhibit[3:0], Event3: mhpmevent[3][15:0], Instret: instret};
  always_comb begin
    HpmOk = mhpmevent[3][63:32] == 0;
    for (int i = 4; i < 32; i++) HpmOk &= mhpmevent[i] == 0 & mhpmcounter[i] == 0;
  end
  assign Ok = Machine & (mstatus & ~64'h88) == 64'h1800 & misa == 32'h40001104 & (mie & ~32'h888) == 0 & (mip & ~32'h888) == 0 & medeleg == 0 &
              mideleg == 0 & menvcfg == 0 & ~elp & mtvec[7:1] == 0 & (mcause & 32'h7fffffe0) == 0 & ~mepc[0] & (inhibit & ~32'hD) == 0 & HpmOk;
endmodule

module step_equiv (
  input logic Waiting, ExitWait,          // the hart waits in WFI, and the wait times out
  input logic [15:0] CustomIE, CustomIP,  // the interrupts for platform use, 31:16
  input logic [31:0] AnyW0, AnyW1, AnyRes // do not matter here
);
  (* keep *) csrs_t  S, SOut, N, E;             // before, after in Sail, after in cv_priv, and N with Sail's choice
  (* keep *) logic [31:0] SailPC;
  logic              OkIn, OkOut, Waits;
  logic [31:0]       XIn[32], XOut[32];
  logic [31:0]       Word, Raw, PC, Rs1Val, Rs2Val, Instr, ExecNextPC, NextPC, RdVal, MemAdr, CsrVal, CsrNew, SailVal, IPRead;
  logic              Compressed, Illegal, Sys, Csr, Fence, FenceI, Jump, Branch, Taken, RdWrite, Load, Store, MulDiv, Cross;
  logic [4:0]        Rd, IntCode;
  logic [2:0]        MulDivOp;
  logic [7:0]        Strb;
  logic [63:0]       StoreData, McycleNew, Hpm3New;
  logic              Trap, InstrTrap, Mret, IntEnabled, Wfi, Status, CsrWrite, TakeInt, Timeout, Wake, Enter;
  logic [2:0]        IP;
  logic [11:0]       Adr;

  `include "sail_state.svh"
  sail_toplevel sail_globals(.arg0(Waiting), .arg1(ExitWait), .sail_return(Waits), .*);

  sail_abstract abstract_in(.mstatus(in_mstatus.bits), .medeleg(in_medeleg.bits), .menvcfg(in_menvcfg.bits), .instret(in_minstret),
    .misa(in_misa.bits), .mie(in_mie.bits), .mip(in_mip.bits), .mideleg(in_mideleg.bits), .mtvec(in_mtvec.bits),
    .mcause(in_mcause.bits), .mepc(in_mepc), .mscratch(in_mscratch), .inhibit(in_mcountinhibit.bits), .mhpmevent(in_mhpmevent),
    .mhpmcounter(in_mhpmcounter), .elp(in_elp), .Machine(in_cur_privilege == Machine), .CustomIE, .S(S), .Ok(OkIn));
  sail_abstract abstract_out(.mstatus(out_mstatus.bits), .medeleg(out_medeleg.bits), .menvcfg(out_menvcfg.bits), .instret(out_minstret),
    .misa(out_misa.bits), .mie(out_mie.bits), .mip(out_mip.bits), .mideleg(out_mideleg.bits), .mtvec(out_mtvec.bits),
    .mcause(out_mcause.bits), .mepc(out_mepc), .mscratch(out_mscratch), .inhibit(out_mcountinhibit.bits), .mhpmevent(out_mhpmevent),
    .mhpmcounter(out_mhpmcounter), .elp(out_elp), .Machine(out_cur_privilege == Machine), .CustomIE(E.IE[31:16]), .S(SOut), .Ok(OkOut));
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

  // The instruction.  fetch_equiv.sv proves what the official fetch returns.
  assign Word = in_w_word;
  assign Raw  = in_w_rvc ? {16'b0, Word[15:0]} : Word;
  assign PC   = in_PC;
  assign SailPC = out_PC;
  assign Rs1Val = XIn[Instr[19:15]];
  assign Rs2Val = XIn[Instr[24:20]];
  assign Adr    = Instr[31:20];
  cv_spec spec(.Word0(AnyW0), .Word1(AnyW1), .MulDivRes(AnyRes), .NextPC(ExecNextPC), .*);
  always_comb begin
    fetch_size:  assume (in_w_rvc == (Word[1:0] != 2'b11));
    // Other instructions only retire here, with the next PC that jump_equiv.sv, arith_equiv.sv and access_equiv.sv compare
    other:       assume (in_w_other == (~Illegal & ~Sys & ~Csr) & in_w_next == ExecNextPC);
    // The CSRs that only one of the two has; chain_equiv.sv proves that there are no others
    only_one:    assume (~(Csr & Adr inside {12'hC01, 12'hC81, 12'h7A0, 12'h7A1, 12'h7A2, 12'h7A3, 12'h7A4, 12'h7A8, 12'h7AA}));
  end

  // The state before the step.  The assertions below show that the step keeps this, so only the first state is assumed.
  always_comb begin
    inv_in: assume (OkIn & in_mtval == 0 & in_mhpmevent[3][31:16] == 0 & ~PC[0] & in_written_trigger_index.tag == ZNONEZIZ8IZCETDATAZ5Z9ZK & in_minstretcfg.bits == 0);
    // A hart waits only after it has executed WFI, when nextPC is the address after it
    if (Waiting) wait_in: assume (Word == 32'h10500073 & in_nextPC == PC + 32'd4);
    // Sail has no interrupts for platform use: none is taken now, and none wakes a waiting hart.  One may be pending and enabled while MIE = 0.
    custom: assume ((CustomIE & CustomIP) == 0 | (~S.MIE & ~Waiting));
  end

  // Interrupts as Sail samples them, at the start of the step
  assign IP = {in_mip.bits[11] | in_sig_meip, in_mtimecmp <= in_mtime, in_msip[0] | in_sig_msip};
  assign IPRead  = {CustomIP, 4'b0, IP[2], 3'b0, IP[1], 3'b0, IP[0], 3'b0};
  assign Wake    = (IPRead & S.IE) != 0;
  assign TakeInt = IntEnabled & ~Waiting;      // Sail takes every enabled interrupt at once, and a waiting WFI retires first
  assign Timeout = Waiting & ExitWait & ~Wake;
  cv_priv priv(.S, .PC, .Instr, .Rs1Val, .Illegal, .Sys, .Csr, .ExecNextPC, .Cycle(in_mcycle), .Count3(in_mhpmcounter[3]), .HartId(in_mhartid),
    .IPInt(IPRead), .IPRead, .TakeInt, .N, .NextPC, .Trap, .InstrTrap, .Mret, .Wfi, .IntEnabled, .IntCode, .Status, .CsrWrite, .CsrVal, .CsrNew);
  assign Enter   = ~Waiting & Wfi & ~Trap;

  // The legal choices in README.md
  logic TvecChoice, CauseChoice, CauseLegal, EventChoice;
  assign TvecChoice  = CsrWrite & Adr == 12'h305 & CsrNew[1];
  assign CauseChoice = CsrWrite & Adr == 12'h342 & ~CauseLegal;
  assign EventChoice = CsrWrite & Adr == 12'h323 & CsrNew[31:16] != 0;
  // The causes that Sail accepts: machine and supervisor interrupts, and the exceptions of the base privileged architecture
  assign CauseLegal  = CsrNew[31] ? CsrNew[30:0] inside {1, 3, 5, 7, 9, 11} : CsrNew[30:0] inside {[0:9], 11, 12, 13, 15};
  always_comb begin
    E = N;
    if (TvecChoice)  E.TvecMode = S.TvecMode;                                    // Sail keeps the old mode
    if (CauseChoice) {E.CauseInt, E.CauseCode} = {S.CauseInt, S.CauseCode};      // Sail keeps the old value
    // Sail does not have the bits for platform use
    SailVal = (Adr == 12'h304 | Adr == 12'h344) ? CsrVal & 32'h0000FFFF : CsrVal;
  end

  always_comb begin
    no_exception: assert (~sail_have_exception);
    inv_out:      assert (OkOut & ~out_PC[0] & out_written_trigger_index.tag == ZNONEZIZ8IZCETDATAZ5Z9ZK & out_minstretcfg.bits == 0);
    inv_tval:     assert (out_mtval == 0);
    // Sail keeps what is written to the upper half of mhpmevent3; the core holds 0
    inv_event:    assert (out_mhpmevent[3][31:16] == (EventChoice ? CsrNew[31:16] : 16'b0));
    if (Enter | (Waiting & ~Wake & ~ExitWait)) begin
      // WFI starts to wait or goes on waiting: nothing changes
      wait_ret:  assert (Waits);
      wait_csrs: assert (SOut == S & out_PC == PC);
      wait_out:  assert (out_nextPC == PC + 32'd4);
    end else begin
      step_ret:  assert (~Waits);
      step_pc:   assert (out_PC == NextPC);
      step_csrs: assert (SOut == E);
    end
  end
  // The next step starts from N.  Where N is not Sail's result, for the choices, it must satisfy the invariant too.
  always_comb inv_spec: assert ((N.IE & ~IRQS) == 0 & ~N.EPC[0] & ~N.Inhibit[1] & ~NextPC[0]);
  for (genvar i = 1; i < 32; i++) begin : regs
    always_comb eq_reg: assert (XOut[i] == ((Csr & ~Trap & Instr[11:7] == i) ? SailVal : XIn[i]));
  end

  t_ztuplez3z5enumz0zzWaitReason_z5structz0zzinstr_info Waited;
  t_instr_info WaitInfo;
  assign Waited   = out_hart_state.value.HART_WAITING.HART_WAITING;
  assign WaitInfo = Waited.ztuplez3z5enumz0zzWaitReason_z5structz0zzinstr_info1;

  // Writes to the counters that cv_priv leaves to its caller
  always_comb begin
    McycleNew = in_mcycle;
    if (CsrWrite & Adr == 12'hB00) McycleNew[31:0]  = CsrNew;
    if (CsrWrite & Adr == 12'hB80) McycleNew[63:32] = CsrNew;
    Hpm3New = in_mhpmcounter[3];
    if (CsrWrite & Adr == 12'hB03) Hpm3New[31:0]  = CsrNew;
    if (CsrWrite & Adr == 12'hB83) Hpm3New[63:32] = CsrNew;
    eq_mcycle: assert (out_mcycle == McycleNew);
    eq_mtime:  assert (out_mtime == in_mtime);
    eq_hpm:    assert (out_mhpmcounter[3] == Hpm3New);
    rest:      assert (sail_rest);                           // every register of Sail that is not compared here, such as those of S mode
    // Sail's own hart_state after the step is the one that top.sail builds for the next step from its first argument
    hart:      assert (out_hart_state.tag == (Waits ? ZHART_WAITING : ZHART_ACTIVE));
    if (Waits) hart_wfi: assert (Waited.ztuplez3z5enumz0zzWaitReason_z5structz0zzinstr_info0 == WAIT_WFI & ~WaitInfo.compressed & ~WaitInfo.fetch_trigger_reentrance &
      WaitInfo.fetch_privilege == Machine & WaitInfo.instbits == 32'h10500073 & WaitInfo.fetched_instruction.tag == ZWFI &
      WaitInfo.executed_instruction.tag == ZSOMEZIUINSTRUCTIONZK & WaitInfo.executed_instruction.value.zSomezIUinstructionzK.zSomezIUinstructionzK.tag == ZWFI);
    event_index: assert (out_written_event_index.tag == (Waits ? in_written_event_index.tag : ZNONEZIZ8IZCEEVENT_CSRZ5Z9ZK));
    // On every write to misa, Sail clears MLPE, SSEED and USEED, whose extensions the core does not have
    mseccfg:   assert (out_mseccfg.bits == (CsrWrite & Adr == 12'h301 ? in_mseccfg.bits & ~64'h700 : in_mseccfg.bits));
    hyp:       assert (out_mtval2 == (Trap ? '0 : in_mtval2) & out_mtinst == (Trap ? '0 : in_mtinst));      // of the hypervisor extension, which the core does not have
    // At the start of each step Sail stores the timer and the software interrupt in mip.  IP has them too
    eq_mip:    assert (out_mip.bits == {20'b0, in_mip.bits[11], 3'b0, IP[1], 3'b0, IP[0], 3'b0});
    eq_next:   assert (out_nextPC == ((Enter | (Waiting & ~Wake & ~ExitWait)) ? PC + 32'd4 : NextPC));
    fixed:     assert (sail_fixed);                          // mhartid, any value, and the registers that wrap.py takes from the configuration
    cov_other:   cover (in_w_other & ~TakeInt & S.Instret[31:0] == '1 & SOut.Instret[31:0] == '0 & NextPC[1:0] == 2'b10 & Raw[1:0] == 2'b01);
    cov_int2:    cover (in_w_other & TakeInt);
    cov_csr:     cover (CsrWrite & Adr == 12'h300 & N.MPIE != S.MPIE);
    cov_mret:    cover (Mret & ~Trap & N.MIE & ~S.MIE);
    cov_int:     cover (TakeInt & NextPC[6:2] == 5'd11 & S.TvecMode);
    cov_illegal: cover (Trap & N.CauseCode == 2 & ~N.CauseInt & Raw[1:0] == 2'b01);
    cov_ebreak:  cover (Trap & N.CauseCode == 3 & ~N.CauseInt & Raw[1:0] == 2'b10);
    cov_ecall:   cover (Trap & N.CauseCode == 11 & ~N.CauseInt);
    cov_wake:    cover (Waiting & ~Waits & ~Trap & Wake);
    cov_timeout: cover (Waiting & ~Waits & Timeout);
    cov_enter:   cover (~Waiting & Waits);
    cov_tvec:    cover (TvecChoice & SOut.TvecMode != N.TvecMode);
    cov_cause:   cover (CauseChoice);
    cov_custom:  cover (Csr & ~Trap & Adr == 12'h304 & CustomIE != 0 & Instr[11:7] != 0);
    cov_handler: cover (Mret & ~Trap & (CustomIE & CustomIP) != 0 & N.MIE);        // a handler returns while its interrupt is still pending
  end
endmodule
