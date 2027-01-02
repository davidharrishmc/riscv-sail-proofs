// Purpose: Run cve2_spec and cve2_priv alone on the programs of samples.py, and compare every step with the unmodified Sail simulator
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Origin: cv32e40p-v1/proof/sail/samples_tb.sv, adapted to cve2

// A test, not a proof.  The state is kept here, so an error in a CSR shows when the program reads it.
// Usage: simulation +file=<output of samples.py>
module samples_tb import cve2_priv_pkg::*; ();
  // one step: 1 for an interrupt; the instruction, its PC, mip, the value of a counter if it reads one, the two words that a load reads,
  // the register that Sail writes and its value, whether it loads, the address of the first word, the bytes that it stores, which words the
  // bus refuses, whether it traps (2: in the fetch), and mtval
  logic              TakeInt, ExpLoad;
  logic [1:0]        Err, ExpTrap;
  logic [31:0]       ExpTval;
  logic [31:0]       Raw, ExpPC, IP, Count, Word0, Word1, ExpRd, ExpVal, ExpAdr;
  logic [7:0]        ExpStrb;
  logic [63:0]       ExpData, Mask;

  csrs_t             S, Counted, N, E;
  logic [31:0]       PC, NextPC, ExecNextPC, X[32], Instr, Rs1Val, Rs2Val, RdVal, MemAdr, CsrVal, CsrNew, MulDivRes, Val;
  logic              Compressed, Illegal, Sys, Csr, Fence, FenceI, Jump, Branch, Taken, RdWrite, Load, Store, MulDiv, Cross;
  logic              Trap, InstrTrap, EarlyTrap, Mret, IntEnabled, Wfi, CsrWrite, WritesReg, CauseLegal, Done;
  logic              FetchErr, FetchErr2, Fault, AccErr, Out0, Out1;
  logic [31:0]       AccAdr, PC2;
  logic [7:0]        Written;
  logic [4:0]        Rd;
  logic [5:0]        IntCode;
  logic [2:0]        MulDivOp;
  logic [7:0]        Strb;
  logic [63:0]       StoreData;

  assign Rs1Val = X[Instr[19:15]];
  assign Rs2Val = X[Instr[24:20]];
  cve2_spec spec(.*, .NextPC(ExecNextPC));
  mdu_result #(32) result(.F(MulDivOp), .A(Rs1Val), .B(Rs2Val), .Result(MulDivRes));
  cve2_priv priv(.*, .S(Counted), .HpmVal(Count), .HartId('0));
  // Sail's map in sail.json ends the executable memory at 0x02000000; the rest is as in fetch_equiv.sv and access_equiv.sv
  assign PC2       = PC + 32'd2;
  assign {Out0, Out1} = {PC[31:25] != 0, PC2[31:25] != 0};
  assign FetchErr2 = ~Out0 & Out1 & PC[1] & ~Compressed;
  assign FetchErr  = Out0 | FetchErr2;
  cve2_fault fault(.Err0(Err[0]), .Err1(Err[1]), .Cross, .MemAdr, .AccErr(Fault), .AccAdr);
  assign AccErr    = Fault & (Load | Store) & ~Illegal;
  assign Written   = ~Store | EarlyTrap | (AccErr & Err[0]) ? 8'b0 : AccErr ? {4'b0, Strb[3:0]} : Strb;

  // the choices of step_equiv.sv, where Sail continues from another legal result
  assign CauseLegal = CsrNew[31] ? CsrNew[30:0] inside {1, 3, 5, 7, 9, 11} : CsrNew[30:0] inside {[0:9], 11, 12, 13, 15};
  always_comb begin
    Counted = S;
    Counted.Cycle = {2{Count}};
    E = N;
    if (CsrWrite & Instr[31:20] == 12'h342 & ~CauseLegal) {E.CauseInt, E.CauseCode} = {S.CauseInt, S.CauseCode};
    E.IE[31:16] = '0;                                        // Sail has no interrupts for platform use
  end
  assign WritesReg = ~Trap & RdWrite;
  assign Val = ~Csr ? RdVal : Instr[31:20] == 12'h320 ? CsrVal & 32'h00001FFF : CsrVal;      // the other bits of mcountinhibit are 0 in Sail
  for (genvar b = 0; b < 8; b++) assign Mask[8*b+:8] = {8{ExpStrb[b]}};

  int    file, steps, programs, errors;
  string name, kind;
  task automatic check(input logic Same, input string what);
    if (~Same) begin
      errors++;
      if (errors <= 20) $display("ERROR step %0d of program %0d, PC %h, word %h: %s", steps, programs, PC, Raw, what);
    end
  endtask

  initial begin
    if (!$value$plusargs("file=%s", name)) $fatal(1, "no +file");
    file = $fopen(name, "r");
    if (file == 0) $fatal(1, "cannot read %s", name);
    Done = 1'b0;
    while (~Done) begin
      if ($fscanf(file, " %s", kind) != 1) $fatal(1, "the file has no end mark");
      if (kind == "E") Done = 1'b1;
      else if (kind == "P") begin
        if ($fscanf(file, " %h", PC) != 1) $fatal(1, "bad line");
        S = '0;
        for (int i = 0; i < 32; i++) X[i] = '0;
        programs++;
      end else begin
        if ($fscanf(file, " %h %h %h %h %h %h %h %h %h %h %h %h %h %h %h %h", TakeInt, Raw, ExpPC, IP, Count, Word0, Word1, ExpRd, ExpVal, ExpLoad, ExpAdr, ExpStrb, ExpData, Err, ExpTrap, ExpTval) != 16) $fatal(1, "bad line");
        #1;
        steps++;
        check(TakeInt == IntEnabled, "interrupt");
        if (~TakeInt) begin
          check(ExpTrap[1] == FetchErr, "fetch fault");
          check(ExpTrap[1] | PC == ExpPC, "PC");
          check((ExpTrap != 0) == Trap, "trap");
          check(~Trap | N.Tval == ExpTval, "mtval");
          check((WritesReg ? {27'b0, Rd} : 32'b0) == ExpRd & (~WritesReg | Val == ExpVal), "register");
          check((Load & ~Trap) == ExpLoad & Written == ExpStrb, "load or store");
          if (ExpLoad | ExpStrb != 0) check({MemAdr[31:2], 2'b00} == ExpAdr, "address");
          if (ExpStrb != 0) check(((StoreData ^ ExpData) & Mask) == 0, "store data");
          if (WritesReg) X[Rd] = Val;
        end
        S = E;
        PC = NextPC;
        #1;
      end
    end
    if (errors == 0 & steps > 0) $display("samples_tb: PASSED, %0d steps of %0d programs", steps, programs);
    else $display("samples_tb: FAILED, %0d errors in %0d steps", errors, steps);
    $finish;
  end
endmodule
