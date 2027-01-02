# SERV does what the Sail RISC-V model says, except for ten known errors

**Result: interim.** On 2027-01-01 all steps of one complete run from a clean copy passed, with ten known errors of the RTL left out of the statement. Two reviews by AI agents led to changes before that run. A third look after it found the statement justified, as [Review](#review) says. **After that run the script `proof/sail/check.sh` was corrected, so the complete check has to run again, from a commit.** No statement, proof file or RTL changed. [STATUS.md](STATUS.md) lists the runs and what is open.
This is **not a clean pass**. The proof found errors in the unmodified RTL, in privileged operations and in the handling of FENCE. The statement leaves out what they touch.

**Known errors of this RTL: ten.** At the end of each run `check.sh` prints this list, from `bugs/known-errors.txt`. [bugs/README.md](bugs/README.md) has the details and the reproducers. The run also prints one observation that is not counted as an error: at a halfword address SERV always fetches the next word too, and stops if nothing answers there.

| # | What happens | Issue |
|---|---|---|
| 1 | MRET to a halfword address runs the instruction before it again | [serv 175](https://github.com/olofk/serv/issues/175), by others; fix proposed in [184](https://github.com/olofk/serv/pull/184) |
| 2 | An interrupt on MRET, on a CSR instruction for `mepc` or `mtval`, or on some illegal instructions, jumps to a wrong address | [serv 189](https://github.com/olofk/serv/issues/189) |
| 3 | An interrupt on a CSR instruction for `mstatus`, or for some CSRs that do not exist, leaves interrupts off after the handler | [serv 188](https://github.com/olofk/serv/issues/188) |
| 4 | An interrupt on ECALL gives a wrong `mcause` | [serv 179](https://github.com/olofk/serv/issues/179), by others; fix proposed in [180](https://github.com/olofk/serv/pull/180) |
| 5 | `mie` reads as 0, and CSRRS and CSRRC on it lose MTIE | [serv 173](https://github.com/olofk/serv/issues/173), by others; fix proposed in [174](https://github.com/olofk/serv/pull/174) |
| 6 | A reset in the cycle in which a division finishes, or the flag `div_ready` at 1 after power-up, breaks the first instruction or stops the core | not reported |
| 7 | FENCE and FENCE.I read the data bus, and FENCE.I can trap | [serv 187](https://github.com/olofk/serv/issues/187) |
| 8 | Smaller differences in CSRs | not reported |
| 9 | A CSR write loses two bits if the instruction memory answers in the cycle of the request | [serv 186](https://github.com/olofk/serv/issues/186) |
| 10 | An interrupted instruction that writes `mie` still takes effect, so the handler can see MTIE = 0, and a task switch there can lose the timer | not reported |

- **RTL.** [SERV](https://github.com/olofk/serv) `f200eb2e` (2026-08-25) and its [multiplier and divider](https://github.com/zeeshanrafique23/mdu) `8016099f` (2024-11-21), unchanged.
- **Specification.** The official [Sail model](https://github.com/riscv/sail-riscv) 0.17.1, configured for SERV by `proof/sail/sail.json`. That file is our own; it is not the one of ACT.
- **Configuration.** RV32IMC in machine mode: `serv_rf_top` with `RESET_PC=0`, `COMPRESSED=1`, `MDU=1`, `WITH_CSR=1`, `W=1` and the default width of the register memory.
- **Author.** An AI (Claude) wrote this proof under the direction of a human. AI agents that did not write it reviewed it twice, and one of them looked at the last changes. No outside expert has reviewed it.
- **Origin.** The method and many files come from [`cv32e40p-v1`](../cv32e40p-v1/README.md). Its README explains them in more detail.

## Running it

```
./fetch-rtl.sh && ../cv32e40p-v1/fetch-rtl.sh      # one script of cv32e40p-v1 is used again, and it reads a file of that core
MUTANTS=1 ./check.sh ~/riscv-sail-tools/sail-riscv <output directory> [jobs]
```

The measured run was `check.sh` with `MUTANTS=1` and 2 jobs, on 2027-01-01 on a busy Mac (Apple M4 Pro, 48 GB, macOS 27.3.1):

| | |
|---|---|
| Result | `ALL STEPS PASSED`, after the list of the ten known errors |
| Inputs | sha256 `b3eef76935b96da32596e9cf7b07491e3efd87b17174a2ee1c2c79c082f5d168`, which the run prints for the scripts, the proof, the RTL and the Sail model. These are the files before the last corrections of `proof/sail/check.sh` |
| Steps | 283 lines `PASS`; 35 certificates that `cake_lpr` accepted (lines `CHECKED`) |
| Planted errors | 87 of 87 caught: 34 in the RTL of SERV, 10 in the statement, 33 in the specification, 6 in the MDU, and 4 in the expansion and the M results |
| Time | 7,052 s, which is 1 h 58 min |
| CPU time | 12,754 s user and 2,186 s system, together 4.2 core-hours |
| Largest process | 11.9 GB. The log does not say which part needs it |

| Part | Time |
|---|---|
| `core` | 607 s, of which 526 s for the covers |
| `needed`, tests that each exclusion is necessary | 146 s |
| `units` and `joint`, with the 6 planted errors in the MDU | 51 s |
| `unit-sail`, with its 4 planted errors | 905 s |
| `sail`, with the 33 planted errors in the specification | 4,075 s |
| `solver-files` | 66 s |
| `planted`, the 34 planted errors in the RTL and 10 in the statement | 1,199 s |

The clean copy was a new clone to which the files of the proof were copied, because they were not committed then. The RTL was fetched again. The run was made on this one machine, and nobody has made it on Linux.
The author cannot see how many tokens the work used.

## The statement

Take any interval that begins when reset ends, and in which the assumptions below hold. It ends at the next reset, or at the first step that is not covered.

> SERV retires or traps instructions one at a time, in program order. Each one takes its operands from, and changes, x1-x31, the program counter, the CSRs and every word of data memory as
> Sail's `try_step` does from the same state before it, except for the differences listed below.
> Each load or store that does not trap and is not interrupted makes exactly one bus transfer, with the right byte enables, direction and data. Its address is that of the word, so bits 1:0 are 0. Each FENCE or FENCE.I that is not interrupted makes exactly one read, whose result is not used. There is no other data transfer.
> For an instruction at a word address there is exactly one fetch, from the program counter. At a halfword address there are always two, from PC and from PC + 4, also if the instruction has only 16 bits.
> Between two steps the core uses fewer than 110 clock cycles in which it does not wait for a bus.

The registers in memory are compared when the fetch of the next instruction has waited for two cycles, because the last bits are still being written before that.
If the memory answers sooner, the comparison is that of what later instructions read, store and jump to.

**Interrupts.** The timer interrupt is sampled in one cycle of each step, the one in which the core accepts the instruction, which is the last answer of the instruction memory for it. Sail's step is compared with the interrupt line at that value. A change in any other cycle has no effect.

**Each step is compared by itself.** Sail starts it from the state that SERV has reached, not from the state that Sail would have after the steps before. So after a listed difference the two do not run on apart from each other: the next step takes over what SERV has.
This matters for interrupts. If software sets MPIE and then executes MRET, or executes two MRETs, Sail enables interrupts. SERV keeps its old MPIE, so MIE can stay 0. All these steps are covered, and no claim fails, but in Sail a program would take interrupts there that SERV does not take. `bugs/rtl/run.sh` shows it (`mret_twice`).

**Reset.** While reset is asserted there is no fetch. From the second cycle of reset on there is no data request either. In the first cycle there can be one, because `o_dbus_cyc` does not depend on reset directly: a load, store or FENCE that waits for memory keeps its request for that cycle. If the claim had not ended before, a request in that cycle is always the one of such an instruction, not answered before, with its direction, and for a load or store with its address and byte enables. Two things are left open there: the data of a store, and whether memory carries the transfer out. At power-up any state is possible before the first clock edge with reset.

### Steps that are not covered

The claim ends at the first of these steps. The same table is in `proof/core/serv_rows.sv`, and that file decides where the claims of Theorem 1 end. Theorem 1 also proves that the one-step description, which is compared with Sail, covers exactly the other steps. The numbers are those of [bugs/README.md](bugs/README.md).

| Step | Why |
|---|---|
| An illegal instruction, such as SRET, or a CSR other than `mstatus`, `mie`, `mtvec`, `mscratch`, `mepc`, `mcause` and `mtval` | SERV has no illegal-instruction exception, and says so |
| An interrupt taken on one of these | 2, 3. Sail takes the interrupt before it looks at the instruction. SERV looks at a few bits of it, and takes some of these words for MRET or for an access to `mstatus` or `mtval`. Others work, but we have not separated them |
| WFI, if no interrupt is taken instead of it | 8: SERV takes it for EBREAK |
| FENCE.I with a field that is not 0 | 7 |
| MRET while `mepc[1]` is 1 | 1 |
| An access to `mie` whose result depends on its old value | 5 |
| An interrupt taken on ECALL, on MRET, or on a CSR instruction for `mstatus`, `mie`, `mepc` or `mtval` | 2, 3, 4, 10 |

### Differences from Sail in covered steps

`step_equiv.sv` states each one exactly.

- `mstatus.MPIE` reads as 0, software cannot write it, and MRET does not set it.
- `mtvec[1:0]` and `mepc[0]` are stored and read back. Traps and MRET ignore them. In Sail they are 0.
- `mcause` takes any value in bit 31 and bits 3:0. Sail keeps the old cause if the new one is not legal.
- After an interrupt `mtval` has any value. In Sail it is 0.
- x1-x31 and the CSRs have any value after reset, also `mstatus.MIE`. Only `mie.MTIE` is 0.

Theorem 1 states one more, because Sail's comparison is about the instruction and not about the bus:

- At a halfword address SERV always fetches the next word too. Sail does so only for a 32-bit instruction. So a 16-bit instruction in the last halfword of a memory makes SERV read beyond it. This is harmless in ordinary memory. If the next address belongs to a device, the read can have an effect there, and if nothing ever answers at it, SERV stops. `bugs/rtl/run.sh` shows both fetches and the stop.

### Memory maps

Sail needs a map that says where memory is, and has devices of its own in it. SERV has neither: every address goes to the bus. So loads, stores and fetches are compared with two maps.

| Map | No claim about loads and stores, because Sail has a device there | No claim about fetches |
|---|---|---|
| `sail.json` | 0x02000000-0x020BFFFF (timer), 0x0C000000-0x0C00001F (interrupt generator) | from 0x02000000 on: not executable in this map |
| the flat map of `config.py` | 0x01000000-0x0100001F (interrupt generator) | the same 32 bytes |

- Each address is ordinary memory in at least one of the two, so each single load, store and fetch is compared with Sail. A misaligned load or store traps at every address in both.
- No single map covers all addresses. So there is no one configuration of Sail whose run is compared with a whole program that uses the left-out addresses of both.
- In the flat map the hart has the ID 4095, because then Sail's timer device does not answer. The statement covers no access to `mhartid`. The other parts have the same export from Sail with both maps (`map`).

## What is assumed

`proof/assumptions.txt` lists every assumption with its reason, and a script compares it with the elaborated designs. Those on the surroundings of the core:

- The run begins with a cycle of reset. Reset does not begin in the cycle in which a division finishes, and the flag `div_ready` is 0 at power-up (error 6).
- The instruction memory answers only a request, and not in its first cycle (error 9). The data memory answers only a request.
- A load or fetch returns what the stores left there. The timer interrupt may change in any cycle.
- The memory ignores bits 1:0 of a fetch address. At a halfword address bit 1 is 1 in both fetches, and the core expects the whole word. For data these bits are always 0.

The condition of each assumption is part of its text in the list. The script refuses an assumption that has another condition around it.

`core/needed.py` takes back one exclusion or assumption at a time, 16 in all, with a case for each of the errors 1 to 10. A claim then fails in simulation, and in the control nothing fails. For illegal instructions without an interrupt there is no case, because SERV does not claim to handle them.

## What the parts prove

| Part | What it proves |
|---|---|
| `proof/core` | Theorem 1: the RTL does what the one-step description `serv_spec.sv` and `serv_priv.sv` says. By induction over one clock cycle, so for programs of any length. The MDU is replaced by a model that returns any result |
| `proof/units` | The RTL of the MDU gives the results of `mdu_result.sv`, if the core follows `mdu_rule.sv`, which `core` proves |
| `proof/units/sail.sh` | Those results, and the expansion of compressed instructions, are those of Sail. It runs the script of `cv32e40p-v1`, with the `sail.json` and `table.sail` of that proof, not with those of SERV. The expansion has the same text in both proofs, which is checked first. The comparison asks only whether a 16-bit word does the same in Sail as its 32-bit form, and what MUL, DIV and REM return |
| `proof/sail` | Theorem 2: the one-step description does what Sail's `try_step` does, from any state that satisfies an invariant, which the step keeps. Each register of Sail has a claim; `uncompared.txt` lists the exceptions |
| `planted-bugs` | Tests with errors of our own. 34 in the RTL of SERV, each to be found by a claim of Theorem 1 in simulation, and by the induction. 10 changes of the statement that leave out more than it says, to be found by the induction, by the list of assumptions or by a cover that cannot be reached any more |
| other planted errors | 33 in the specification (`proof/sail/mutants.sh`), to be found by the comparison with Sail; 6 in the MDU (`proof/units/mutants.sh`); 4 in the expansion and the M results (`proof/units/sail.sh`) |

## Review

AI agents that did not write the proof reviewed it twice on 2027-01-01, and one of them looked at it a third time.

### First review

It looked at the files of run 3 in [STATUS.md](STATUS.md#the-complete-runs), which had passed with the nine errors known then. Its judgement was that the statement was not justified as written. It found no gap in the chain from the RTL over the one-step description to Sail, and no assumption that is circular or leaves nothing to prove. The author confirmed the findings about the RTL by simulation of the unmodified RTL, and then changed the following.

| Finding | What was done |
|---|---|
| The README said that the next word is fetched only for an instruction across two words. At a halfword address it is always fetched | Corrected, listed as a difference, and proved exactly (`thm_iadr`, `thm_ack`) |
| A tenth error, hidden under error 5: an interrupted write to `mie` takes effect | Listed, with a reproducer and a test that its exclusion is needed |
| No claim about bits 1:0 of the addresses, nor about requests during reset | New claims: `thm_adr`, `thm_iadr`, `thm_rstfetch`, `thm_rstdata` |
| Nothing noticed if the statement covered fewer steps than the README says, or if the condition around an assumption changed | `thm_covered` compares with the table above, 11 more covers, and the list of assumptions refuses a condition that is not in its text |
| The reason for leaving out interrupts on illegal instructions and on WFI was wrong | Errors 2 and 3 reach some illegal instructions. Interrupts on WFI are right, and are now covered |
| No word about the memory maps, the restart from SERV's state, and the cycle in which the timer is sampled | Added above |
| No planted error in four RTL files and in `proof/units` | Added |
| The log did not identify the files of a run, and `ALL STEPS PASSED` looked the same without certificates or planted errors | `check.sh` prints a checksum of its inputs, and names what was left out |

The reviewer planted errors of its own. These six were missed at that time. Each is now among the planted errors, in the same or a similar form:

| Missed by the proof of that run | Now found by |
|---|---|
| bits 1:0 of the data address are 3 | `thm_adr` |
| bits 1:0 of the fetch address are 3 | `thm_iadr` |
| a data request during reset | `thm_rstdata` |
| no claim for an interrupt on an M instruction | `thm_covered` |
| no claim for the CSR instructions with an immediate | `thm_covered` |
| an assumption holds in more cycles than listed | the list of assumptions |

### Second review

It looked at the corrections. Its judgement was that the statement is justified, if the complete run passes and some smaller points are corrected. It found no further error of the RTL, and no difference from Sail that the corrected files hide. The author then changed the following, and the complete run after that passed.

| Finding | What was done |
|---|---|
| The signal that stands before every claim was not itself checked. Claims could end earlier than the table says, and nothing failed | The table decides where they end, and `thm_live` fails if that signal is changed |
| Nothing noticed if the tracked word was only in the lower half of memory, or if another free input was restricted | Covers in which every bit of the tracked address, of the values from memory and of the results of the MDU is 1 and is 0, and one with the interrupt line at 1 from the start |
| A wrong data request in the first cycle of a reset was missed. The README made no claim about that cycle | `thm_rstfirst`, and the paragraph on reset above |
| The source had a setting to prove only a part of the instruction set. It switched `thm_covered` off, and no check noticed it | The setting is gone |
| No cover for an interrupt on a jump, LUI, AUIPC or an ordinary ALU instruction | Added |
| The README did not say that a load or store that traps or is interrupted makes no transfer, nor FENCE | Corrected |
| The extra fetch at halfword addresses was only in a list of differences | It is now an observation in `bugs/README.md`, and each run prints it |

### Third look

The agent of the second review looked at the changes made after it, and at the result of the complete run. Its judgement is that the statement is justified, without conditions. It found no error in the theorem, in the statement or in the result of the run. It tested these again:

| Test | Result |
|---|---|
| The unmodified RTL | passes the first cycle and the induction |
| The claims end earlier than the table says | caught by `thm_live` |
| Two errors in the RTL that a weaker statement had hidden in the second review | caught by `inv_immd` and `inv_misal` |
| A wrong data request in the first cycle of a reset | caught by `thm_rstfirst` |
| The tracked word is only in the lower half of memory | noticed: `cov_word1` is not reached |

### What the reviews did not check

- No reviewer made the complete run or the certificates of Theorem 1 and of the comparison with Sail.
- Of the comparison with Sail the reviewers ran only the part `step`, in the second review with exports of Sail from an earlier run. They did not run the other parts of `proof/sail` or the classes of `proof/units/sail.sh`.
- In the second review `planted-bugs/run.py` was run only for its control, on a changed copy, and `proof/sail/mutants.sh`, `proof/units/mutants.sh` and `proof/units/sail.sh` not at all. The reviewer planted errors of its own instead. It did run `bugs/rtl/run.sh`, and saw all 37 cases.
- The third look did not run again `needed.py`, the planted errors as `run.py` runs them, all 42 covers, any certificate, the MDU or any part of the comparison with Sail.
- The logs of the first two reviews show no check of the translators and scripts named under Trust below, and no run on another machine.

## Weaknesses

- **Review.** By AI agents only. [Review](#what-the-reviews-did-not-check) says what they left out.
- **One machine.** The complete run has passed once, from a clean copy on one Mac, before the last corrections of `proof/sail/check.sh`. It has not run from a commit, or on Linux.
- **Assumptions.** The list compares the text of each assumption, not the definitions of the signals in it. The covers show that single bits of the free inputs are free, not that all combinations are.
- **Conditions.** `thm_live` guards `Live`, the condition before all claims, but not the other conditions before some of them, such as `Idle`; the reviewer expects the helper invariants to catch an error there, but that was not tested.
- **What the author saw.** After the errors were found, the author read the configuration of ACT for SERV, which names some known errors of this version. Then another agent compared the errors with the tracker of SERV and told the author which ones were already reported (1, 4 and 5), with the numbers, the titles and a short description of these issues and of the proposed fixes. The author has not read the issues, pull requests, changelog or history of SERV.
- **No past bugs yet.** No test has put old errors of SERV back.
- **No sample test** of the exported Sail against the stock simulator with this `sail.json`. `cv32e40p-v1` has one for its own configuration.
- **Trust.** The translators (Yosys, yosys-slang, Sail's export and the scripts that repair it) are not verified, as in `cv32e40p-v1`.
