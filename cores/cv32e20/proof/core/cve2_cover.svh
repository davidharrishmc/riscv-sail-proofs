// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
  // Covers of cve2_refine.sv: each kind of step is reached from reset, so the assumptions do not exclude it.
  logic [6:0] Op;
  logic [2:0] F3;
  logic       DoneOk, WasTrap, WasInt, WasMret, Slept, Stored, Changed, Fenced, Withdrawn;
  logic SetEn;                                               // the last step was a CSRRS that enabled interrupts
  logic Again, Ran;                                          // reset was asserted again after the program had run
  always_ff @(posedge clk_i)
    if (~Started) {Again, Ran} <= '0;
    else {Again, Ran} <= {Again | (Ran & ~rst_ni), Ran | (rst_ni & StepDone)};
  assign {Op, F3} = {SInstr[6:0], SInstr[14:12]};
  assign DoneOk = Live & StepDone;
  always_ff @(posedge clk_i)
    if (~rst_ni) {SetEn, WasTrap, WasInt, WasMret, Slept, Stored, Changed, Fenced, Withdrawn} <= '0;
    else begin
      if (Step)     SetEn   <= StepDone & CsrWrite & SInstr[13:12] == 2'b10 & NextCSR.MIE & ~SpecCSR.MIE;
      if (StepTrap) WasTrap <= 1'b1;
      if (StepInt)  WasInt  <= 1'b1;
      if (StepMret) WasMret <= 1'b1;
      if (Fsm == SLEEP & ~Tick) Slept <= 1'b1;
      if (GrantD & data_we_o & ~Seen & IsV(BusMemN)) Changed <= 1'b1;               // the program writes a new value to the tracked half
      if (StepDone & FenceI & Changed) Fenced <= 1'b1;
      if (Fsm == IRQ_TAKEN & ~IrqNow) Withdrawn <= 1'b1;
    end
  for (genvar f = 0; f < 8; f++) begin : funct3
    always_comb begin
      cov_op:     cover (DoneOk & Op == 7'b0110011 & ~MulDiv & F3 == f & RdWrite & RdVal != 0);
      cov_opimm:  cover (DoneOk & Op == 7'b0010011 & F3 == f & RdWrite & RdVal != 0);
      cov_muldiv: cover (DoneOk & MulDiv & F3 == f & RdWrite & RdVal != 0);
      if (f != 2 & f != 3) begin
        cov_brt:  cover (DoneOk & Branch & Taken & F3 == f);
        cov_brn:  cover (DoneOk & Branch & ~Taken & F3 == f);
      end
      if (f != 0 & f != 4) cov_csr: cover (DoneOk & Csr & F3 == f & CsrWrite & RdWrite & CsrVal != 0);
      if (f < 6 & f != 3)     cov_load:  cover (DoneOk & Load & F3 == f & RdWrite & RdVal != 0);
      if (f inside {1, 2, 5}) cov_split: cover (DoneOk & Load & Cross & F3 == f & RdWrite & RdVal != 0);
      if (f < 3)              cov_store: cover (DoneOk & Store & F3 == f);
      if (f inside {1, 2})    cov_splitst: cover (DoneOk & Store & Cross & F3 == f);
    end
  end
  always_comb begin
    cov_lui:     cover (DoneOk & Op == 7'b0110111 & RdWrite);
    cov_auipc:   cover (DoneOk & Op == 7'b0010111 & RdWrite);
    cov_jal:     cover (DoneOk & Jump & Op[3] & RdWrite);
    cov_jalr:    cover (DoneOk & Jump & ~Op[3] & NextPC[1]);
    cov_comp:    cover (DoneOk & Comp & SpecPC[1]);
    cov_wide:    cover (DoneOk & ~Comp & SpecPC[1]);
    cov_fence:   cover (DoneOk & Fence & ~FenceI);
    cov_fencei:  cover (DoneOk & FenceI);
    cov_newcode: cover (DoneOk & Fenced & Seen & PCD[31:1] == {T, Half} & RawD[15:0] == V);
    cov_wfi:     cover (DoneOk & Wfi);
    cov_awake:   cover (DoneOk & Slept);
    cov_wfiint:  cover (Live & Slept & StepInt);
    cov_ecall:   cover (Live & StepTrap & NextCSR.CauseCode == 6'd11);
    cov_ebreak:  cover (Live & StepTrap & NextCSR.CauseCode == 6'd3);
    cov_illegal: cover (Live & StepTrap & NextCSR.CauseCode == 6'd2 & ~Comp);
    cov_illegalc: cover (Live & StepTrap & NextCSR.CauseCode == 6'd2 & Comp);
    cov_illcsr:  cover (Live & StepTrap & NextCSR.CauseCode == 6'd2 & Csr);
    cov_ferr:    cover (Live & StepTrap & ErrD & ~Err2D);
    cov_ferr2:   cover (Live & StepTrap & ErrD & Err2D);
    cov_lderr:   cover (Live & StepTrap & ~ErrD & Load & ~Cross);
    cov_lderr0:  cover (Live & StepTrap & ~ErrD & Load & Err0 & Cross);
    cov_lderr1:  cover (Live & StepTrap & ~ErrD & Load & ~Err0 & Err1);
    cov_sterr:   cover (Live & StepTrap & ~ErrD & Store & ~Cross);
    cov_sterr1:  cover (Live & StepTrap & ~ErrD & Store & ~Err0 & Err1);
    cov_handler: cover (DoneOk & WasTrap);
    cov_mret:    cover (Live & StepMret & WasTrap);
    cov_return:  cover (DoneOk & WasMret);
    cov_intfast: cover (Live & StepInt & IntCode == 6'd31);
    cov_intext:  cover (Live & StepInt & IntCode == 6'd11);
    cov_intsw:   cover (Live & StepInt & IntCode == 6'd3);
    cov_inttim:  cover (Live & StepInt & IntCode == 6'd7);
    cov_intset:  cover (Live & StepInt & SetEn);
    cov_inthandler: cover (DoneOk & WasInt);
    cov_nested:  cover (Live & StepInt & WasInt);
    cov_withdrawn: cover (DoneOk & Withdrawn);
    cov_x0:      cover (DoneOk & Load & Rd == 0);
    cov_cycle:   cover (DoneOk & SpecCSR.Cycle > 64'd2);
    cov_instret: cover (DoneOk & SpecCSR.Instret > 64'd1);
    cov_cyclewr: cover (DoneOk & CsrWrite & SInstr[31:20] == 12'hB80);
    cov_full:    cover (Live & FCnt == 2'd3);
    cov_drop:    cover (Live & ReqQ & DropQ & instr_gnt_i);
    cov_disc2:   cover (Live & Disc == 2'd2);
    cov_ls1:     cover (Live & LS == 3'd1);
    cov_ls3:     cover (Live & LS == 3'd3 & Cross);
    cov_ls4:     cover (Live & LS == 3'd4);
    cov_test:    cover (Live & Fsm == SLEEP & ~dut.clock_en & test_en_i);
    cov_rereset: cover (DoneOk & Again);
  end
