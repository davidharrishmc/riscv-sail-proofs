# Past bugs

**Question.** If a real bug that this core once had were still in the proved version, would the proof notice it?

**Answer.** We could put 19 past bugs back. The proof fails for 18 of them, each time in a run from reset, and passes on the unchanged RTL.
It misses one, A09. The statement is too weak for the output `core_sleep_o`: it allows 1 before the core has started.

**What the test does not show.** It has one bug of the pipeline, one of the bus and two about interrupts and sleep. It has none about a hang, a lost instruction or wrong forwarding, and none in the multiplier, the divider or the clock gate.
Most of the hard bugs in the history belong to the writeback stage, debug mode, PMP or the instruction cache. CV32E20 no longer has these, or the statement leaves them out.

## How it was done

1. **Find.** The list has two groups. Group A are issues of [openhwfoundation/cve2](https://github.com/openhwfoundation/cve2) that report wrong behavior of the RTL and were fixed, and commits to `rtl/` that correct wrong behavior.
   Group B is the same for what CV32E20 inherited from [lowRISC Ibex](https://github.com/lowRISC/ibex), from 2020-01-01 to the fork (Ibex commit `2f1e188346de`, 2022-03-10). Each distinct bug has one row in [bugs.tsv](bugs.tsv), and [notcounted.tsv](notcounted.tsv) has the commits that were read and are no bug fix.
2. **Classify.** Each row was put into a class, with a reason, before any run.
3. **Put back.** Each bug that fits is a small patch to the RTL of the proved version, in [patches](patches). 17 reverse the real fix. 2 are written by hand, because the code around them had changed (B06, B09).
4. **Predict.** For each patch it was written down whether and how the proof would notice it, in [predictions.tsv](predictions.tsv).
5. **Freeze.** List, patches, predictions and the proof were fixed with checksums on 2026-12-31, before the first run. The proof files were those in `../proof`, apart from comments and paths.
6. **Run.** Each patch ran with the same searches as the planted bugs, and with the unchanged RTL as a control. [results.tsv](results.tsv) has all results.

An AI (Claude) did all of this. It was another instance than the one that wrote the proof, and it was told what to do by a third one.

## Results

| Class | A: cve2 | B: inherited from Ibex | |
|---|---|---|---|
| found | 23 | 68 | |
| `OUT` | 12 | 51 | needs something that the statement leaves out: 13 tracer, RVFI and simulation code, 11 instruction cache, 10 PMP, 10 debug mode, 6 writeback stage, 5 X interface, 8 others |
| `NOEFFECT` | 1 | 6 | no wrong result: speed, power, naming |
| `NOFIT` | 0 | 2 | the code was changed, so the old error has no place any more |
| `RUN` | 10 | 9 | tried |
| caught from reset | 9 of 10 | 9 of 9 | |
| missed | 1 of 10 | 0 of 9 | A09 |

| Bug | Source | What went wrong | Subject | Patch | Result |
|---|---|---|---|---|---|
| A01 | [issue 128](https://github.com/openhwfoundation/cve2/issues/128) | mstatus after reset has MPIE=1 and MPP=U (0x80) instead of 0x1800 | CSR | `mstatus_reset` | from reset |
| A02 | [issue 142](https://github.com/openhwfoundation/cve2/issues/142) | mcountinhibit is 0 after reset, so mcycle and minstret count from reset on | CSR | `mcountinhibit_reset` | from reset |
| A03 | [issue 164](https://github.com/openhwfoundation/cve2/issues/164) | DRET outside debug mode traps but is counted in minstret | CSR | `dret_counted` | from reset |
| A04 | [issue 12](https://github.com/openhwfoundation/cve2/issues/12), [issue 58](https://github.com/openhwfoundation/cve2/issues/58) | mvendorid and marchid read 0 and 22, the values of Ibex | CSR | `vendor_arch_id` | from reset |
| A05 | [pull request 335](https://github.com/openhwfoundation/cve2/pull/335) | mcounteren, menvcfg and menvcfgh can be read and written without U-mode; they must trap | decoding | `mcounteren_menvcfg_legal` | from reset |
| A06 | [issue 332](https://github.com/openhwfoundation/cve2/issues/332) | user mode can be reached although the core does not support it: misa.U=1, MPP=U is writable and set by MRET, MPRV and TW are writable, tdata1.u=1 | CSR | `umode_reachable` | from reset |
| A07 | [pull request 155](https://github.com/openhwfoundation/cve2/pull/155) | pmpcfg0-3 and pmpaddr0-15 read 0 without PMP, instead of trapping | decoding | `pmp_csrs_legal` | from reset |
| A08 | [pull request 96](https://github.com/openhwfoundation/cve2/pull/96) | mstatush and mconfigptr do not exist, so an access traps | decoding | `mstatush_mconfigptr_illegal` | from reset |
| A09 | [issue 121](https://github.com/openhwfoundation/cve2/issues/121) | core_sleep_o is 1 and the clock is controlled as if asleep before fetch_enable_i was seen | interrupt | `sleep_before_enable` | **missed** |
| A10 | [issue 310](https://github.com/openhwfoundation/cve2/issues/310) | bits 7:2 of boot_addr_i are ignored at the first fetch | pipeline | `boot_addr_low_bits` | from reset |
| B01 | [issue 567](https://github.com/lowRISC/ibex/issues/567) | reads of mip show only the interrupts that are enabled in mie | CSR | `mip_masked_by_mie` | from reset |
| B02 | [issue 709](https://github.com/lowRISC/ibex/issues/709) | mtval of an instruction access fault is the PC also when only the second half of an unaligned instruction failed | CSR | `fetch_error_mtval` | from reset |
| B03 | [issue 832](https://github.com/lowRISC/ibex/issues/832) | a load with a bus error still writes the destination register | bus | `load_error_writes` | from reset |
| B04 | [issue 1018](https://github.com/lowRISC/ibex/issues/1018) | SLLI, SRLI and SRAI with instruction bit 25 or 26 set are executed instead of trapping | decoding | `shift_bits_26_25` | from reset |
| B05 | [issue 1129](https://github.com/lowRISC/ibex/issues/1129) | GORCI encodings are executed without the B extension instead of trapping | decoding | `gorci_legal` | from reset |
| B06 | [issue 1132](https://github.com/lowRISC/ibex/issues/1132) | minstret counts instructions that trap: illegal ones, ECALL, EBREAK and those with fetch, load or store errors | CSR | `traps_counted` | from reset |
| B07 | [pull request 1421](https://github.com/lowRISC/ibex/pull/1421) | mtval of an access fault in the second half of a split load or store is the address + 4 instead of the start of the second word | CSR | `split_mtval_plus4` | from reset |
| B08 | [pull request 1338](https://github.com/lowRISC/ibex/pull/1338) | mvendorid, marchid and mimpid give an illegal instruction exception | decoding | `id_csrs_illegal` | from reset |
| B09 | [commit f4e3eefc](https://github.com/lowRISC/ibex/commit/f4e3eefc) | among the fast interrupts the highest number wins instead of the lowest | interrupt | `fast_irq_highest_first` | from reset |

- **Two say little.** B09 is the same change as the planted bug `irq_lowest`, and B03 almost the same as `error_write`. The proof's own test had found both before.
- **Six are simple decoding bugs,** which one instruction shows: A05, A07, A08, B04, B05, B08.
- **The failing runs show the reported behavior** in 17 of the 18, each read cycle by cycle. Where a patch brings back an error in several places, the run shows one of them. So `marchid` (A04), `misa` (A06) and `mstatush` (A08) are not shown to be noticed by themselves.
- **B07** fails on `crash_dump_o`, which shows the same wrong address. The reported error is in `mtval`: in simulation the changed core gives 0x106 and the unchanged one 0x104.
- **Predictions.** Caught or missed was right for all 19. "Caught" was easy to predict for most.

### The miss: A09

Before the core sees `fetch_enable_i`, the old RTL signals sleep although it has not started. In simulation `core_sleep_o` is 1 during reset and for one cycle after it, and the clock then runs until `fetch_enable_i` comes. From the first fetch on, all outputs are the same as those of the unchanged core.
The proof passes with this change, because its claim about the output is: when `core_sleep_o` is 1, the core is in WFI or has not started yet. The manual of the core calls the signal "Core in WFI with no outstanding data". The statement is too weak for the output `core_sleep_o`: it allows 1 before the core has started. No instruction gives another result.

## Later fixes in Ibex

Group C in the list are 20 problems that Ibex corrected after the fork and whose old code is still in CV32E20. They are not past bugs and not in the numbers. 16 are outside the statement. In the other 4 the old form is also right, or makes no difference here. This is from reading, and nothing was run for them.

## Limits

- **How blind was it?** The author of the proof did not look at the history, the issues or the pull requests of CV32E20 and Ibex. But it had read lowRISC's own formal proof of Ibex and took some invariants from it, and such a proof can hint at old bugs. The predictions are not blind: whoever made them had read the claims of the proof.
- **Author, tester and reviewer are the same AI model.** No person outside has checked the list or the classes.
- **The patches are not the old RTL.** Each one puts an old error into the present code.
- **63 of the 91 are outside the statement.** The proof would not notice them.
- **Only Theorem 1 is tested here.** A bug in the RTL cannot be noticed by Theorem 2, which does not read the RTL.

## Running it

Install the tools and fetch the RTL first, as [the README of the proof](../README.md) says.

```bash
TRACE=1 ./run.sh id_csrs_illegal ~/past     # one bug, with a waveform of the failing run
./run.sh control core:48 ~/past             # its control: the last line of a run names the one that belongs to it
```

Most patches take 1 to 2 minutes, B01 about 11 and B09 about 21. For A09 each of two searches ran into a limit of 900 seconds (`LIMIT=900`; the default is 4 hours); the proof that passes covers their steps too. Every solver ran within 3 GB.

The patches contain lines of CV32E20 and Ibex, which are under the [Apache License 2.0](../../../LICENSES/Apache-2.0.txt).
