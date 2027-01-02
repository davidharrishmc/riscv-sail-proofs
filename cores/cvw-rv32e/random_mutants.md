# Planted bugs at places that a program chose: rv32e

Authors plant bugs where they already looked. Here Yosys chose the places, with its command `mutate`, as the tool `mcy` uses it.
`random_mutants.sh` asks it for 40 changes of the netlist of the core, one at a time, with the seed 20270101. The seed was written down before the first run, and no place was left out afterwards.

- **Where.** The netlist is the one that the solver step `core` reads, which is the one of Theorem 1. Only cells of the RTL of the core can be chosen, not those of models, checkers, specification and harness.
- **Not in that netlist:** the register file, which a model replaces. So no change is in it. Bugs in it are in `mutants.sh`, and its own proof inside the core catches those.
- **Clock pins** would be left out, because the proof has only one clock edge. Yosys chose none.
- **Kinds.** `inv`: the bit is inverted. `const0`, `const1`: it is stuck. `cnot0`, `cnot1`: it is inverted when another bit of the same port is 0 or 1. Some chosen pins have a constant value already, and the table says so.

Each change goes through a search from reset, and if that finds nothing, through the induction:

| Result | Meaning | Number |
|---|---|---|
| RESET | A run from reset breaks a claim of the theorem, in the step given | 25 |
| INDUCTION | The search found nothing, and the induction fails for these claims. `inv_` is a helper invariant. The induction may start in a state that no program reaches | 6 |
| PASSES | The search found nothing and the induction passes | 9 |
| ERROR | No result: a tool failed or was stopped, or the induction reached its time limit | 0 |

The search has 14 cycles and 1200 seconds. Where it was stopped by that limit, the table says in which step.
The control is the same netlist without a change. It has to pass all 14 cycles of the search, without the limit of 1200 seconds, and the induction.

**The 9 changes that pass are not explained here.** They may be harmless, or show something that the claims leave out. Nobody has looked at them yet: 7, 14, 18, 19, 20, 23, 29, 35, 36.

To repeat it, with the tools on `PATH`: `../cvw-common/fetch-rtl.sh`, then `./random_mutants.sh <output directory>`. `../cvw-common/random_mutants.sh` lists the settings. A number after the directory runs only that place.

| Number | Place | Kind | Result | Claim, or how far the search went |
|---|---|---|---|---|
| control | none | none | PASSES | the search passes all 14 cycles |
| 1 | `ieu/controller.sv:468.17-468.28`, $eq A[1], `dut.ieu.Rs2E[1]` | cnot1 by bit 3 | INDUCTION | `inv_rs2E`; the search passes all 14 cycles |
| 2 | `generic/flop/flopenrc.sv:23.18-23.26`, $mux S[0], `dut.reset` | inv | RESET | `thm_regs` in step 8 |
| 3 | `generic/flop/flopenrc.sv:25.7-26.25`, $mux B[26], on the way to `dut.ieu.dp.IFResultW` | const1 | RESET | `thm_regs` in step 11 |
| 4 | `generic/flop/flopenr.sv:22.3`, $dff Q[9], `dut.ebu.ebu.IFUInput.HADDRSave[9]` | cnot1 by bit 27 | INDUCTION | `inv_isaved`; the search passes all 14 cycles |
| 5 | `ifu/ifu.sv:364.31-364.38`, $not Y[0], on the way to `dut.ifu.pcreg.en` | const0 | RESET | `thm_pc` in step 13 |
| 6 | `generic/flop/flop.sv:22.3`, $dff D[7], `dut.lsu.LSUWriteDataM[7]` | const1 | RESET | `thm_wdata` in step 11 |
| 7 | `ieu/controller.sv:301.64-301.100`, $mux Y[0], `dut.ieu.c.unused` | inv | PASSES | the search passes all 14 cycles |
| 8 | `generic/flop/flopenrc.sv:22.3`, $dff D[4], on the way to `dut.ieu.dp.ImmExtE` | inv | RESET | `thm_xfer` in step 10 |
| 9 | `ebu/ebufsmarb.sv:64.22-64.62`, $mux Y[0], `dut.ebu.ebu.IFUSelect` | inv | RESET | `thm_instr` in step 10 |
| 10 | `generic/mux.sv:32.14-32.42`, $mux Y[1], `dut.ieu.dp.comp.b[1]` | inv | RESET | `thm_regs` in step 11 |
| 11 | `ebu/ebu.sv:100.18-100.72`, $mux Y[1], `dut.HSIZE[1]` | inv | RESET | `thm_fetch` in step 1 |
| 12 | `generic/flop/flopenl.sv:25.18-25.25`, $mux B[18], `dut.ifu.InstrRawF[18]` | inv | RESET | `thm_instr` in step 10 |
| 13 | `ieu/shifter.sv:29.17-29.39`, $and Y[0], `dut.ieu.dp.alu.sh.Sign` | inv | RESET | `thm_regs` in step 11 |
| 14 | `ieu/controller.sv:246.19-253.22`, $eq A[1], `dut.InstrD[1]` | cnot0 by bit 0 | PASSES | the search passes all 14 cycles |
| 15 | `generic/flop/flopenrc.sv:22.3`, $dff Q[16], `dut.ieu.dp.ImmExtE[16]` | const1 | RESET | `thm_xfer` in step 10 |
| 16 | `ieu/alu.sv:50.25-50.50`, $add B[8], `dut.ieu.dp.alu.CondMaskInvB[8]` | inv | RESET | `thm_xfer` in step 10 |
| 17 | `generic/flop/flopen.sv:23.13-23.20`, $mux B[9], `dut.ifu.PCNextF[9]` | cnot1 by bit 12 | INDUCTION | `inv_pcF`; the search passes all 14 cycles |
| 18 | `ieu/controller.sv:242.19-243.84`, $eq A[4], `dut.InstrD[4]` | const0 | PASSES | the search passes all 14 cycles |
| 19 | `ebu/ebufsmarb.sv:64.23-64.45`, $eq A[1], `dut.ebu.ebu.ebufsmarb.busreg.d[1]` | cnot0 by bit 0 | PASSES | the search passes all 14 cycles |
| 20 | `ifu/ifu.sv:240.22-240.57`, $or B[0], constant 0 | const0 | PASSES | the search passes all 14 cycles |
| 21 | `generic/flop/flopenrc.sv:22.3`, $dff Q[2], `dut.RdW[2]` | cnot0 by bit 0 | RESET | `thm_regs` in step 11 |
| 22 | `generic/flop/flopenr.sv:24.18-24.25`, $mux A[1], `dut.ebu.ebu.IFUInput.HADDRSave[1]` | const1 | RESET | `thm_fetch` in step 12 |
| 23 | `lsu/lsu.sv:387.22-387.60`, $mux A[9], constant 0 | const0 | PASSES | the search passes all 14 cycles |
| 24 | `generic/flop/flopenrc.sv:22.3`, $dff Q[19], `dut.ieu.dp.IFResultM[19]` | inv | RESET | `thm_regs` in step 11 |
| 25 | `ieu/controller.sv:263.19-270.22`, $eq A[5], `dut.InstrD[5]` | const1 | INDUCTION | `inv_rank`; the search passes all 14 cycles |
| 26 | `ebu/busfsm.sv:60.49-60.66`, $mux B[1], constant 1 | inv | INDUCTION | `inv_rank` `inv_together` `inv_xfers`; the search passes all 14 cycles |
| 27 | `generic/flop/flopenr.sv:23.18-23.26`, $mux A[9], on the way to `dut.ifu.FetchBuffer` | cnot0 by bit 17 | RESET | `thm_instr` in step 10 |
| 28 | `ieu/alu.sv:50.25-50.83`, $add Y[0], `dut.ieu.dp.alu.Sum[0]` | cnot1 by bit 25 | RESET | `thm_xfer` in step 10 |
| 29 | `ieu/controller.sv:305.38-305.65`, $eq A[3], `dut.InstrD[28]` | cnot1 by bit 4 | PASSES | the search passes all 14 cycles |
| 30 | `lsu/subwordread.sv:64.16-64.61`, $pmux B[150], `dut.lsu.ReadDataWordMuxM[22]` | inv | RESET | `thm_regs` in step 13 |
| 31 | `generic/mux.sv:32.27-32.41`, $mux A[17], `dut.ifu.PC1NextF[17]` | cnot0 by bit 9 | RESET | `thm_pc` in step 13 |
| 32 | `generic/mux.sv:24.14-24.25`, $mux A[30], `dut.lsu.ReadDataM[30]` | cnot1 by bit 8 | RESET | `thm_regs` in step 13 |
| 33 | `generic/flop/flopenrc.sv:22.3`, $dff Q[1], `dut.ieu.ResultSrcW[0]` | inv | RESET | `thm_regs` in step 11 |
| 34 | `generic/flop/flopenrc.sv:22.3`, $dff Q[1], `dut.ieu.dp.ImmExtE[1]` | const0 | RESET | `thm_xfer` in step 10 |
| 35 | `lsu/swbytemask.sv:34.25-34.41`, $shl Y[15], on the way to `dut.lsu.ByteMaskM` | const1 | PASSES | the search passes all 14 cycles |
| 36 | `ieu/shifter.sv:72.19-72.30`, $shr Y[32], `dut.ieu.dp.alu.sh.ZShift[32]` | cnot0 by bit 59 | PASSES | the search passes all 14 cycles |
| 37 | `generic/flop/flopenrc.sv:22.3`, $dff Q[27], `dut.Funct3E[2]` | const1 | RESET | `thm_strb` in step 11 |
| 38 | `ieu/alu.sv:91.15-91.38`, $pmux B[236], `dut.IEUAdrE[12]` | cnot1 by bit 78 | INDUCTION | `inv_resE`; the search passes all 14 cycles |
| 39 | `generic/flop/flopenl.sv:23.3`, $dff Q[6], `dut.InstrD[6]` | const0 | RESET | `thm_instr` in step 12 |
| 40 | `lsu/subwordwrite.sv:48.18-48.69`, $pmux A[8], `dut.WriteDataM[8]` | const1 | RESET | `thm_wdata` in step 11 |