// Cases that the theorem is about, each reached from reset: cover.sh.
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

  logic [2:0] Count;                                         // instructions finished since reset
  logic       WaitI, WaitD;                                  // a bus made the core wait
  logic       IrqOn;                                         // the interrupt line has been 1 since the start
  always_ff @(posedge clk) IrqOn <= (~Started | IrqOn) & timer_irq;
  always_ff @(posedge clk)
    if (rst) {Count, WaitI, WaitD} <= '0;
    else begin
      if (Done & Count != 3'd7) Count <= Count + 3'd1;
      if (ibus_cyc & ~ibus_ack & Tail == 2'd2) WaitI <= 1'b1;
      if (dbus_cyc & ~dbus_ack) WaitD <= 1'b1;
    end
  logic       AfterAlias;                                    // the instruction before was for a CSR that SERV does not have
  always_ff @(posedge clk) if (rst) AfterAlias <= 1'b0; else if (Done) AfterAlias <= E.Alias;
  logic       LoadWord;
  assign LoadWord = E.Load & ~E.Trap & F3 == 3'b010 & E.RdWrite;
  always_comb if (Live & Done) begin
    cov_add:    cover (Arith & F3 == 0 & Op[3] & E.RdWrite & E.Val == 32'h12345678);
    cov_slt:    cover (IsSlt & E.RdWrite & E.Val[0]);
    cov_sll:    cover (IsShift & ~IsRight & Sh == 5'd7 & E.RdWrite & E.Val != 0);
    cov_sra:    cover (IsRight & E.I[30] & Sh == 5'd5 & E.RdWrite & E.Val[31]);
    cov_branch: cover (E.Branch & E.Taken);
    cov_jalr:   cover (E.Jump & ~TypeJ & E.NextPC[1]);
    cov_load:   cover (E.Load & ~E.Trap & E.RdWrite & F3 == 0 & E.Adr[31:2] == T & E.Adr[1:0] == 2'b11 & WaitD);
    cov_store:  cover (E.Store & ~E.Trap & F3 == 3'b001 & E.Adr[31:2] == T & E.Adr[1]);
    cov_fencei: cover (IsFenceI);
    cov_comp:   cover (E.Comp & WaitI);
    cov_half:   cover (SpecPC[1] & ~E.Comp & Count == 3'd1);                     // an instruction across two words
    cov_mul:    cover (E.MulDiv & ~F3[2] & E.RdWrite);
    cov_div:    cover (E.MulDiv & F3[2] & E.RdWrite);
    cov_csr:    cover (E.Csr & CsrFile & E.RdWrite & E.Val != E.CsrNew);
    cov_status: cover (E.Csr & CA == 12'h300 & S.MIE & ~E.N.MIE);
    cov_mret:   cover (E.Mret & ~S.MIE & S.MPIE & E.NextPC != 0);
    cov_ecall:  cover (E.Trap & ~E.Int & ~E.Mis & ~E.I[20] & E.NextPC != 0);
    cov_ebreak: cover (E.Trap & ~E.Int & ~E.Mis & E.I[20] & E.Comp);
    cov_mis:    cover (E.Mis & E.Store);
    cov_csri:   cover (E.Csr & F3[2] & CsrFile & E.RdWrite & E.CsrNew != E.Val);
    // instructions for CSRs that SERV does not have
    cov_altvec: cover (E.Alias & CA == 12'h301 & E.N.Tvec != S.Tvec & E.RdWrite);                    // misa
    cov_alscr:  cover (E.Alias & RScratch & E.N.Scratch != S.Scratch);
    cov_alrf:   cover (E.Alias & REPC & E.N.EPC != S.EPC & E.RdWrite);
    cov_altwo:  cover (E.Alias & CA == 12'hF12 & E.I[19:15] == 0 & ~S.MIE & E.N.MIE);                // a read of marchid sets MIE
    cov_almie:  cover (E.Alias & CA == 12'hF14 & E.I[19:15] == 0 & S.MTIE & ~E.N.MTIE);              // a read of mhartid clears MTIE
    cov_alnext: cover (AfterAlias & E.RdWrite);                                                      // the claim goes on
    cov_alint:  cover (E.Int & Op == 5'b11100 & F3 != 0 & CA == 12'h301);
    // interrupts on each kind of instruction
    cov_irq:    cover (E.Int & E.Load & Count == 3'd1);
    cov_irqsw:  cover (E.Int & E.Store & ~E.Comp);
    cov_irqmul: cover (E.Int & E.MulDiv & ~F3[2]);
    cov_irqdiv: cover (E.Int & E.MulDiv & F3[2]);
    cov_irqc:   cover (E.Int & E.Comp & SpecPC[1]);
    cov_irqf:   cover (E.Int & E.Fence & F3 == 0);
    cov_irqfi:  cover (E.Int & IsFenceI);
    cov_irqbr:  cover (E.Int & E.Branch);
    cov_irqcsr: cover (E.Int & Op == 5'b11100 & F3 != 0);
    cov_irqwfi: cover (E.Int & E.I == 32'h10500073);
    cov_irqjal: cover (E.Int & TypeJ);
    cov_irqjr:  cover (E.Int & E.Jump & ~TypeJ);
    cov_irqlui: cover (E.Int & Op inside {5'b01101, 5'b00101});                  // LUI or AUIPC
    cov_irqalu: cover (E.Int & Op inside {5'b00100, 5'b01100} & ~E.MulDiv & F3 == 0);
    // the free inputs are free: each bit of them can be 1 and can be 0.  The first two are for AnyT and AnyMem
    cov_word1:  cover (Count == 0 & LoadWord & E.Adr[31:2] == T & T == 30'h2AAAAAAA & E.Val == 32'hAAAAAAAA);
    cov_word0:  cover (Count == 0 & LoadWord & E.Adr[31:2] == T & T == 30'h15555555 & E.Val == 32'h55555555);
    cov_other1: cover (Count == 0 & LoadWord & E.Adr[31:2] != T & E.Val == 32'hAAAAAAAA);
    cov_other0: cover (Count == 0 & LoadWord & E.Adr[31:2] != T & E.Val == 32'h55555555);
    cov_res1:   cover (Count == 0 & E.MulDiv & E.RdWrite & E.Val == 32'hAAAAAAAA);
    cov_res0:   cover (Count == 0 & E.MulDiv & E.RdWrite & E.Val == 32'h55555555);
    cov_irqon:  cover (IrqOn);
  end
  always_comb if (Started & ~RstQ & rst & ~EndedQ) cov_rstfirst: cover (dbus_cyc & E.Store);   // thm_rstfirst speaks about something
