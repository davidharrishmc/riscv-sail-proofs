// Purpose: Prove that serv_priv agrees with the official Sail step function on traps, CSR access, MRET and the timer interrupt
// Adapted from cv32e40p-v1/proof/sail/step_equiv.sv
// Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

// Combinational: one call of Sail's try_step from any state that satisfies the invariant below, on any instruction that the statement covers.
// The proof also shows that the step keeps the invariant, so the result holds for any number of steps.
import serv_priv_pkg::*;

// The invariant: what serv_priv leaves out is constant, and what it holds is what Sail holds
module sail_abstract import serv_priv_pkg::*; (
  input  logic [63:0]       mstatus, medeleg, menvcfg,
  input  logic [31:0]       misa, mie, mip, mideleg, mtvec, mcause, mepc, mscratch, mtval,
  input  logic              elp, Machine,
  input  logic [1:0]        TvecLow,       // bits that SERV stores and Sail does not have: mtvec[1:0] and mepc[0]
  input  logic              EpcLow,
  output csrs_t             S,
  output logic              Ok
);
  assign S = '{MIE: mstatus[3], MPIE: mstatus[7], MTIE: mie[7], Tvec: {mtvec[31:2], TvecLow}, Scratch: mscratch, EPC: {mepc[31:1], EpcLow}, Tval: mtval,
               CauseInt: mcause[31], CauseCode: mcause[3:0]};
  assign Ok = Machine & (mstatus & ~64'h88) == 64'h1800 & misa == 32'h40001104 & (mie & ~32'h80) == 0 & (mip & ~32'h888) == 0 & medeleg == 0 &
              mideleg == 0 & menvcfg == 0 & ~elp & mtvec[1:0] == 0 & (mcause & 32'h7ffffff0) == 0 & ~mepc[0];
endmodule

module step_equiv (
  input logic        ExitWait,
  input logic [1:0]  TvecLow,
  input logic        EpcLow,
  input logic [31:0] AnyW0, AnyRes, IntTval // IntTval: what SERV leaves in mtval after an interrupt
);
  (* keep *) csrs_t  S, SOut, N, E;             // before, after in Sail, after in serv_priv, and N with Sail's choice
  (* keep *) logic [31:0] SailPC;
  logic              OkIn, OkOut, Waits;
  logic [31:0]       XIn[32], XOut[32];
  logic [31:0]       Word, Raw, PC, Rs1Val, Rs2Val, Instr, ExecNextPC, NextPC, RdVal, MemAdr, CsrVal, CsrNew, SailOld, SailNew, Operand;
  logic              Compressed, Illegal, Sys, Csr, Fence, FenceI, Jump, Branch, Taken, RdWrite, Load, Store, MulDiv, Misaligned;
  logic [4:0]        Rd;
  logic [2:0]        MulDivOp;
  logic [3:0]        Strb;
  logic [31:0]       StoreData;
  logic              Trap, Mret, Covered, Alias, TakeInt, SailWrite, CauseLegal;
  logic [11:0]       Adr;

  `include "sail_state.svh"
  sail_toplevel sail_globals(.arg0(1'b0), .arg1(ExitWait), .sail_return(Waits), .*);

  sail_abstract abstract_in(.mstatus(in_mstatus.bits), .medeleg(in_medeleg.bits), .menvcfg(in_menvcfg.bits),
    .misa(in_misa.bits), .mie(in_mie.bits), .mip(in_mip.bits), .mideleg(in_mideleg.bits), .mtvec(in_mtvec.bits),
    .mcause(in_mcause.bits), .mepc(in_mepc), .mscratch(in_mscratch), .mtval(in_mtval), .elp(in_elp), .Machine(in_cur_privilege == Machine),
    .TvecLow, .EpcLow, .S(S), .Ok(OkIn));
  sail_abstract abstract_out(.mstatus(out_mstatus.bits), .medeleg(out_medeleg.bits), .menvcfg(out_menvcfg.bits),
    .misa(out_misa.bits), .mie(out_mie.bits), .mip(out_mip.bits), .mideleg(out_mideleg.bits), .mtvec(out_mtvec.bits),
    .mcause(out_mcause.bits), .mepc(out_mepc), .mscratch(out_mscratch), .mtval(out_mtval), .elp(out_elp), .Machine(out_cur_privilege == Machine),
    .TvecLow(E.Tvec[1:0]), .EpcLow(E.EPC[0]), .S(SOut), .Ok(OkOut));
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
  serv_spec spec(.Word(AnyW0), .MulDivRes(AnyRes), .NextPC(ExecNextPC), .*);
  always_comb begin
    fetch_size:  assume (in_w_rvc == (Word[1:0] != 2'b11));
    // Other instructions only retire here, with the next PC that jump_equiv.sv, arith_equiv.sv and access_equiv.sv compare, or trap as in access_equiv.sv
    other:       assume (in_w_other == (~Illegal & ~Sys & ~Csr) & in_w_next == ExecNextPC & in_w_trap == Misaligned & in_w_store == Store & in_w_adr == MemAdr);
    covered:     assume (Covered & ~Alias);                // at a step that is not covered the claim of ../core ends, and one with Alias is not that of Sail
  end

  // The state before the step.  The assertions below show that the step keeps this, so only the first state is assumed.
  always_comb inv_in: assume (OkIn & ~PC[0] & in_written_trigger_index.tag == ZNONEZIZ8IZCETDATAZ5Z9ZK & in_minstretcfg.bits == 0);

  // The timer interrupt as Sail samples it, at the start of the step
  assign TakeInt = in_mtimecmp <= in_mtime & S.MIE & S.MTIE;
  serv_priv priv(.S, .PC, .Instr, .Rs1Val, .Illegal, .Sys, .Csr, .Store, .Misaligned, .MemAdr, .ExecNextPC, .IntTval, .TakeInt, .N, .NextPC, .Trap, .Mret, .CsrVal, .CsrNew, .Covered, .Alias);

  // The differences that README.md lists.  Sail's old and new value of the CSR:
  assign SailOld = Adr == 12'h300 ? CsrVal | {24'b0, S.MPIE, 7'b0} :      // SERV reads MPIE as 0
                   Adr == 12'h305 ? {CsrVal[31:2], 2'b0} :                // and keeps the low bits of mtvec and mepc
                   Adr == 12'h341 ? {CsrVal[31:1], 1'b0} : CsrVal;
  assign Operand   = Instr[14] ? {27'b0, Instr[19:15]} : Rs1Val;
  assign SailNew   = Instr[13:12] == 2'b01 ? Operand : Instr[13:12] == 2'b10 ? SailOld | Operand : SailOld & ~Operand;
  assign SailWrite = Csr & ~Trap & (Instr[13:12] == 2'b01 | Instr[19:15] != 5'd0);
  // The causes that Sail accepts: machine and supervisor interrupts, and the exceptions of the base privileged architecture
  assign CauseLegal = SailNew[31] ? SailNew[30:0] inside {1, 3, 5, 7, 9, 11} : SailNew[30:0] inside {[0:9], 11, 12, 13, 15};
  always_comb begin
    E = N;
    if (Mret & ~Trap) E.MPIE = 1'b1;                                                                          // SERV keeps MPIE
    if (Csr & ~Trap & Adr == 12'h300) E.MPIE = SailWrite ? SailNew[7] : S.MPIE;                               // and cannot write it
    if (Csr & ~Trap & Adr == 12'h342 & ~(SailWrite & CauseLegal)) {E.CauseInt, E.CauseCode} = {S.CauseInt, S.CauseCode};  // Sail keeps the old cause
    if (TakeInt) E.Tval = '0;                                                                                 // SERV leaves any value
  end

  always_comb begin
    no_exception: assert (~sail_have_exception);
    inv_out:      assert (OkOut & ~out_PC[0] & out_written_trigger_index.tag == ZNONEZIZ8IZCETDATAZ5Z9ZK & out_minstretcfg.bits == 0);
    step_ret:     assert (~Waits);
    step_pc:      assert (out_PC == NextPC);
    step_csrs:    assert (SOut == E);
    inv_spec:     assert (~NextPC[0]);             // the next step starts from N, which satisfies the invariant with any value of its fields
  end
  for (genvar i = 1; i < 32; i++) begin : regs
    always_comb eq_reg: assert (XOut[i] == ((Csr & ~Trap & Instr[11:7] == i) ? SailOld : XIn[i]));
  end

  always_comb begin
    eq_mtime:    assert (out_mtime == in_mtime);
    rest:        assert (sail_rest);                      // every register of Sail that is not compared here, such as those of S mode
    hart:        assert (out_hart_state.tag == ZHART_ACTIVE);
    event_index: assert (out_written_event_index.tag == ZNONEZIZ8IZCEEVENT_CSRZ5Z9ZK);
    hyp:         assert (out_mtval2 == (Trap ? '0 : in_mtval2) & out_mtinst == (Trap ? '0 : in_mtinst));       // of the hypervisor extension, which the core does not have
    eq_mip:      assert (out_mip.bits == {24'b0, in_mtimecmp <= in_mtime, 7'b0});      // stored at the start of each step.  sail.json has no other interrupt
    eq_next:     assert (out_nextPC == NextPC);
    eq_instret:  assert (out_minstret == in_minstret + {63'b0, ~Trap & ~in_mcountinhibit.bits[2]});               // no CSR of the core shows it
    fixed:       assert (sail_fixed);                     // mhartid, any value, and the registers that wrap.py takes from the configuration
    cov_other:   cover (in_w_other & ~Trap & NextPC[1:0] == 2'b10 & Raw[1:0] == 2'b01);
    cov_int:     cover (in_w_other & TakeInt & IntTval != 0);
    cov_alint:   cover (TakeInt & Csr & Adr == 12'h301);              // an interrupt on an instruction for a CSR that SERV does not have
    cov_wfi:     cover (TakeInt & Instr == 32'h10500073);
    cov_mis:     cover (in_w_other & Misaligned & ~TakeInt & Store & SOut.Tval[1:0] == 2'b11 & Raw[1:0] == 2'b11);
    cov_csr:     cover (SailWrite & Adr == 12'h300 & N.MIE != S.MIE & E.MPIE != N.MPIE);
    cov_mret:    cover (Mret & ~Trap & N.MIE & ~S.MIE);
    cov_mie:     cover (SailWrite & Adr == 12'h304 & N.MTIE & ~S.MTIE);
    cov_ebreak:  cover (Trap & N.CauseCode == 3 & ~N.CauseInt & Raw[1:0] == 2'b10 & SOut.Tval != 0);
    cov_ecall:   cover (Trap & N.CauseCode == 11 & ~N.CauseInt);
    cov_tvec:    cover (Csr & ~Trap & Adr == 12'h305 & CsrVal != SailOld & Instr[11:7] != 0);
    cov_cause:   cover (SailWrite & Adr == 12'h342 & SOut.CauseCode != N.CauseCode);
  end
endmodule
