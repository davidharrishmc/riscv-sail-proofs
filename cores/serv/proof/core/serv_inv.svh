// Helper invariants of serv_refine: what every register of the core holds in each phase, as a function of the instruction and the bit number K.
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

  logic [5:0] K1;
  logic       InPass, First, ReadPass;
  assign K1       = {1'b0, K};
  assign InPass   = Ph inside {PASS1, PASS2};
  assign First    = Ph == PASS1 | (Ph == PASS2 & ~Two);      // the pass that uses the operands and the immediate
  assign ReadPass = First | (Ph == PASS2 & E.Mis);           // the register file is read

  ///////////////////////////////////////////
  // Control
  ///////////////////////////////////////////
  logic [3:0] CntLsb;
  logic [2:0] CntMsb;
  assign CntLsb = dut.cpu.state.gen_cnt_w_eq_1.cnt_lsb;
  assign CntMsb = dut.cpu.state.o_cnt;
  always_comb if (Live) begin
    inv_cnt:   assert (InPass ? CntLsb == 4'b0001 << K[1:0] & CntMsb == K[4:2] : CntLsb == 0 & CntMsb == 0 & K == 0);
    inv_phase: assert ((~Boot | Ph == FETCH) & Tail != 2'd3 & (Ph != PASS1 | Two) & (~(Ph inside {TR1, TR2}) | (E.Mis & Two)) &
                       (Ph != WAIT | (Two & ~E.Mis & (Bus | E.MulDiv | (IsRight & Sh != 0)))));
    inv_idone: assert (dut.cpu.state.init_done == (Ph inside {WAIT, TR1, TR2} | (Ph == PASS2 & Two)));
    inv_icyc:  assert (dut.cpu.state.ibus_cyc == (Ph == FETCH));
    inv_jump:  assert (dut.cpu.state.o_ctrl_jump == (Ph inside {WAIT, TR1, TR2, PASS2} & Two & (E.Jump | (E.Branch & E.Taken))));
    inv_msync: assert (dut.cpu.state.gen_csr.misalign_trap_sync_r == (E.Mis & (Ph inside {TR1, TR2, PASS2} | (Ph == FETCH & ~Boot))));
    inv_misal: assert (~dut.cpu.gen_align.align.ctrl_misal | (Ph == FETCH & SpecPC[1] & Tail != 2'd0 & (SpecPC[31:2] != T | dut.cpu.gen_align.align.lower_hw == SpecMem[31:16])));
    inv_fetched: assert (Fetched == {1'b0, dut.cpu.gen_align.align.ctrl_misal});
    inv_xfer:  assert (Ph == FETCH | Ph == RD1 | (Xfer == (Ph == PASS2 & Bus)));
    inv_pc0:   assert (~SpecPC[0]);
    inv_mem:   assert (BusMem == SpecMem | (Ph == PASS2 & Bus & E.Store));
    if (Ph == PASS2) inv_mem2: assert (Bus & E.Store & E.Adr[31:2] == T ?
      BusMem == {E.Strb[3] ? E.Data[31:24] : SpecMem[31:24], E.Strb[2] ? E.Data[23:16] : SpecMem[23:16], E.Strb[1] ? E.Data[15:8] : SpecMem[15:8], E.Strb[0] ? E.Data[7:0] : SpecMem[7:0]} :
      BusMem == SpecMem);
  end

  // decoded instruction
  logic [31:0] ID;                                           // the instruction whose bits the decoder holds
  logic        HaveD;
  assign ID    = Ph == RD1 ? SInstr : E.I;
  assign HaveD = ~Boot;
  always_comb if (Live & HaveD) begin
    inv_dec: assert ({dut.cpu.decode.opcode, dut.cpu.decode.funct3, dut.cpu.decode.imm30, dut.cpu.decode.imm25, dut.cpu.decode.op20, dut.cpu.decode.op21, dut.cpu.decode.op22, dut.cpu.decode.op26} ==
                     {ID[6:2], ID[14:12], ID[30], ID[25], ID[20], ID[21], ID[22], ID[26]});
    inv_comp: assert (dut.cpu.iscomp == (Ph == RD1 ? Comp : E.Comp));
    inv_irq:  assert (dut.cpu.new_irq == (Ph == RD1 ? TakeInt : E.Int));
  end
  always_comb if (Live & Boot) inv_boot: assert (~dut.cpu.new_irq & ~dut.cpu.gen_csr.csr.mie_mtie & SpecPC == 0);

  // the class of the instruction agrees with its bits
  logic IsFenceI;
  assign IsFenceI = E.I == 32'h0000100F;
  // the CSRs that the decoder picks, by bits 6, 2, 1 and 0 of the address, for those that SERV has and for all others
  logic RStatus, RMie, RTvec, RScratch, REPC, RCause, RTval;
  assign RTvec    = E.I[20] & ~E.I[26];
  assign REPC     = E.I[20] & E.I[26] & ~E.I[21];
  assign RTval    = E.I[20] & E.I[26] & E.I[21];
  assign RScratch = ~E.I[20] & E.I[26] & ~E.I[21];
  assign RCause   = ~E.I[20] & E.I[21];
  assign RStatus  = ~E.I[20] & ~E.I[26] & ~E.I[22];
  assign RMie     = ~E.I[20] & ~E.I[26] & E.I[22];
  always_comb if (Live & Ph != RD1 & ~Boot) begin
    inv_class: assert (E.I[1:0] == 2'b11 & E.Load == (Op == 5'b00000) & E.Store == (Op == 5'b01000) & E.Branch == (Op == 5'b11000) & E.Jump == (Op inside {5'b11001, 5'b11011}) &
                       E.Fence == (Op == 5'b00011) & E.MulDiv == (Op == 5'b01100 & E.I[25]) & (~E.Fence | F3 == 0 | IsFenceI));
    inv_ops:   assert (Op inside {5'b00000, 5'b01000, 5'b11000, 5'b11001, 5'b11011, 5'b00011, 5'b01100, 5'b00100, 5'b01101, 5'b00101, 5'b11100});
    inv_class2: assert (E.RdWrite == (~E.Trap & ~(Op inside {5'b01000, 5'b11000, 5'b00011}) & (Op != 5'b11100 | F3 != 0) & E.Rd != 0) & E.Rd == E.I[11:7] & E.Csr == (Op == 5'b11100 & F3 != 0 & ~E.Int));
    inv_class3: assert ((~E.Mret | (Op == 5'b11100 & F3 == 0 & E.I[21] & ~E.Trap)) & (Op != 5'b11100 | F3 != 0 | E.Int | (E.Mret ^ E.Trap)) &
                        (E.Trap == (E.Int | E.Mis | (Op == 5'b11100 & F3 == 0 & ~E.I[21]))) & (~E.Mis | (~E.Int & (E.Load | E.Store))));
    inv_f3:    assert ((~E.Branch | F3[2:1] != 2'b01) & (~E.Load | ~(F3 inside {3'b011, 3'b110, 3'b111})) & (~E.Store | F3 inside {3'b000, 3'b001, 3'b010}) &
                       (Op != 5'b11001 | F3 == 0) & (Op != 5'b11100 | (F3 == 0 ? E.Rd == 0 : F3[1:0] != 0)));
    inv_srl:   assert (~(IsShift & ~IsRight) | ~E.I[30]);
    inv_cov:   assert (~(Op == 5'b11100) | ~E.Int | (F3 != 0 ? ~(RStatus | RMie | REPC | RTval) : E.I[21:20] == 2'b01));
  end

  ///////////////////////////////////////////
  // Immediate: a chain of shift registers
  ///////////////////////////////////////////
  logic [31:0] Imm;                                          // as the chain delivers it; bit 0 of B and J immediates is dropped later
  logic        TypeI, TypeU, TypeJ, TypeS, TypeB, CsrI;
  logic [19:0] Chain, ChainJ, ChainU;
  logic [10:0] ChainI, ChainS;
  assign TypeI = Op inside {5'b00000, 5'b00100, 5'b11001} | IsFenceI;
  assign TypeU = Op inside {5'b00101, 5'b01101};
  assign TypeJ = Op == 5'b11011;
  assign TypeS = Op == 5'b01000;
  assign TypeB = Op == 5'b11000;
  assign CsrI  = Op == 5'b11100 & F3[2];
  logic        UseA;                                         // rs1 is an operand
  assign UseA  = ~TypeJ & ~TypeU & ~CsrI & (~E.Fence | IsFenceI);
  always_comb begin
    Imm = {{20{E.I[31]}}, E.I[31:20]};
    if (TypeS) Imm = {{20{E.I[31]}}, E.I[31:25], E.I[11:7]};
    if (TypeB) Imm = {{20{E.I[31]}}, E.I[7], E.I[30:25], E.I[11:7]};
    if (TypeJ) Imm = {{12{E.I[31]}}, E.I[19:12], E.I[20], E.I[30:20]};
    if (TypeU) Imm = {E.I[31:12], 12'b0};
  end
  logic        Imm31, Imm7;
  logic [8:0]  Imm19;
  logic [5:0]  Imm30;
  logic [4:0]  Imm24, Imm11;
  logic [39:0] RotU;
  assign Imm31 = dut.cpu.immdec.gen_immdec_w_eq_1.imm31;
  assign Imm7  = dut.cpu.immdec.gen_immdec_w_eq_1.imm7;
  assign Imm19 = dut.cpu.immdec.gen_immdec_w_eq_1.imm19_12_20;
  assign Imm30 = dut.cpu.immdec.gen_immdec_w_eq_1.imm30_25;
  assign Imm24 = dut.cpu.immdec.gen_immdec_w_eq_1.imm24_20;
  assign Imm11 = dut.cpu.immdec.gen_immdec_w_eq_1.imm11_7;
  assign ChainJ = 20'($signed(Imm) >>> K);
  assign ChainI = 11'($signed(Imm) >>> K);
  assign RotU   = {2{E.I[19:12], E.I[20], E.I[30:25], E.I[24:20]}};
  assign ChainU = 20'(RotU >> (K >= 5'd20 ? K - 5'd20 : K));
  always_comb if (Live & ~Boot) begin
    inv_imm31: assert (Imm31 == ID[31]);
    if (Ph == RD1) inv_immd: assert ({Imm19, Imm7, Imm30, Imm24, Imm11} == {SInstr[19:12], SInstr[20], SInstr[7], SInstr[30:25], SInstr[24:20], SInstr[11:7]});
    if (Ph == RD2) inv_imm0: assert ({Imm19, Imm7, Imm30, Imm24, Imm11} == {E.I[19:12], E.I[20], E.I[7], E.I[30:25], E.I[24:20], E.I[11:7]});
    if (First) begin
      if (TypeI)         inv_immi: assert ({Imm30, Imm24} == ChainI);
      if (TypeS | TypeB) inv_imms: assert ({Imm30, Imm11} == ChainI);
      if (TypeB)         inv_immb: assert (Imm7 == (K == 0 ? E.I[7] : E.I[31]));
      if (TypeJ)         inv_immj: assert ({Imm19, Imm30, Imm24} == ChainJ);
      if (TypeU)         inv_immu: assert ({Imm19, Imm30, Imm24} == ChainU);
      if (CsrI)          inv_immc: assert (Imm19 == 9'({E.I[19:12], E.I[20]} >> K));
    end
    // the same registers hold the register numbers
    if (Ph != RD1 & ~(Op inside {5'b01000, 5'b11000, 5'b00011})) inv_rd: assert (Imm11 == E.I[11:7]);
    if (First & IsFenceI) inv_immf: assert ({Imm19, Imm30, Imm24} == {9'd2 >> K, 11'd0});
    if ((Ph == RD2 | First) & UseA) inv_rs1: assert (Imm19[8:4] == E.I[19:15]);
    if ((Ph == RD2 | First) & Op inside {5'b01100, 5'b01000, 5'b11000}) inv_rs2: assert (Imm24 == E.I[24:20]);
  end

  ///////////////////////////////////////////
  // Register file
  ///////////////////////////////////////////
  logic        UseB, CsrFile, We0, We1;
  logic [1:0]  CsrSel;
  logic [5:0]  Wreg0, Wreg1;
  logic [31:0] CsrOld, SB, WV0, WV1;
  logic [35:0][31:0] Old;
  assign CsrFile = E.Csr & (RTvec | RScratch | REPC | RTval);
  assign CsrSel  = RTvec ? 2'd1 : REPC ? 2'd2 : RTval ? 2'd3 : 2'd0;
  assign Old     = {S.Tval, S.EPC, S.Tvec, S.Scratch, SpecRF, 32'b0};
  assign CsrOld  = CsrSel == 0 ? S.Scratch : CsrSel == 1 ? S.Tvec : CsrSel == 2 ? S.EPC : S.Tval;
  assign UseB    = Op inside {5'b01100, 5'b01000, 5'b11000} | CsrFile | E.Mret | (E.Trap & ~(E.Mis & Ph == PASS1));
  assign SB      = E.Trap & ~(E.Mis & Ph inside {RD2, PASS1}) ? S.Tvec : E.Mret ? S.EPC : CsrFile ? CsrOld : E.B;
  assign We0     = E.Trap | E.RdWrite;
  assign We1     = E.Trap | CsrFile;
  assign Wreg0   = E.Trap ? 6'd35 : {1'b0, E.Rd};
  assign Wreg1   = E.Trap ? 6'd34 : {4'b1000, CsrSel};
  assign WV0     = E.Int ? IntTval : E.Trap ? E.N.Tval : E.Val;
  assign WV1     = E.Trap ? SpecPC : E.CsrNew;

  logic [4:0] Rcnt;
  logic [1:0] RamQ, R0, W0r;
  logic [2:0] W1r;
  assign Rcnt = dut.rf_ram_if.rcnt;
  assign RamQ = dut.rdata;
  assign R0   = dut.rf_ram_if.rdata0;
  assign W0r  = dut.rf_ram_if.wdata0_r;
  assign W1r  = dut.rf_ram_if.wdata1_r;
  always_comb if (Live) begin
    inv_rcnt: assert (InPass ? Rcnt == K + 5'd2 : Ph inside {RD1, TR1} ? Rcnt == 0 : Ph inside {RD2, TR2} ? Rcnt == 5'd1 :
                      Ph == FETCH & Tail != 2'd2 ? Rcnt == (Boot ? 5'd0 : 5'd2) + {3'b0, Tail} : 1'b1);
    inv_rreq: assert (dut.rf_ram_if.rreq_r == (Ph inside {RD1, TR1}) & dut.rf_ram_if.rgnt == (Ph inside {RD2, TR2}));
    if ((InPass & (K != 0 | ReadPass)) | (Ph == FETCH & ~Boot & Tail != 2'd2)) inv_rtrig: assert (dut.rf_ram_if.rtrig1 == ~Rcnt[0]);
    if (Ph inside {RD1, RD2, TR1, TR2} | (ReadPass & K < 5'd30)) inv_rgate: assert (dut.rf_ram_if.rgate);
    // writes: two bits at a time, 2 and 3 cycles late
    inv_wen:  assert ((Ph == FETCH & Boot & Tail != 2'd2) | {dut.rf_ram_if.wen0_r, dut.rf_ram_if.wen1_r} ==
                      ((Ph == PASS2 & K >= 5'd2) | (Ph == FETCH & ~Boot & Tail != 2'd2) ? {We0, We1} : 2'b00));
    if (Ph == PASS2) begin
      if (We0) inv_wd0: assert (E.Int | dut.wdata0 == WV0[K]);
      if (We1) inv_wd1: assert (dut.wdata1 == WV1[K]);
      if (We0 & K >= 5'd1) inv_w0a: assert (W0r[1] == WV0[K - 5'd1]);
      if (We0 & K >= 5'd2) inv_w0b: assert (W0r[0] == WV0[K - 5'd2]);
      if (We1 & K >= 5'd1) inv_w1a: assert (W1r[2] == WV1[K - 5'd1]);
      if (We1 & K >= 5'd2) inv_w1b: assert (W1r[1] == WV1[K - 5'd2]);
      if (We1 & K >= 5'd3) inv_w1c: assert (W1r[0] == WV1[K - 5'd3]);
    end
    // reads: operand streams E.A and SB
    if (Ph == RD2 & UseA) inv_rq0: assert (RamQ == E.A[1:0]);
    if (ReadPass) begin
      if (UseA & First) begin
        inv_ra: assert (R0[0] == E.A[K] & (K[0] | R0[1] == E.A[K | 5'd1]));
        if (K[0] & K != 5'd31) inv_rqa: assert (RamQ == {E.A[(K + 5'd1) | 5'd1], E.A[K + 5'd1]});
      end
      if (UseB & ~K[0]) inv_rqb: assert (RamQ == {SB[K | 5'd1], SB[K]});
      if (UseB & K[0]) inv_rb: assert (dut.rf_ram_if.rdata1 == SB[K]);
    end
    if (~(Ph inside {FETCH, RD1})) begin
      if (UseA) inv_ea: assert (E.A == (E.I[19:15] == 0 ? 32'd0 : SpecRF[E.I[19:15]]));
      if (Op inside {5'b01100, 5'b01000, 5'b11000}) inv_eb: assert (E.B == (E.I[24:20] == 0 ? 32'd0 : SpecRF[E.I[24:20]]));
    end
  end
  for (genvar r = 1; r < 36; r++) begin : file
    logic [31:0] Want;
    logic        Pend0, Pend1;
    assign Pend0 = Ph == FETCH & Tail == 2'd0 & We0 & Wreg0 == r;
    assign Pend1 = Ph == FETCH & Tail != 2'd2 & We1 & Wreg1 == r;
    for (genvar p = 0; p < 16; p++) begin : pair
      assign Want[2*p+:2] = Ph == PASS2 & We0 & Wreg0 == r & K1 > 2*p+2 ? WV0[2*p+:2] : Ph == PASS2 & We1 & Wreg1 == r & K1 > 2*p+3 ? WV1[2*p+:2] : Old[r][2*p+:2];
    end
    always_comb if (Live & ~Boot) begin
      inv_file: assert (RF[r][29:0] == Want[29:0] & (Pend0 | Pend1 | RF[r][31:30] == Want[31:30]));
      inv_pend: assert ((~Pend0 | W0r == Old[r][31:30]) & (~Pend1 | (Tail == 2'd0 ? W1r[2:1] : W1r[1:0]) == Old[r][31:30]));
    end
  end

  ///////////////////////////////////////////
  // Arithmetic, shifts and comparison
  ///////////////////////////////////////////
  logic        Sub, UseAlu, Arith;
  logic [31:0] OpB, OpBX;
  logic [32:0] Sum, SumC;
  assign Sub    = F3[1] | F3[0] | (Op[3] & E.I[30]) | Op[4];
  assign OpB    = Op[3] ? E.B : Imm;
  assign OpBX   = OpB ^ {32{Sub}};
  assign Sum    = {1'b0, E.A} + {1'b0, OpBX} + {32'b0, Sub};
  assign SumC   = Sum ^ {1'b0, E.A} ^ {1'b0, OpBX};          // carry into each bit
  assign Arith  = Op inside {5'b00100, 5'b01100} & ~E.MulDiv & ~E.Int;
  assign UseAlu = (Arith & (F3 == 0 | IsSlt)) | (E.Branch & ~E.Int);
  logic Eq, LtU, Lt;
  assign Eq  = Sum[31:0] == 0;
  assign LtU = ~Sum[32];
  assign Lt  = E.A[31] ^ ~OpB[31] ^ Sum[32];
  always_comb if (Live) begin
    if (First & UseAlu) inv_cy: assert (dut.cpu.alu.add_cy_r == SumC[K]);
    if (Ph == PASS1 & E.Branch & F3[2:1] == 2'b00 & K != 0) inv_eq: assert (dut.cpu.alu.cmp_r == ((Sum[31:0] & ~(32'hffffffff << K)) == 0));
    if (Ph == PASS2 & IsSlt & K == 0 & ~E.Int) inv_slt: assert (dut.cpu.alu.cmp_r == E.Val[0]);
  end
  // the values of the specification, as this datapath makes them
  always_comb if (Live & ~(Ph inside {FETCH, RD1}) & ~E.Trap) begin
    if (Arith & F3 == 0) inv_vadd: assert (E.Val == Sum[31:0]);
    if (Arith & IsSlt)   inv_vslt: assert (E.Val == {31'b0, F3[0] ? LtU : Lt});
    if (E.Branch)        inv_vbr:  assert (E.Taken == (F3[0] ^ (F3[2] ? (F3[1] ? LtU : Lt) : Eq)));
    if (Arith & F3 == 3'b100) inv_vxor: assert (E.Val == (E.A ^ OpB));
    if (Arith & F3 == 3'b110) inv_vor:  assert (E.Val == (E.A | OpB));
    if (Arith & F3 == 3'b111) inv_vand: assert (E.Val == (E.A & OpB));
    if (IsShift & ~IsRight) inv_vsll: assert (E.Val == E.A << Sh);
    if (IsRight)            inv_vsrl: assert (E.Val == 32'($signed({E.I[30] & E.A[31], E.A}) >>> Sh));
    if (E.MulDiv)           inv_vmd:  assert (E.Val == E.Word);
  end

  ///////////////////////////////////////////
  // Address register, which also shifts
  ///////////////////////////////////////////
  logic [31:0] BA, BI, Q, Buf, ShV, Filled;
  logic [32:0] SumQ, SumQC;
  logic [61:0] In1, In1M;
  logic        UseQ;
  logic [5:0]  Down;
  assign Buf   = dut.cpu.bufreg.data;
  assign Down  = dut.cpu.bufreg2.dhi[5:0];
  assign BA    = ~Op[4] | (~Op[1] & Op[0]) ? E.A : 32'd0;
  assign BI    = ~Op[2] ? {Imm[31:1], Imm[0] & ~(TypeB | TypeJ)} : 32'd0;
  assign SumQ  = {1'b0, BA} + {1'b0, BI};
  assign SumQC = SumQ ^ {1'b0, BA} ^ {1'b0, BI};
  assign Q     = SumQ[31:0];
  assign UseQ  = ~E.Fence | IsFenceI;
  assign In1   = {Q, 30'b0} >> K;
  assign In1M  = {32'hffffffff, 30'b0} >> K;
  assign ShV   = $signed(E.Val) >>> K;                       // what is left of a right shift result, with copies of its sign
  assign Filled = 32'hffffffff >> K;
  always_comb if (Live & UseQ) begin
    if (Ph == PASS1) begin
      inv_qcy: assert (dut.cpu.bufreg.c_r == SumQC[K]);
      inv_q1:  assert (((In1[29:0] ^ Buf[31:2]) & In1M[29:0]) == 0);
      inv_ql:  assert ((K != 5'd1 | Buf[1] == Q[0]) & (K < 5'd2 | Buf[1:0] == Q[1:0]));
    end
    if (Ph inside {TR1, TR2} | (Ph == WAIT & ~IsShift)) inv_q: assert (Buf == Q);
    if (Ph == PASS2 & (E.Load | E.Store | E.MulDiv) & ~E.Trap) inv_qlsb: assert (Buf == Q);
    if (Ph == PASS2 & (E.Jump | E.Branch | E.Mis) & ~E.Int) inv_q2: assert (((Buf ^ (Q >> K)) & Filled) == 0);
    if (~(Ph inside {FETCH, RD1}) & (E.Load | E.Store)) inv_vadr: assert (E.Adr == Q);
    if (~(Ph inside {FETCH, RD1}) & E.Mis) inv_vtval: assert (E.N.Tval == Q);
    if (~(Ph inside {FETCH, RD1}) & (E.Load | E.Store) & ~E.Int) inv_vmis: assert (E.Mis == ((F3[1] & Q[1:0] != 0) | (F3[0] & Q[0])));
    // right shift: one place in each cycle of WAIT, then out.  Down counts the places left, less one
    if (Ph == WAIT & IsRight) inv_shw: assert (Down < {1'b0, Sh} & Buf == 32'($signed({E.I[30] & E.A[31], E.A}) >>> (Sh - 5'd1 - Down[4:0])));
    if (Ph == PASS2 & IsRight & ~E.Int) inv_shr: assert (((Buf ^ (E.Val >> K)) & Filled) == 0);
    // left shift: zeros for Sh cycles, then out
    if (Ph == PASS2 & IsShift & ~IsRight & ~E.Int) begin
      inv_sld: assert (Down == {1'b0, Sh} - K1);
      inv_shl: assert (K < Sh ? Buf == E.A : ((Buf ^ (E.Val >> K)) & Filled) == 0);
    end
    if (Ph == PASS1 & IsShift & K >= 5'd8) inv_shamt: assert (Down == {1'b0, Sh});
  end

  ///////////////////////////////////////////
  // Data register
  ///////////////////////////////////////////
  logic [31:0] Dat, LV;
  logic [1:0]  Lsb;
  logic [5:0]  Moved, Width, Last;                           // shifts made so far
  logic [63:0] DIn, DInM;
  assign Dat   = {dut.cpu.bufreg2.dhi, dut.cpu.bufreg2.dlo};
  assign Lsb   = E.MulDiv ? 2'b00 : Q[1:0];
  assign Moved = K1 < 6'd32 - {1'b0, Lsb, 3'b000} ? K1 : 6'd32 - {1'b0, Lsb, 3'b000};
  assign DIn   = {E.B, 32'b0} >> Moved;
  assign DInM  = {32'hffffffff, 32'b0} >> Moved;
  assign LV    = E.Word >> {Lsb, 3'b000};
  assign Width = E.MulDiv | F3[1] ? 6'd32 : F3[0] ? 6'd16 : 6'd8;
  assign Last  = (K1 < Width ? K1 : Width) - 6'd1;
  always_comb if (Live & ~E.Trap) begin
    if (Ph == PASS1 & (E.Store | E.MulDiv)) inv_d1: assert (((Dat ^ DIn[31:0]) & DInM[31:0]) == 0);
    if (Ph == PASS1 & IsShift & K < 5'd8) inv_ds: assert (((Dat[31:24] ^ 8'({OpB[7:0], 8'b0} >> K)) & 8'(16'hff00 >> K)) == 0);
    if (Ph == WAIT & E.Store)  inv_dst: assert (Dat == E.B << {Lsb, 3'b000} | Lsb != 0);
    if (Ph == WAIT & E.Store)  inv_dst2: assert (((Dat ^ (E.B << {Lsb, 3'b000})) & (32'hffffffff << {Lsb, 3'b000})) == 0);
    if (Ph == WAIT & E.MulDiv) inv_dmd: assert (Dat == E.B);
    if (Ph == PASS2 & (E.Load | E.MulDiv)) begin
      inv_d2:   assert (((Dat ^ (E.Word >> Moved)) & (32'hffffffff >> Moved)) == 0);
      if (K != 0) inv_sign: assert (dut.cpu.mem_if.signbit == LV[Last[4:0]]);
    end
    if (~(Ph inside {FETCH, RD1})) begin
      if (E.Load)  inv_vld: assert (E.Val == (F3[1] ? LV : F3[0] ? {{16{~F3[2] & LV[15]}}, LV[15:0]} : {{24{~F3[2] & LV[7]}}, LV[7:0]}));
      if (E.Load)  inv_word: assert (E.Adr[31:2] != T | E.Word == SpecMem);
      if (E.Store) inv_vst: assert (E.Data == E.B << {Lsb, 3'b000});
      if (E.Load | E.Store) inv_vstrb: assert (E.Strb == (F3[1] ? 4'b1111 : F3[0] ? 4'b0011 << Lsb : 4'b0001 << Lsb));
    end
  end

  ///////////////////////////////////////////
  // PC
  ///////////////////////////////////////////
  logic [31:0] Inc, OA, OB;
  logic [32:0] Sum4, Sum4C, SumO, SumOC;
  logic        PcRel, UseO;
  assign Inc   = E.Comp ? 32'd2 : 32'd4;
  assign Sum4  = {1'b0, SpecPC} + {1'b0, Inc};
  assign Sum4C = Sum4 ^ {1'b0, SpecPC} ^ {1'b0, Inc};
  assign PcRel = Op[2:0] == 3'b000 | Op[1:0] == 2'b11 | (Op[4] & Op[2] & E.I[20]) | Op[4:3] == 2'b00;
  assign OA    = PcRel ? SpecPC : 32'd0;
  assign OB    = TypeU ? Imm : E.Jump | E.Branch ? Q : 32'd0;
  assign SumO  = {1'b0, OA} + {1'b0, OB};
  assign SumOC = SumO ^ {1'b0, OA} ^ {1'b0, OB};
  assign UseO  = ~E.Int & (TypeU | E.Jump | E.Branch | (Op == 5'b11100 & F3 == 0));
  always_comb if (Live) begin
    inv_pc:  assert (dut.cpu.wb_ibus_adr == (Ph == PASS2 ? 32'({E.NextPC, SpecPC} >> K) : SpecPC));
    if (Ph == PASS2) begin
      inv_cy4: assert (dut.cpu.ctrl.pc_plus_4_cy_r == Sum4C[K]);
      if (UseO) inv_cyo: assert (dut.cpu.ctrl.pc_plus_offset_cy_r == SumOC[K]);
    end
    if (~(Ph inside {FETCH, RD1})) begin
      inv_vpc: assert (E.NextPC == (E.Trap ? {S.Tvec[31:2], 2'b00} : E.Mret ? {S.EPC[31:2], 2'b00} : E.Jump | (E.Branch & E.Taken) ? {SumO[31:1], 1'b0} : Sum4[31:0]));
      if (E.Jump & ~E.Trap) inv_vlink: assert (E.Val == Sum4[31:0]);
      if (TypeU & ~E.Trap)  inv_vu: assert (E.Val == SumO[31:0]);
      if (E.Trap & ~E.Int & ~E.Mis) inv_vbrk: assert (E.N.Tval == SumO[31:0]);
      if (E.Trap) inv_vepc: assert (E.N.EPC == SpecPC & E.N.Tvec == S.Tvec & E.N.Scratch == S.Scratch & E.N.MTIE == S.MTIE);
    end
  end

  ///////////////////////////////////////////
  // CSRs
  ///////////////////////////////////////////
  logic [11:0] CA;
  logic [31:0] Opnd, CV;
  logic        CMie, CMtie, CMpie, CInt;
  logic [3:0]  CCode;
  assign CMie  = dut.cpu.gen_csr.csr.mstatus_mie;
  assign CMpie = dut.cpu.gen_csr.csr.mstatus_mpie;
  assign CMtie = dut.cpu.gen_csr.csr.mie_mtie;
  assign CInt  = dut.cpu.gen_csr.csr.mcause31;
  assign CCode = dut.cpu.gen_csr.csr.mcause3_0;
  assign CA    = E.I[31:20];
  assign Opnd  = F3[2] ? {27'b0, E.I[19:15]} : E.A;
  always_comb begin
    CV = CsrFile ? CsrOld : 32'd0;
    if (RStatus) CV = {19'b0, 2'b11, 7'b0, S.MIE, 3'b0};
    if (RCause)  CV = CV | {S.CauseInt, 27'b0, S.CauseCode};
    if (CA == 12'h304) CV = {24'b0, S.MTIE, 7'b0};
  end
  always_comb if (Live & ~Boot) begin
    inv_mpie: assert (CMpie == S.MPIE);
    inv_mtie: assert (CMtie == (Ph == PASS2 & E.Csr & RMie & K > 5'd7 ? E.N.MTIE : S.MTIE));
    inv_mie:  assert (CMie == (Ph inside {FETCH, RD1} ? S.MIE : E.Mret ? S.MPIE : Ph == PASS2 & E.Csr & RStatus & K > 5'd3 ? E.N.MIE : S.MIE));
    if (Ph == FETCH & E.Mret) inv_mret: assert (S.MIE == S.MPIE);
    if (Ph == FETCH & E.Trap) inv_tcause: assert (S.CauseInt == E.Int);
    inv_cint: assert (CInt == (E.Trap & (E.Mis ? Ph inside {TR2, PASS2} : Ph inside {RD2, PASS2}) ? E.Int : S.CauseInt));
    if (~(Ph == PASS2 & Op == 5'b11100 & F3 != 0 & RCause)) inv_code: assert (CCode == S.CauseCode);
    if (Ph == PASS2 & E.Csr & RCause) inv_code2: assert (CCode == (K < 5'd4 ? 4'({E.CsrNew[3:0], S.CauseCode} >> K) : E.CsrNew[3:0]));
    inv_irqr: assert (~dut.cpu.gen_csr.csr.timer_irq_r | (Ph == FETCH ? ~(S.MIE & S.MTIE) : dut.cpu.new_irq));
    if (~(Ph inside {FETCH, RD1})) begin
      if (E.Csr) begin
        inv_blind: assert (CA != 12'h304 | (E.Rd == 0 & (F3[1:0] == 2'b01 | Opnd[7])));
        inv_vcsr: assert (E.Val == CV & E.CsrNew == (F3[1:0] == 2'b01 ? Opnd : F3[1:0] == 2'b10 ? CV | Opnd : CV & ~Opnd));
        inv_vcsrn: assert ({E.N.MIE, E.N.MPIE, E.N.MTIE, E.N.CauseInt, E.N.CauseCode} ==
          {RStatus ? E.CsrNew[3] : S.MIE, S.MPIE, RMie ? E.CsrNew[7] : S.MTIE, RCause ? {E.CsrNew[31], E.CsrNew[3:0]} : {S.CauseInt, S.CauseCode}});
        inv_vcsrf: assert ({E.N.Scratch, E.N.Tvec, E.N.EPC, E.N.Tval} ==
          {RScratch ? E.CsrNew : S.Scratch, RTvec ? E.CsrNew : S.Tvec, REPC ? E.CsrNew : S.EPC, RTval ? E.CsrNew : S.Tval});
      end else if (E.Trap)
        inv_vtrap: assert ({E.N.MIE, E.N.MPIE, E.N.CauseInt, E.N.CauseCode} ==
          {1'b0, S.MIE, E.Int, E.Int ? 4'd7 : E.Mis ? {2'b01, E.Store, 1'b0} : E.I[20] ? 4'd3 : 4'd11});
      else
        inv_vsame: assert (E.N == {E.Mret ? S.MPIE : S.MIE, S[$bits(csrs_t)-2:0]});
    end
  end

  ///////////////////////////////////////////
  // Multiplier and divider model, and progress
  ///////////////////////////////////////////
  logic [6:0] Left;
  always_comb begin                                          // cycles that a division still takes
    Left = 7'd0;
    for (int i = 0; i < 32; i++) if (mdu.quotient_msk[i]) Left = 7'(i + 1);
  end
  always_comb if (Live) begin
    inv_quiet: assert (mdurule.Quiet != 2'd3 & (Ph != PASS1 | mdurule.Quiet == 2'd2 | (K == 5'd1 & mdurule.Quiet == 2'd1) | K == 0) & (Ph != WAIT | ~E.MulDiv | mdurule.Asked | mdurule.Quiet == 2'd2));
    inv_asked: assert (~mdurule.Asked | (Ph == WAIT & E.MulDiv & mdurule.Last == {F3, E.A, E.B}));
    inv_div:  assert ((~mdu.running & ~mdu.div_ready) | (Ph == WAIT & E.MulDiv & F3[2] & ~(mdu.running & mdu.div_ready)));
    if (mdu.running) inv_msk: assert ($onehot0(mdu.quotient_msk));
    if (Ph == PASS1) inv_mul: assert ((K == 0 | ~mdu.mul_en) & (K < 5'd2 | ~mdu.mul_done));
    if (Ph == WAIT & E.MulDiv & F3[2]) inv_mul3: assert (~mdu.mul_en & ~mdu.mul_done);
    if (Ph == WAIT & E.MulDiv & ~F3[2]) inv_mul2: assert (Age <= 7'd36 + {6'b0, mdu.mul_en} + {5'b0, mdu.mul_done, 1'b0} & (mdu.mul_en | ~mdu.mul_done));
    if (Ph == WAIT & E.MulDiv & F3[2]) inv_agediv: assert (Age <= (mdu.div_ready ? 7'd70 : mdu.running ? 7'd69 - Left : 7'd36));
    if (Ph == WAIT & IsRight) inv_agesh: assert (Age <= 7'd67 - {1'b0, Down});
    if (Ph == WAIT & Bus) inv_agebus: assert (Age <= 7'd36);
    inv_age: assert (Ph == FETCH ? Age <= {6'b0, dut.cpu.gen_align.align.ctrl_misal} : Ph == RD1 ? Age <= 7'd2 : Ph == RD2 ? Age <= 7'd3 : Ph == PASS1 ? Age <= 7'd4 + {2'b0, K} :
                     Ph == TR1 ? Age <= 7'd36 : Ph == TR2 ? Age <= 7'd37 : Ph == PASS2 ? Age <= 7'd71 + {2'b0, K} : 1'b1);
  end
