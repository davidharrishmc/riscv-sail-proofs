# Past bugs

**Question.** If a real bug that SERV once had were still in `f200eb2`, would the proof notice it?

**Answer.** 34 of 39 caught from reset, 4 by the induction only, 1 harmful one missed. The miss: an access to `misa` also changes `mstatus` (R39). The statement ended at an instruction for `misa`, until the next reset, so the proof said nothing about it.
**This is the result of the test, with the proof of commit `c4609dc`.** The proof was changed since, also because of this result. So a run with the present files is no longer a blind test for what was changed: 37 are caught from reset, 35 by a random program and 2 by the program for the bug (R02 and R27). R26 and R30 are still shown by the induction only, and none is missed. `results.tsv` and the tables below are those of the test.
For the other 38 the proof fails, and it passes on the unchanged RTL.

| Result | Rows | Which |
|---|---|---|
| missed | 1 | R39 |
| caught from reset by a random program: a claim of the theorem fails, and the induction fails | 30 | one of them, R28, through a side effect: the bug is harmless in this version |
| caught from reset only by a program that was written for this bug | 4 | R02 R07 R22 R27 |
| only the induction fails | 4 | R13 R15, which do harm; R30, which does harm only from an unusual power-up state; R26, which is harmless |
| timeout, or no answer | 0 | |

"Passes on the unchanged RTL" holds for a statement that leaves out the [ten known errors](#the-ten-known-errors) of this RTL.

## The miss

**R39, `misa_mstatus`** (fixed by [40d34d2](https://github.com/olofk/serv/commit/40d34d2), 2024-08-22). With the old decoder, an instruction for `misa` is also one for `mstatus`. In the simulation a program writes 8 to `misa` and then reads `mstatus`:

| | `mstatus` |
|---|---|
| unchanged RTL | 0x1800, in 4 of 4 runs |
| with the old error | 0x1808, in 4 of 4 runs: interrupts are now enabled |

At the time of the test, the README of the proof said that CSRs other than `mstatus`, `mie`, `mtvec`, `mscratch`, `mepc`, `mcause` and `mtval` were not covered. So this was a gap of the statement, and it was predicted.

**After the test** the statement was widened. It now says what SERV does at an instruction for `misa` or any other CSR that it does not have, and goes on after it. With this old error `thm_csrs` now fails in a random program from reset, and the induction fails. The author of the proof knew this bug by then, so this does not count as caught in the test.

## The four that only the induction showed

A failed induction does not show that a program goes wrong. So these four do not count as caught.

- **R13, `reset_jump`, and R15, `reset_rf_ready`, do harm.** Both are registers that a reset does not clear, and both show only if the reset comes in certain cycles. `sim/sim.py` has wrong runs for them: a reset in 32 of 459 cycles, and in 18 of 391.
  The programs of `run.sh` have a reset about once in 1,024 cycles, which was not enough to meet such a cycle.
  In a [later search](#later-search) with more resets, a claim of the theorem fails for both.
  Whether a random program meets such a cycle is a matter of chance.
- **R30, `bufreg_early`, does harm only from an unusual power-up state; otherwise it is harmless.** The shift register moves too early, but normally the first stage loads it again. Only `inv_qcy` fails, which describes that register, and the program of `sim.py` gave no wrong result.
  - *Harm.* After the test a solver found a run from power-up in which `thm_reg` fails: one cycle of reset, and then `srli x5, x0, 0` gives 1. At power-up it needs the carry bit `c_r` at 1, a right shift in the decoder, and a register memory that gives ones while it is not read. The statement allows any state at power-up, so this run is inside it. [only_induction.py](only_induction.py) simulates it: `thm_reg` fails. With the carry bit at 0 nothing fails, and nothing does on the unchanged RTL.
  - *Otherwise harmless.* The same script proves it, with one more invariant, and with the assumption that `c_r` is 0 in reset while `opcode[2]` is 1. Without either of the two the induction fails.
- **R26, `reset_misalign`, is harmless.** The flag that reset leaves at 1 is cleared by the next fetch, before anything uses it. A reset in each of 673 cycles gave no difference. Only `inv_msync` fails, a helper that says the flag is 0 after reset.
  After the test this was proved: the whole theorem holds for the patched RTL, by the first cycle and the induction. `only_induction.py` does it. Two helpers differ from the proof of the unchanged RTL. `inv_msync` says nothing before the first instruction. And if a stale flag and a stale MRET are both there in reset, the core starts with MIE = 0, so the machine of the proof starts with that value too. Any value of MIE is allowed after reset, so no claim is weaker. An earlier version of this page had only an argument for that case.

So for each of the four there is now a simulation of the harm or a proof that it is harmless, and for R30 both. What was shown after the test for R30 and R26 is in `only_induction.py`, and not part of `run.sh` or of the complete run. `results.tsv` keeps the remarks of the test, which call both harmless.

**R28, `reset_irq`, counts as caught but is harmless too.** `thm_csrs` fails because the machine of the proof starts with a value of `mcause` that assumes the flag is 0. After a reset `mcause` may have any value here. A reset in each of 783 cycles gave no difference.

## Predictions

They were written down before the first run of a past bug.

| | Predicted | Result |
|---|---|---|
| caught from reset | 36 | 34 |
| only the induction | 2 | 4 |
| missed | 1 | 1 |

- **Two predictions were wrong: R13 and R15.** "Caught from reset" was predicted, and only the induction showed them.
- **For nine more the first claim that failed was not the predicted one:** R03, R04, R07, R08, R14, R21, R22, R27 and R29. In four of them `thm_wdata` or `thm_adr` saw the wrong value on the data bus first, and in two `thm_mdurule` saw it at the MDU. The table at the end has the claim for each row.
- Whether a random program would be enough was not predicted.

## How it was done

1. **Find.** All 253 commits to `rtl/` of [SERV](https://github.com/olofk/serv) up to `f200eb2`, and all 12 of the [MDU](https://github.com/zeeshanrafique23/mdu) up to `8016099`. The issues and pull requests of SERV were read too.
2. **Classify.** Each commit that corrects something has a row in [bugs.tsv](bugs.tsv), or more than one if it corrects several things. Commits that were judged to be features, optimizations or cleaning have no row.
3. **Put back.** Each bug is a small patch in [patches](patches). 18 take back the real fix, and 21 are written by hand, because the code around them had changed. The last column of `bugs.tsv` says how a patch differs from the old core.
4. **Simulate.** [sim/sim.py](sim/sim.py) runs a small program for each bug. The unchanged RTL was right in all runs. 36 patches gave a wrong result, and R26, R28 and R30 gave none.
5. **Freeze.** List, patches, predictions and scripts were fixed with checksums on 2027-01-01, before the first run. `bugs.tsv` has sha256 `b685c0cdcef4e0ee3580cfd0b8c10a51f0aa7b3c64ca4ead14b454ab4f320f26`.
6. **Run.** [run.sh](run.sh), with the proof of commit `c4609dc`: first the unchanged RTL, then the 39. [results.tsv](results.tsv) has all results.

**Each run has three parts.** The random programs of `../planted-bugs/run.py` run with the theorem beside them, from reset. If nothing fails, the program of `sim.py` for this bug runs in a loop, with interrupts and resets at any time. Then comes the induction of `../proof/core`.
The unchanged RTL ran all four random runs and all 39 programs without a failure, and its induction passed.
Only the core proof ran in this test. The comparison with Sail does not read the RTL of the core, and the unit proof of the MDU was not needed.

**Two scripts changed after the freeze.** List, patches, predictions and bench did not.
- `search.py` gives the model of the MDU a fixed result, because the bench of the proof has asked for one since `c4609dc`. This is the same change as in `../planted-bugs/run.py`, and it is the same for the unchanged RTL.
- `run.sh` has separate names for the two kinds of catch and for a missing answer. The rule for what counts as caught is the same.

## What was left out

| Class | Rows | |
|---|---|---|
| `RUN` | 39 | tried, from 24 commits |
| `LINT` | 26 | declarations, widths, names or comments for a tool |
| `CONFIG` | 10 | not in the configuration of the proof: 3 on jumps to misaligned addresses, 2 without CSRs, 2 in the debug module, 1 with a wider register memory, 1 without compressed instructions, 1 with `W = 4` |
| `FILES` | 8 | not in the files the proof reads, or only at the port for riscv-formal |
| `GONE` | 4 | the code no longer exists |
| `NOEFFECT` | 4 | no wrong result before the fix |

The MDU has no row in `RUN`: none of its commits corrects a wrong result. So this test says nothing about the unit proof of the MDU.

## The ten known errors

None of the 39 is one of the ten known errors of this RTL. Those were never fixed, so they cannot be in a list of fixed bugs. The statement leaves them out:

| | Known error | Reported |
|---|---|---|
| 1 | MRET to a halfword address runs the instruction before it again | [175](https://github.com/olofk/serv/issues/175), fix proposed in [184](https://github.com/olofk/serv/pull/184) |
| 2 | An interrupt on MRET, on a CSR instruction for `mepc` or `mtval`, or on some illegal instructions, jumps to a wrong address | [189](https://github.com/olofk/serv/issues/189) |
| 3 | An interrupt on a CSR instruction for `mstatus`, or for some CSRs that do not exist, leaves interrupts off after the handler | [188](https://github.com/olofk/serv/issues/188) |
| 4 | An interrupt on ECALL gives a wrong `mcause` | [179](https://github.com/olofk/serv/issues/179), fix proposed in [180](https://github.com/olofk/serv/pull/180) |
| 5 | `mie` reads as 0, and CSRRS and CSRRC on it lose MTIE | [173](https://github.com/olofk/serv/issues/173), fix proposed in [174](https://github.com/olofk/serv/pull/174) |
| 6 | A reset in the cycle in which a division finishes, or `div_ready` at 1 after power-up, breaks the first instruction or stops the core | not reported |
| 7 | FENCE and FENCE.I read the data bus, and FENCE.I can trap | [187](https://github.com/olofk/serv/issues/187) |
| 8 | Smaller differences in CSRs | not reported |
| 9 | A CSR write loses two bits if the instruction memory answers in the cycle of the request | [186](https://github.com/olofk/serv/issues/186) |
| 10 | An interrupted instruction that writes `mie` still takes effect | [190](https://github.com/olofk/serv/issues/190) |

**One is connected with a past bug.** The commit that fixed R37, [f68a088](https://github.com/olofk/serv/commit/f68a088), brought known error 1: it clears bit 1 of the target for traps, and for MRET too.

## Later search

This was chosen after the results above were known, so it does not count there. [later.py](later.py) runs the program for a bug again, with a reset about once in 64 cycles.

| Row | Changed RTL | Unchanged RTL |
|---|---|---|
| R13 | `thm_pc` fails after 17 instructions | nothing fails |
| R15 | `thm_iadr` fails after 17 instructions | nothing fails |
| R26 | nothing fails | nothing fails |
| R30 | nothing fails | nothing fails |

So the theorem does see R13 and R15. What was too weak is the search from reset in `run.sh`, and the programs of `../planted-bugs/run.py` had the same weakness: they rarely reset the core in an unlucky cycle.

## Since the test

After this result the programs of `../planted-bugs/run.py` got two runs with a reset about once in 64 cycles, and more kinds of instructions. This came from R13 and R15, so the test is no longer blind for these two.
The scripts here use the present programs and bench, and so does `run.sh`. It compares its results with `results.tsv`, which stays the result of the test, and says if one is better now. Run again with the present files:

| Row | In the test | Now |
|---|---|---|
| R13 `reset_jump` | only the induction | a random program: `thm_pc`, in run 4 |
| R15 `reset_rf_ready` | only the induction | a random program: `thm_iadr`, in run 2 |
| R01, R07, R39, and the unchanged RTL | random, directed, missed, passes | the same as in the test |

The other 34 rows were not run again.
`later.py` was run again for R13 and R15, with the results above. It uses the resets of the old bench. With slightly other resets the same program did not show R13 in 300 instructions, so whether a random program meets such a cycle is still a matter of chance.

## Limits

- **How blind was it?** One AI agent chose the bugs and made the patches, and another had written the proof. The author did not get the list before the results were final. The predictions are not blind: whoever made them had read the claims of the proof and the list of planted errors.
- **Three patches are also planted errors of `../planted-bugs`:** R05, R10 and R37. That the proof catches them was known before.
- **Author and tester are the same AI model.** No person outside has checked the list or the classes.
- **The patches are not the old RTL.** Each one puts an old error into the code of today. R31 goes further than the old error: the mistake of 2021 itself is R30.
- **R36 is caught for one half of its bug.** The run fails because the interrupt line is looked at too early, before `mepc` is wrong.
- **R33 is allowed by the ISA manual.** `mtval` may be 0 after EBREAK. Sail was configured to write the address.
- **The search from reset is simulation.** A search by a solver did not get far enough: after 10 minutes it was at cycle 39, which is about one instruction. That a program finds nothing is not a proof.
- **The programs for the single bugs were written by someone who knew the bug.** A catch by them shows that the theorem notices the bug when it happens, and not that somebody would have found it.
- **Only known and fixed bugs are here.** Open issues of SERV are not counted.

## Running it

Install the tools and fetch the RTL first, as [the README of the proof](../README.md) says.

```bash
./run.sh ~/past load_lane          # one bug
./run.sh ~/past                    # the unchanged RTL and all 39, one after the other
./later.py ~/past-later            # the later search
./only_induction.py ~/past-only    # what R26 and R30 do
sim/sim.py ~/past-sim              # the simulations
```

The 39 bugs took 43 minutes, with one process at a time on a busy Mac (Apple M4 Pro). The unchanged RTL took 37 minutes, most of it for the 39 programs. The largest process used 2.0 GB.

## All rows

| Row | Fixed | Bug | Patch | Result | What fails |
|---|---|---|---|---|---|
| R01 | 2018-10-30, [96b1906](https://github.com/olofk/serv/commit/96b1906) | A byte or halfword load takes its byte from the word by address bits 3:2, not 1:0 | `load_lane` | random | `thm_reg`, in run 1 |
| R02 | 2018-11-01, [c90920d](https://github.com/olofk/serv/commit/c90920d) | A signed comparison takes the sign of the difference, which is wrong after an overflow | `blt_overflow` | directed | `thm_pc` |
| R03 | 2018-11-01, [8409aa4](https://github.com/olofk/serv/commit/8409aa4) | LB gives zeros above the byte, and LBU copies of its sign | `load_sign` | random | `thm_csrfile`, in run 2 |
| R04 | 2018-11-01, [8409aa4](https://github.com/olofk/serv/commit/8409aa4) | The sign of a load follows the bits above the byte, and does not stay that of the byte | `load_signbit` | random | `thm_csrfile`, in run 2 |
| R05 | 2018-11-14, [a92c933](https://github.com/olofk/serv/commit/a92c933) | JALR does not clear bit 0 of the target | `jalr_bit0` | random | `thm_pc`, in run 2 |
| R06 | 2018-11-15, [34fc93b](https://github.com/olofk/serv/commit/34fc93b) | A trap jumps to an odd address if bit 0 of mtvec is 1 | `tvec_bit0` | random | `thm_pc`, in run 2 |
| R07 | 2018-11-15, [0036756](https://github.com/olofk/serv/commit/0036756) | CSRRW with rs1 = x0 and CSRRWI with 0 do not write the CSR | `csrrw_x0` | directed | `thm_wdata` |
| R08 | 2018-11-18, [7666ac4](https://github.com/olofk/serv/commit/7666ac4) | A reset does not set the upper bits of the bit counter to 0 | `reset_cnt` | random | `thm_mdurule`, in run 0 |
| R09 | 2018-11-26, [cd98319](https://github.com/olofk/serv/commit/cd98319) | The timer interrupt is taken although it is not enabled | `irq_disabled` | random | `thm_int`, in run 0 |
| R10 | 2018-11-26, [cd98319](https://github.com/olofk/serv/commit/cd98319) | mcause bit 31 is not set for an interrupt | `irq_cause31` | random | `thm_csrs`, in run 1 |
| R11 | 2018-11-26, [cd98319](https://github.com/olofk/serv/commit/cd98319) | mstatus reads 0 in bit 3 (MIE) | `mstatus_mie_read` | random | `thm_reg`, in run 3 |
| R12 | 2018-12-11, [09bb050](https://github.com/olofk/serv/commit/09bb050) | The data address has bits 1:0 of the byte address, which the bus wants as 0 | `dbus_adr_low` | random | `thm_adr`, in run 1 |
| R13 | 2018-12-11, [09bb050](https://github.com/olofk/serv/commit/09bb050) | A reset does not clear the flag of a taken jump, so the first instruction can jump | `reset_jump` | induction | `inv_jump`, in the induction only |
| R14 | 2018-12-11, [09bb050](https://github.com/olofk/serv/commit/09bb050) | A reset does not clear the flag of the second stage: a data request goes on, and the first instruction skips its first stage | `reset_stage` | random | `thm_mdurule`, in run 0 |
| R15 | 2018-12-11, [09bb050](https://github.com/olofk/serv/commit/09bb050) | A reset does not stop a read of the registers that has begun, so the core counts without an instruction | `reset_rf_ready` | induction | `inv_rreq`, in the induction only |
| R16 | 2018-12-11, [09bb050](https://github.com/olofk/serv/commit/09bb050) | A later reset does not set the PC to the reset address | `reset_pc` | random | `thm_pc`, in run 0 |
| R17 | 2018-12-13, [4a224fc](https://github.com/olofk/serv/commit/4a224fc) | The flag of a taken jump stays, so that the next instruction jumps too | `jump_sticky` | random | `thm_pc`, in run 0 |
| R18 | 2018-12-13, [4a224fc](https://github.com/olofk/serv/commit/4a224fc) | mtval is 0 after a misaligned load or store | `misalign_tval` | random | `thm_csrfile`, in run 1 |
| R19 | 2019-01-10, [813f9f4](https://github.com/olofk/serv/commit/813f9f4) | MRET is also taken as an ECALL, and traps | `mret_trap` | random | `thm_pc`, in run 1 |
| R20 | 2019-11-17, [40000cb](https://github.com/olofk/serv/commit/40000cb) | An interrupt that comes while interrupts are disabled is lost: only a rising edge of the line counts | `irq_line_edge` | random | `thm_int`, in run 1 |
| R21 | 2019-11-17, [40000cb](https://github.com/olofk/serv/commit/40000cb) | A trap does not clear MIE, and MRET does not restore it | `trap_keeps_mie` | random | `thm_int`, in run 1 |
| R22 | 2019-11-17, [40000cb](https://github.com/olofk/serv/commit/40000cb) | mcause says interrupt for an exception if the line rises during it | `cause_from_line` | directed | `thm_wdata` |
| R23 | 2019-11-17, [40000cb](https://github.com/olofk/serv/commit/40000cb) | The trap signal is active only while the bits are counted, so that the last bits of mepc and mtval go to another register | `trap_in_count` | random | `thm_csrfile`, in run 1 |
| R24 | 2019-10-30, [fc348f3](https://github.com/olofk/serv/commit/fc348f3) | The write enables of the registers are not delayed like the data, so that the last bits are lost | `wen_undelayed` | random | `thm_reg`, in run 0 |
| R25 | 2020-11-10, [90ce4ff](https://github.com/olofk/serv/commit/90ce4ff) | A reset does not stop the bit counter | `reset_count` | random | `thm_done`, in run 0 |
| R26 | 2020-11-10, [90ce4ff](https://github.com/olofk/serv/commit/90ce4ff) | A reset does not clear the flag for the trap of a misaligned access | `reset_misalign` | induction | `inv_msync`, in the induction only |
| R27 | 2021-08-26, [621baef](https://github.com/olofk/serv/commit/621baef) | x0 reads what its place in the memory of the registers holds | `x0_read` | directed | `thm_wdata` |
| R28 | 2021-08-26, [d2a4243](https://github.com/olofk/serv/commit/d2a4243) | A reset does not clear the flag of a taken interrupt | `reset_irq` | random | `thm_csrs`, in run 2 |
| R29 | 2021-08-26, [b10a871](https://github.com/olofk/serv/commit/b10a871) | The sign of an immediate is lost if the instruction before was CSRRWI, CSRRSI or CSRRCI, and that of these instructions is wrong | `imm_sign` | random | `thm_adr`, in run 2 |
| R30 | 2021-08-27, [2989051](https://github.com/olofk/serv/commit/2989051) | The shift register is enabled between the decoding of a shift and its first stage | `bufreg_early` | induction | `inv_qcy`, in the induction only |
| R31 | 2021-08-27, [2989051](https://github.com/olofk/serv/commit/2989051) | The same with today's decoder, which also says shift for other instructions: the enable without the new term | `bufreg_ungated` | random | `thm_reg`, in run 0 |
| R32 | 2022-02-09, [2bb988b](https://github.com/olofk/serv/commit/2bb988b) | A reset does not clear mie.MTIE | `reset_mtie` | random | `thm_int`, in run 1 |
| R33 | 2022-03-23, [2655861](https://github.com/olofk/serv/commit/2655861) | mtval is 0 after EBREAK, and not its address | `ebreak_tval` | random | `thm_csrfile`, in run 1 |
| R34 | 2022-03-23, [2655861](https://github.com/olofk/serv/commit/2655861) | mtval after ECALL has bits of an older address or operand | `ecall_tval` | random | `thm_csrfile`, in run 1 |
| R35 | 2023-10-29, [c7fc572](https://github.com/olofk/serv/commit/c7fc572) | The trap of a misaligned access ends too early: the last bits of mepc and mtval go to another register | `misalign_release` | random | `thm_csrfile`, in run 1 |
| R36 | 2023-10-29, [c7fc572](https://github.com/olofk/serv/commit/c7fc572) | The same for an interrupt, and the line is looked at when an instruction ends and not when the next one is fetched | `irq_release` | random | `thm_int`, in run 1 |
| R37 | 2024-02-22, [f68a088](https://github.com/olofk/serv/commit/f68a088) | A trap jumps to a halfword address if bit 1 of mtvec is 1 | `tvec_bit1` | random | `thm_pc`, in run 3 |
| R38 | 2024-08-22, [1fc6e7d](https://github.com/olofk/serv/commit/1fc6e7d) | mstatus.MPP reads 0 (user mode), and not 3 | `mpp_zero` | random | `thm_reg`, in run 1 |
| R39 | 2024-08-22, [40d34d2](https://github.com/olofk/serv/commit/40d34d2) | An access to misa is also one to mstatus | `misa_mstatus` | missed | nothing |
