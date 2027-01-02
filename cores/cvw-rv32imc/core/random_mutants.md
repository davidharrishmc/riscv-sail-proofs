# Planted bugs at places that a program chose: rv32imc

Authors plant bugs where they already looked. Here Yosys chose the places, with its command `mutate`, as the tool `mcy` uses it.
`random_mutants.sh` asks it for 60 changes of the netlist of the core, one at a time, with the seed 20270101. The seed was written down before the first run, and no place was left out afterwards.

- **Where.** The netlist is the one that the solver step `core` reads, which is the one of Theorem 1. Only cells of the RTL of the core can be chosen, not those of models, checkers, specification and harness.
- **Not in that netlist:** the blocks that models replace, which are the register file, the data memory and the two banks of the instruction memory, the multiplier and the divider. So no change is in them. Bugs in them are in `mutants.sh`, and their own proofs inside the core or in `../units` catch those. The specification has its own copy of `decompress.sv`, which was not changed.
- **Clock pins** would be left out, because the proof has only one clock edge. Yosys chose none.
- **Kinds.** `inv`: the bit is inverted. `const0`, `const1`: it is stuck. `cnot0`, `cnot1`: it is inverted when another bit of the same port is 0 or 1. Some chosen pins have a constant value already, and the table says so.

Each change goes through a search from reset, and if that finds nothing, through the induction:

| Result | Meaning | Number |
|---|---|---|
| RESET | A run from reset breaks a claim of the theorem, in the step given | 36 |
| INDUCTION | The search found nothing, and the induction fails for these claims. `inv_` is a helper invariant. The induction may start in a state that no program reaches | 5 |
| PASSES | The search found nothing and the induction passes | 19 |
| ERROR | No result: a tool failed or was stopped, or the induction reached its time limit | 0 |

The search has 11 cycles and 1200 seconds. Where it was stopped by that limit, the table says in which step.
The control is the same netlist without a change. It has to pass all 11 cycles of the search, without the limit of 1200 seconds, and the induction.

**The 19 changes that pass are not explained here.** They may be harmless, or show something that the claims leave out. Nobody has looked at them yet: 1, 3, 4, 5, 9, 10, 19, 29, 31, 34, 36, 40, 46, 47, 51, 54, 55, 59, 60.

In the first run, the places 12, 24, 26, 28, 51 and 58 gave ERROR: Yosys stopped, because it wanted a name that `mutate` had already used. The script now gives new names, and these six ran again, with the same changes. The table has their second result.

To repeat it, with the tools on `PATH`: `../../cvw-common/fetch-rtl.sh`, then `./random_mutants.sh <output directory>`. `../../cvw-common/random_mutants.sh` lists the settings. A number after the directory runs only that place.

| Number | Place | Kind | Result | Claim, or how far the search went |
|---|---|---|---|---|
| control | none | none | PASSES | the search passes all 11 cycles |
| 1 | `privileged/csrc.sv:200.17-200.61`, $mux B[31], on the way to `dut.priv.priv.csr.CSRCReadValM` | const1 | PASSES | the search stopped by its time limit in step 9 |
| 2 | `ieu/controller.sv:473.20-473.67`, $and Y[0], `dut.ieu.c.MatchDE` | const0 | RESET | `thm_muldiv` in step 7 |
| 3 | `privileged/trap.sv:106.63-106.77`, $mux A[0], on the way to `dut.priv.priv.CauseM` | cnot1 by bit 4 | PASSES | the search stopped by its time limit in step 9 |
| 4 | `privileged/csrm.sv:241.18-241.35`, $sub A[6], `dut.InstrM[26]` | cnot1 by bit 7 | PASSES | the search stopped by its time limit in step 9 |
| 5 | `privileged/trap.sv:103.63-103.77`, $mux B[1], on the way to `dut.priv.priv.CauseM` | const1 | PASSES | the search stopped by its time limit in step 9 |
| 6 | `privileged/csrc.sv:138.35-139.79`, $add Y[55], `dut.priv.priv.csr.counters.HPMCOUNTERPlusM[183]` | cnot1 by bit 54 | RESET | `thm_instret` in step 9 |
| 7 | `ifu/ifu.sv:349.22-349.76`, $or Y[0], `dut.IFUStallF` | const1 | RESET | `thm_fetchstall` in step 2 |
| 8 | `generic/flop/flopenrc.sv:22.3`, $dff Q[11], `dut.AtomicM[1]` | inv | RESET | `thm_once` in step 7 |
| 9 | `mmu/adrdec.sv:35.20-35.53`, $or B[5], constant 1 | const0 | PASSES | the search stopped by its time limit in step 9 |
| 10 | `privileged/csrm.sv:270.22-270.79`, $pmux S[8], on the way to `dut.priv.priv.csr.CSRMReadValM` | cnot0 by bit 5 | PASSES | the search stopped by its time limit in step 9 |
| 11 | `generic/flop/flopenr.sv:22.3`, $dff Q[9], `dut.priv.priv.csr.MEPC_REGW[9]` | const1 | RESET | `thm_trapcsrs` in step 3 |
| 12 | `mmu/adrdec.sv:35.18-35.54`, $reduce_and A[30], on the way to `dut.lsu.dmmu.dmmu.pmachecker.adrdecs.iromdec.Match` | inv | RESET | `thm_trap` in step 7 |
| 13 | `privileged/csrc.sv:171.7-172.30`, $mux Y[19], `dut.priv.priv.csr.CSRCReadValM[19]` | cnot1 by bit 13 | RESET | `thm_regs` in step 7 |
| 14 | `lsu/subwordwrite.sv:48.18-48.69`, $pmux Y[3], `dut.lsu.LSUWriteDataM[3]` | cnot0 by bit 26 | RESET | `thm_mem` in step 8 |
| 15 | `generic/flop/flopenrc.sv:25.18-25.26`, $mux Y[12], on the way to `dut.ifu.genblk12.InstrRawM` | const0 | RESET | `thm_trapcsrs` in step 7 |
| 16 | `generic/flop/flopenrc.sv:25.7-26.25`, $mux Y[25], on the way to `dut.ieu.dp.ImmExtE` | inv | RESET | `thm_xfer` in step 6 |
| 17 | `ieu/controller.sv:467.7-468.61`, $mux Y[0], `dut.ieu.ForwardBE[0]` | cnot0 by bit 1 | RESET | `thm_muldiv` in step 8 |
| 18 | `generic/mux.sv:24.14-24.25`, $mux B[0], `dut.lsu.dtim.dtim.ram.joint.ModelOut[0]` | cnot1 by bit 6 | RESET | `thm_regs` in step 8 |
| 19 | `ifu/decompress.sv:107.21-107.126`, $mux B[12], on the way to `dut.InstrD` | cnot1 by bit 13 | PASSES | the search stopped by its time limit in step 9 |
| 20 | `privileged/csrc.sv:128.45-128.112`, $mux Y[10], `dut.priv.priv.csr.counters.NextHPMCOUNTERM[170]` | cnot1 by bit 4 | RESET | `hpm[5].thm_hpm` in step 7 |
| 21 | `privileged/csrsr.sv:91.24-91.67`, $or Y[0], `dut.priv.priv.csr.MSTATUS_REGW[31]` | inv | RESET | `thm_regs` in step 7 |
| 22 | `privileged/privpiperegs.sv:39.47-39.54`, $not Y[0], `dut.priv.priv.ppr.faultregD.en` | const1 | INDUCTION | `inv_bubD`; the search stopped by its time limit in step 9 |
| 23 | `privileged/csrc.sv:66.28`, $mem_v2 WR_DATA[312], `dut.priv.priv.csr.counters.NextHPMCOUNTERM[152]` | const1 | RESET | `hpm[4].thm_hpm` in step 4 |
| 24 | `ifu/ifu.sv:318.57-318.67`, $not A[0], `dut.ifu.IFUFaultF` | inv | RESET | `thm_prot` in step 3 |
| 25 | `generic/mux.sv:48.35-48.49`, $mux A[9], `dut.CSRReadValW[9]` | cnot1 by bit 19 | RESET | `thm_regs` in step 7 |
| 26 | `ifu/decompress.sv:93.25-93.40`, $reduce_bool A[0], `dut.ifu.InstrRawD[2]` | inv | RESET | `thm_muldiv` in step 7 |
| 27 | `generic/flop/flopenr.sv:22.3`, $dff Q[23], `dut.PCE[23]` | cnot0 by bit 1 | RESET | `thm_pc` in step 6 |
| 28 | `hazard/hazard.sv:57.24-57.53`, $or B[0], `dut.CSRWriteFenceM` | inv | INDUCTION | `inv_pcD`; the search passes all 11 cycles |
| 29 | `privileged/csrc.sv:142.20-142.57`, $mux B[14], constant 1 | const0 | PASSES | the search stopped by its time limit in step 9 |
| 30 | `privileged/csrm.sv:148.32-148.65`, $and Y[0], `dut.priv.priv.csr.WriteMSTATUSM` | inv | RESET | `thm_csrs` in step 7 |
| 31 | `generic/flop/flopenrc.sv:25.7-26.25`, $mux A[9], `dut.InvalidateICacheM` | cnot1 by bit 4 | PASSES | the search stopped by its time limit in step 9 |
| 32 | `generic/mux.sv:24.14-24.25`, $mux Y[20], `dut.ifu.PCSpillNextF[20]` | inv | RESET | `thm_instr` in step 6 |
| 33 | `generic/mux.sv:32.14-32.42`, $mux A[2], on the way to `dut.ieu.dp.comp.a` | const1 | RESET | `thm_muldiv` in step 6 |
| 34 | `lsu/subwordread.sv:64.16-64.61`, $pmux B[118], `dut.lsu.ReadDataWordMuxM[22]` | cnot0 by bit 181 | PASSES | the search stopped by its time limit in step 9 |
| 35 | `ifu/ifu.sv:350.33-350.47`, $not Y[0], on the way to `dut.ifu.GatedStallD` | const0 | RESET | `thm_instr` in step 9 |
| 36 | `privileged/csrm.sv:231.46-231.64`, $eq A[0], `dut.InstrM[20]` | cnot0 by bit 1 | PASSES | the search stopped by its time limit in step 9 |
| 37 | `ifu/decompress.sv:146.19-146.120`, $mux B[15], on the way to `dut.InstrD` | cnot1 by bit 11 | RESET | `thm_once` in step 7 |
| 38 | `ifu/ifu.sv:349.22-349.55`, $or Y[0], on the way to `dut.IFUStallF` | const1 | RESET | `thm_fetchstall` in step 2 |
| 39 | `privileged/csrc.sv:67.28`, $mem_v2 RD_DATA[33], no named signal | cnot0 by bit 327 | RESET | `thm_regs` in step 7 |
| 40 | `generic/flop/flopenl.sv:23.3`, $dff Q[1], `dut.ebu.ebu.ebufsmarb.busreg.q[1]` | const1 | PASSES | the search stopped by its time limit in step 9 |
| 41 | `privileged/csrc.sv:127.48-127.78`, $eq A[1], `dut.InstrM[21]` | const0 | RESET | `thm_instret` in step 7 |
| 42 | `hazard/hazard.sv:76.24-76.105`, $or Y[0], `dut.StallW` | inv | INDUCTION | `inv_taken`; the search passes all 11 cycles |
| 43 | `privileged/csr.sv:291.24-291.81`, $or Y[2], `dut.priv.priv.csr.CSRReadValM[2]` | const0 | RESET | `thm_regs` in step 7 |
| 44 | `privileged/csrc.sv:154.34-154.87`, $mux Y[14], `dut.priv.priv.csr.counters.NextMHPMEVENTM[110]` | cnot1 by bit 0 | RESET | `thm_trapcsrs` in step 7 |
| 45 | `generic/flop/flopenrc.sv:22.3`, $dff Q[7], `dut.ieu.c.FenceM` | const0 | INDUCTION | `inv_ctlM`; the search stopped by its time limit in step 9 |
| 46 | `ifu/decompress.sv:107.21-107.126`, $mux S[0], on the way to `dut.InstrD` | const0 | PASSES | the search stopped by its time limit in step 9 |
| 47 | `ebu/controllerinput.sv:68.20-68.38`, $reduce_bool Y[0], `dut.ebu.ebu.IFUReq` | const0 | PASSES | the search stopped by its time limit in step 9 |
| 48 | `generic/mux.sv:40.14-40.56`, $mux Y[2], `dut.ifu.IROMInstrF[2]` | inv | RESET | `thm_instr` in step 6 |
| 49 | `privileged/csrc.sv:153.35-153.82`, $and Y[0], `dut.priv.priv.csr.counters.WriteMHPMEVENTM[1]` | const1 | RESET | `thm_trapcsrs` in step 7 |
| 50 | `ifu/ifu.sv:467.22-467.53`, $add Y[16], `dut.PCLinkE[16]` | cnot1 by bit 9 | RESET | `thm_regs` in step 9 |
| 51 | `generic/flop/flopenrc.sv:25.7-26.25`, $mux A[0], on the way to `dut.BPWrongM` | inv | PASSES | the search stopped by its time limit in step 9 |
| 52 | `privileged/csrc.sv:204.17-204.61`, $mux B[26], on the way to `dut.priv.priv.csr.CSRCReadValM` | cnot1 by bit 4 | INDUCTION | `thm_regs`; the search stopped by its time limit in step 9 |
| 53 | `generic/flop/flopenrc.sv:23.18-23.26`, $mux Y[6], on the way to `dut.ieu.dp.R1E` | const0 | RESET | `thm_trap` in step 9 |
| 54 | `ifu/decompress.sv:92.19-96.93`, $eq B[4], constant 0 | const0 | PASSES | the search stopped by its time limit in step 9 |
| 55 | `mmu/adrdec.sv:35.21-35.44`, $xnor Y[19], on the way to `dut.lsu.dmmu.dmmu.pmachecker.adrdecs.ddr4dec.Match` | inv | PASSES | the search stopped by its time limit in step 9 |
| 56 | `privileged/trap.sv:112.63-112.77`, $mux Y[2], on the way to `dut.priv.priv.CauseM` | cnot1 by bit 3 | RESET | `thm_trapcsrs` in step 7 |
| 57 | `generic/flop/flop.sv:22.3`, $dff Q[16], `dut.HWDATA[16]` | inv | RESET | `thm_wdata` in step 8 |
| 58 | `generic/flop/flopenrc.sv:25.18-25.26`, $mux A[4], `dut.ieu.dp.regf.joint.Out1[4]` | inv | RESET | `thm_muldiv` in step 6 |
| 59 | `ifu/decompress.sv:109.21-109.126`, $mux A[23], on the way to `dut.InstrD` | const1 | PASSES | the search stopped by its time limit in step 9 |
| 60 | `privileged/csrc.sv:198.70-198.104`, $mux S[0], on the way to `dut.priv.priv.csr.CSRCReadValM` | const0 | PASSES | the search stopped by its time limit in step 9 |