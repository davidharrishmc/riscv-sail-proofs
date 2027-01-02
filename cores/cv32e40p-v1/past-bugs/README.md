# Past bugs

**Question.** If a real bug that this core once had were still in v1.0.0, would the proof notice it?

**Answer.** We could put 47 past bugs back into v1.0.0. The proof fails for all 47, and passes on the unchanged RTL each time.
For 44 of them a failing run or a simulation shows the reported wrong behavior. For the other 3 the proof fails for another reason (R42, R25, R41, see below).

**What could not be tried.** The best known interrupt bug of this core, issues 449 and 160, is not among the 47: an interrupt that is withdrawn again makes the core lose an instruction.
The interrupt logic was redesigned before v1.0.0, so the old error has no place in it. This test does not say how the proof would have handled it.

## How it was done

1. **Find.** The list has every issue of [openhwfoundation/cv32e40p](https://github.com/openhwfoundation/cv32e40p) that reports wrong behavior of the RTL and was fixed before v1.0.0, and every commit to `rtl/` from 2020-01-01 to v1.0.0 that corrects wrong behavior. Each distinct bug has one row in [bugs.tsv](bugs.tsv).
2. **Classify.** Each row was put into a class, with a reason, before any run.
3. **Put back.** Each bug that fits is a small patch to the RTL of v1.0.0, in [patches](patches). 39 reverse the real fix, and 8 are rewritten by hand, because the code around them had changed.
4. **Predict.** For each patch it was written down whether and how the proof would notice it.
5. **Freeze.** List, patches, predictions and the proof were fixed with checksums on 2026-12-30, before the first run. The proof files are those of commit `4a1bcb8` of this repository, apart from comments.
6. **Run.** `../proof/patch.sh` ran on each patch, with the unchanged RTL as a control. [results.tsv](results.tsv) has all 47 results.

An AI (Claude) did all of this. It was another instance than the one that wrote the proof, and it was told what to do by a third one. "How blind was it?" below has the limits.

## Results

| Class | Rows | |
|---|---|---|
| found | 136 | |
| `OUT` | 70 | needs something that the statement leaves out: 24 debug, 12 PULP or cluster, 11 hardware loops, 8 FPU, 15 others |
| `NOEFFECT` | 12 | no wrong result: speed, lint, a timing path |
| `NOFIT` | 7 | the code was rewritten, so the old error has no place in v1.0.0 |
| `RUN` | 47 | tried |

| Result of the 47 | Rows | Which |
|---|---|---|
| caught from reset: a claim fails in a run from reset, and that run shows the reported behavior | 35 | |
| caught by the induction only: the proof fails, and the search found no failing run within its limits | 9 | R14 R21 R22 R23 R24 R26 R36 R43 R44 |
| caught from reset through a side effect, not for the reported reason | 1 | R42 |
| the proof fails from reset, but the core is right in that run | 2 | R25 R41 |
| missed, or no answer | 0 | |

| Subject | Rows | From reset | Induction | Side effect | Inner timing only |
|---|---|---|---|---|---|
| decoding | 18 | 18 | 0 | 0 | 0 |
| CSRs | 17 | 11 | 4 | 0 | 2 |
| pipeline | 6 | 4 | 1 | 1 | 0 |
| interrupts | 4 | 0 | 4 | 0 | 0 |
| bus | 2 | 2 | 0 | 0 | 0 |

The 18 decoding bugs are the easy part: a single instruction shows each of them. The other 29 rows say more about the proof.

**Predictions.** "Caught" was predicted for all 47. As no miss was predicted, that is a weak test. Whether from reset or by induction was right for 41 and wrong for 6 (R14, R25, R26, R41, R43, R44).

### The nine that only the induction shows

A failed induction does not show a wrong program. So these were also simulated: a program ran 40 times on each changed core, with 8 seeds and 5 bus latencies, and its stores were compared with those of the unchanged core.

| Row | What fails in the proof | Simulation of the changed core |
|---|---|---|
| R14 | `inv_pcF` | an interrupt goes to 0x21c and not to 0x11c: 40 of 40 runs |
| R21 | `inv_illq` | wrong traps: 40 of 40 |
| R22 | `inv_status` | wrong `mepc`: 30 of 40 |
| R23 | `inv_status` | wrong `mcause`: 32 of 40 |
| R24 | `inv_status` | the handler at the old `mtvec` runs: 40 of 40 |
| R26 | `thm_nowint` | an interrupt is taken although `mie` is 0: 40 of 40 |
| R36 | `inv_rank` | hangs: 40 of 40 |
| R43 | `thm_status` | the handler reads `mstatus` 0x1888 and not 0x1880: 40 of 40 |
| R44 | `thm_nowint` | hangs: 40 of 40 |

### The three that are not what they seem

- **R42, issue 325:** the flush of a system instruction starts too early. The failing run shows that MRET does not count in `minstret`. The old RTL did that too, but the issue reports something else: `mepc` and `mstatus` change too early for the tracer.
  `later/flush_trap_early.patch` has only the reported effect. With it an invariant fails (`inv_flushex`), but no claim failed in searches from reset, and 40 simulations show no difference.
- **R25, issue 429:** accesses to the counters do not flush the pipeline. In the failing run a read of `mhpmcounter3` returns the value that the instruction before it wrote. That is right. The statement expects the old value,
  because it takes this counter from the core and assumes that no write is still on its way.
- **R41, issue 256:** the CSRs of a trap are written too early. In the failing run the first instruction is illegal and traps with the right cause and address, but one state of the controller earlier than `thm_trap` expects.

**R25 and R41 show a weakness of the proof:** two of its claims, `thm_exres` and `thm_trap`, depend on the inner timing of v1.0.0. So a failure from reset does not prove that a change is wrong. Somebody has to read the failing run.

## Later additions

These runs were chosen after the results above were known, so they do not count there.

**With the first instructions fixed**, 8 of the 9 rows that only the induction showed also fail a claim in a run from reset. The fixed instructions switch interrupts on; for R21 to R24 a load follows, and for R21 then an illegal instruction. Everything after them is free, and so are the interrupts.
The first search had not found these, because it did not get deep enough in its time: an interrupt cannot come before step 10.

| Row | Claim | Step | Time | The failing run |
|---|---|---|---|---|
| R14 | `thm_pc` | 12 | 48 s | the core arrives at 0xfffffe0c and not at 0xffffff0c |
| R26 | `thm_trap`, `thm_ack` | 11 | 40 s | an interrupt is taken right after CSRRCI cleared `mie` |
| R44 | `thm_nowint` | 10 | 31 s | JAL issues although an enabled interrupt waits |
| R43 | `thm_status` | 11 | 50 s | `MIE` stays 1 after C.EBREAK |
| R22 | `thm_trapcsrs` | 13 | 51 s | `mepc` of the interrupt is overwritten by the CSRRWI before it |
| R23 | `thm_trapcsrs` | 13 | 60 s | the same with `mcause` |
| R24 | `thm_pc` | 14 | 223 s | the core uses the mode of `mtvec` from before the CSRRWI |
| R21 | `thm_trap` | 15 | 179 s | a legal FENCE is handled as illegal |

The unchanged RTL passed each of these searches to the step at which the bug fails, or further. For R22, R23 and R24 it passed up to step 14, and then reached the time limit.
R36 is a hang. The claim on progress allows 220 cycles, which such a search cannot reach.

**A second run** of all 47 on macOS with Apple silicon, from 2026-12-31 to 2027-01-01 with the files of commit `ebc27d7`, caught all 47 again, and every control passed: 39 fail from reset and 8 by the induction only, instead of 38 and 9.
The difference is R43, where the first search now found a run from reset: `thm_status` fails at step 11, as in the table above. Two others failed with other claims: R26 with `thm_ack` and `thm_trap` (induction), and R38 with `thm_wdata` at step 8.
For R03, R04, R05, R07 and R09 the solver named only one of the two claims in the table below.

**Smaller patches for R42 and R25** are in [later](later). With `flush_counters_not3.patch`, which leaves out `mhpmcounter3`, only an invariant fails (`inv_status`), and 40 simulations show no difference. That these two changes are harmless is not proved.

## Limits

- **How blind was it?** The author of the proof was told not to read the issues and the history of the core. Its notes show that it saw subject lines of tagged commits, titles of pull requests in the release notes of v1.1.0, and in the manual the number of issues found before the release. None describes a bug of this list.
  The predictions are not blind: whoever made them had read the claims of the proof.
- **Author, tester and reviewer are the same AI model.** No person outside has checked the list or the classes.
- **The patches are not the old RTL.** Each one puts an old error into the code of v1.0.0.
- **Only known and fixed bugs are here.** Sixteen issues from before v1.0.0 that were not fixed by then are not counted: 122, 124, 132, 157, 159, 169, 170, 174, 182, 197, 306, 392, 428, 452, 462, 585.
- **70 of the 136 are outside the statement.** The proof would not notice them.
- **R47** shows one half of its bug, CSR 0x014, and not the other, CSR 0xC10.
- A search from reset is limited in time and depth. That it finds nothing is not a proof.

## Running it

Install the tools and fetch the RTL first, as [the README of the proof](../README.md) says.

```bash
./run.sh ~/past 1 csr_missing        # one bug: does the proof notice it?
./run.sh ~/past 3                    # all 47, 3 at a time
./search.sh ~/past-search R14 R43    # the searches with fixed first instructions, with their controls
sim/run.sh ~/past-sim 2              # the simulations
```

All 47 took 15 h 43 min with 3 at a time on a busy machine, and 38.6 hours of CPU time. Of these, 25 took less than 4 minutes each, and 17 about 2 hours or more, because the first searches use up their time limit.
The largest process used 1.1 GB.

## All rows

The numbers are issues of openhwfoundation/cv32e40p. The step is the clock cycle after the start of the run.

| Row | Issue | Bug | Subject | Patch | Caught | What fails |
|---|---|---|---|---|---|---|
| R01 | #1 | JALR to an odd address: bit 0 of the target is not cleared | pipeline | `jalr_lsb` | from reset | `thm_pc` at step 7 |
| R02 | #2, #47 | CSRRS/CSRRC with rs1=x0 (also the immediate forms) counts as a CSR write | decoding | `csr_rs1_x0` | from reset | `thm_exres`, `thm_trap` at step 6 |
| R03 | #333 | mvendorid, marchid, mimpid and mtval give an illegal instruction exception | decoding | `csr_ids_illegal` | from reset | `thm_exres`, `thm_trap` at step 6 |
| R04 | #335, 2nd half of #130 | writes to the read-only ID CSRs do not trap | decoding | `csr_ro_write` | from reset | `thm_instr`, `thm_pc` at step 6 |
| R05 | #137, #187 | c.jr with rs1=x0 (reserved) executes as a jump | decoding | `cjr_x0` | from reset | `thm_instr`, `thm_pc` at step 7 |
| R06 | #116 | compressed HINT encodings trap as illegal instructions | decoding | `hints_illegal` | from reset | `thm_exres` at step 6 |
| R07 | #135 | dret outside debug mode executes instead of trapping | decoding | `dret_mmode` | from reset | `thm_instr`, `thm_pc` at step 10 |
| R08 | #136, #139 | dcsr, dpc, dscratch0/1 accessible outside debug mode | decoding | `debug_csrs` | from reset | `thm_reg` at step 7 |
| R09 | 1st half of #130 | access to a CSR that does not exist does not trap | decoding | `csr_missing` | from reset | `thm_instr`, `thm_pc` at step 6 |
| R10 | #438 | uret without user mode acts as a no-operation | decoding | `uret_nop` | from reset | `thm_pc` at step 6 |
| R11 | #254 | mtvec cannot be written | CSR | `mtvec_fixed` | from reset | `thm_tvec` at step 7 |
| R12 | commit a25c221 | mtvec bit 1 (reserved mode) can be written | CSR | `mtvec_mode_bit1` | from reset | `thm_exres` at step 10 |
| R13 | #378 | mtvec.MODE cannot be written, always vectored | CSR | `mtvec_mode_fixed` | from reset | `thm_tvec` at step 7 |
| R14 | #378 | vector address of an interrupt is one bit too long, so the base is shifted | interrupt | `irq_vector_shift` | induction | `inv_pcF` |
| R15 | #401 | mtvec does not take mtvec_addr_i at the start | CSR | `mtvec_reset` | from reset | `thm_tvec` at step 4 |
| R16 | #362, #55 | load with funct3=110 executes as p.elw without PULP_CLUSTER instead of trapping | decoding | `elw_no_cluster` | from reset | `thm_adr`, `thm_xfer` at step 6 |
| R17 | #388 | access to the trigger CSRs from M-mode traps | decoding | `trigger_csrs` | from reset | `thm_trap` at step 6 |
| R18 | #432 | cycle, instret and hpmcounter (user addresses) trap | decoding | `user_counters` | from reset | `thm_trap` at step 6 |
| R19 | #448 | mcounteren exists although there is no user mode | decoding | `mcounteren_legal` | from reset | `thm_reg` at step 8 |
| R20 | #381 | UHARTID and PRIVLV readable without PULP | decoding | `uhartid_privlv` | from reset | `thm_pc` at step 6 |
| R21 | #439, #440, #441, #442 | a legal instruction is reported illegal because the one before it was illegal and did not complete | interrupt | `illegal_sticky` | induction | `inv_illq` |
| R22 | #460 | csrw mepc does not flush the pipeline: an interrupt right behind it has its mepc overwritten | CSR | `flush_mepc` | induction | `inv_status` |
| R23 | review of #460 | the same for mcause | CSR | `flush_mcause` | induction | `inv_status` |
| R24 | commit 3ba7de4 (merge) | csrw mtvec does not flush the pipeline: an interrupt right behind it can use the old vector | CSR | `flush_mtvec` | induction | `inv_status` |
| R25 | #429 (part 1) | accesses to the counter CSRs do not flush the pipeline: wrong counts | CSR | `flush_counters` | from reset, **inner timing only** | `thm_exres` at step 7 |
| R26 | #503 | an interrupt that the csrw mie just before it switched off is still taken | interrupt | `mie_stale` | induction | `thm_nowint` |
| R27 | #533 | illegal instructions count in minstret | CSR | `minstret_illegal` | from reset | `thm_instret` at step 10 |
| R28 | #540 (thread), #533 | ecall and ebreak count in minstret | CSR | `minstret_ecall` | from reset | `thm_instret` at step 10 |
| R29 | #540 | minstret counts one cycle too early: a read of minstret counts itself | CSR | `minstret_issue` | from reset | `thm_instret` at step 9 |
| R30 | #128, #50 | the instruction address changes while the request waits for its grant | bus | `instr_addr_unstable` | from reset | `thm_obi_i` at step 5 |
| R31 | #318, #176 | the second transfer of a misaligned access has nonzero low address bits | bus | `data_addr_lsb` | from reset | `thm_adr` at step 7 |
| R32 | #28 (part 1) | a CSR instruction stalled in EX writes rd again with the new CSR value | pipeline | `csr_rd_rewrite` | from reset | `thm_exres` at step 8 |
| R33 | #119, #28 (part 2) | mepc bit 0 can be written | CSR | `mepc_lsb` | from reset | `thm_trapcsrs` at step 7 |
| R34 | #26 | fence and fence.i trap as illegal instructions | decoding | `fence_illegal` | from reset | `thm_trap` at step 7 |
| R35 | #63, #150 | 0x9042 (c.add x0,x16) decodes as ebreak | decoding | `cebreak_bits` | from reset | `thm_trap` at step 6 |
| R36 | #56 | hang: ecall or ebreak right after a mul never completes | pipeline | `ecall_after_mul` | induction | `inv_rank` |
| R37 | #58 | the instruction after a taken branch executes when it waits for a load | pipeline | `branch_load_kill` | from reset | `thm_instr`, `thm_pc` at step 8 |
| R38 | #32, #37 | the load hazard is missed while the load waits in WB: old register value used | pipeline | `load_we_late` | from reset | `thm_instr`, `thm_pc` at step 8 |
| R39 | #152 | ecall, ebreak, mret and wfi encodings with nonzero rs1 or rd are accepted | decoding | `system_fields` | from reset | `thm_trapcsrs` at step 7 |
| R40 | #227 | a read of mip shows only the interrupts enabled in mie | CSR | `mip_masked` | from reset | `thm_exres` at step 6 |
| R41 | #256 | mepc, mcause, mstatus of illegal, ebreak and ecall written before the instruction before them completes | CSR | `trap_csrs_early` | from reset, **inner timing only** | `thm_trap` at step 5 |
| R42 | #325 | the flush of wfi, fence, xret, ecall, ebreak, illegal starts before ID may go on | pipeline | `flush_before_ready` | from reset, through a **side effect** | `thm_instret` at step 10 |
| R43 | #100 | ebreak does not clear mstatus.MIE | CSR | `ebreak_mie` | induction | `thm_status` |
| R44 | #9 | a loop of one jump cannot be interrupted | interrupt | `jump_no_irq` | induction | `thm_nowint` |
| R45 | #10 | mscratch does not exist: reads 0, writes are lost | CSR | `mscratch_missing` | from reset | `thm_trapcsrs` at step 7 |
| R46 | #309 | UIE and UPIE of mstatus can be written although user mode and N are not implemented | CSR | `mstatus_user_bits` | from reset | `thm_exres` at step 10 |
| R47 | #142 | custom CSRs at standard addresses: 0xC10 (hpmcounter16) reads the privilege level, 0x014 reads the hart id | decoding | `custom_csr_addr` | from reset | `thm_pc` at step 6 |
