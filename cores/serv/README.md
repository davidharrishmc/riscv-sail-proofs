# SERV does what the Sail RISC-V model says, except for ten known errors

**Result: interim.** On 2027-01-01 all steps of one complete run from a clean copy passed, with ten known errors of the RTL left out of the statement. Two reviews by AI agents led to changes before that run. A third look after it found the statement justified, as [Review](#review) says. **After that run the proof was changed, so that result is out of date and the complete check has to run again.** The statement got two more claims, one assumption moved to another place, and there are new checks and planted errors; [STATUS.md](STATUS.md#changes-after-run-5) lists the changes, the checks that were run since, the runs, and what is open. The RTL is the same.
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
| 10 | An interrupted instruction that writes `mie` still takes effect, so the handler can see MTIE = 0, and a task switch there can lose the timer | [serv 190](https://github.com/olofk/serv/issues/190) |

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
| Inputs | sha256 `b3eef76935b96da32596e9cf7b07491e3efd87b17174a2ee1c2c79c082f5d168`, which the run prints for the scripts, the proof, the RTL and the Sail model. These are the files before the [later changes](STATUS.md#changes-after-run-5) |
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
> A request to one of the memories, once made, stays with the same address, and for data with the same direction, byte enables and data, until its answer or a reset.
> Between two steps the core uses fewer than 110 clock cycles in which it does not wait for a bus.

These claims of Theorem 1, all in `proof/core/serv_refine.sv`, prove the parts of it. Theorem 2 (`proof/sail`) says that the description in them is that of Sail.

| Part of the statement | Claim |
|---|---|
| Each step begins with the right instruction word, and ends once, after its transfer | `thm_instr`, `thm_ack`, `thm_done` |
| x1-x31, the program counter, the CSRs and memory after each step | `thm_reg`, `thm_pc`, `thm_csrfile` and `thm_csrs`, `thm_mem` |
| The interrupt is taken exactly when the description says | `thm_int` |
| Exactly one transfer for a load, store or FENCE, and no other, with its direction, address, byte enables and data | `thm_xfer`, `thm_done`, `thm_adr`, `thm_sel`, `thm_wdata` |
| One fetch or two, and from where | `thm_iadr`, `thm_ack` |
| A request stays until its answer | `thm_ihold`, `thm_dhold` |
| Fewer than 110 cycles | `thm_progress` |
| Requests during reset | `thm_rstfetch`, `thm_rstdata`, `thm_rstfirst` |
| The claims end exactly at the steps of the table below | `thm_covered`, `thm_live` |
| What the core gives to the MDU, and for how long | `thm_mdurule`, `thm_mduready`, `thm_mduhold` |

The registers in memory are compared when the fetch of the next instruction has waited for two cycles, because the last bits are still being written before that.
If the memory answers sooner, the comparison is that of what later instructions read, store and jump to.

**Interrupts.** The timer interrupt is sampled in one cycle of each step, the one in which the core accepts the instruction, which is the last answer of the instruction memory for it. Sail's step is compared with the interrupt line at that value. A change in any other cycle has no effect.

**Each step is compared by itself.** Sail starts it from the state that SERV has reached, not from the state that Sail would have after the steps before. So after a listed difference the two do not run on apart from each other: the next step takes over what SERV has.
This matters for interrupts. If software sets MPIE and then executes MRET, or executes two MRETs, Sail enables interrupts. SERV keeps its old MPIE, so MIE can stay 0. All these steps are covered, and no claim fails, but in Sail a program would take interrupts there that SERV does not take. `bugs/rtl/run.sh` shows it (`mret_twice`).

**Reset.** While reset is asserted there is no fetch (`thm_rstfetch`). From the second cycle of reset on there is no data request either (`thm_rstdata`). In the first cycle there can be one, because `o_dbus_cyc` does not depend on reset directly: a load, store or FENCE that waits for memory keeps its request for that cycle. If the claim had not ended before, a request in that cycle is always the one of such an instruction, not answered before, with its direction, and for a load or store with its address and byte enables (`thm_rstfirst`). Two things are left open there: the data of a store, and whether memory carries the transfer out. At power-up any state is possible before the first clock edge with reset.

### Steps that are not covered

The claim ends at the first of these steps. The same table is in `proof/core/serv_rows.sv`, and that file decides where the claims of Theorem 1 end. Theorem 1 also proves that the one-step description, which is compared with Sail, covers exactly the other steps (`thm_covered`). The numbers are those of [bugs/README.md](bugs/README.md).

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
| `proof/core` | Theorem 1, the claims `thm_*` above: the RTL does what the one-step description `serv_spec.sv` and `serv_priv.sv` says. By induction over one clock cycle, so for programs of any length. The MDU is replaced by a model that returns any result |
| `proof/units` | The RTL of the MDU gives the results of `mdu_result.sv`, if the core follows `mdu_rule.sv` (`step6_thm`), and it answers in the same cycles as the model (`step1_thm_ready`). `core` proves that the core follows the rule (`thm_mduhold`) |
| `proof/units/sail.sh` | Those results, and the expansion of compressed instructions, are those of Sail. It runs the script of `cv32e40p-v1`, with the `sail.json` and `table.sail` of that proof, not with those of SERV. The expansion has the same text in both proofs, which is checked first. The comparison asks only whether a 16-bit word does the same in Sail as its 32-bit form, and what MUL, DIV and REM return |
| `proof/sail` | Theorem 2, the assertions of the files `proof/sail/*_equiv.sv`: the one-step description does what Sail's `try_step` does, from any state that satisfies an invariant, which the step keeps. Each register of Sail has a claim; `uncompared.txt` lists the exceptions |
| `planted-bugs/run.py` | Tests with errors of our own. 42 in the RTL of SERV, each to be found by a claim of Theorem 1 in simulation, and by the induction. 19 changes of the statement: 10 that leave out more than it says, to be found by the induction, by the list of assumptions or by a cover that cannot be reached any more, and 9 wrong connections of the MDU, to be found by `joint.py` or by the build |
| `planted-bugs/chosen.py` | 100 errors at places that a program chose, [below](#errors-at-places-that-a-program-chose) |
| other planted errors | 33 in the specification (`proof/sail/mutants.sh`), to be found by the comparison with Sail; 6 in the MDU (`proof/units/mutants.sh`); 4 in the expansion and the M results (`proof/units/sail.sh`) |

## Joints between the parts

A joint is a place where one part uses what another part proves. If the two sides do not say the same thing, every part can pass and the whole can still be wrong.

| Joint | What links the two sides | Checked by |
|---|---|---|
| **The model of the MDU and the core.** In `core` a model stands for the MDU | `joint.py` compares the bits of each of the 8 ports of the MDU with those of its partner at `serv_rf_top` | Script, on the design that the solver reads. It makes each connection wrong in turn, and has to notice. 9 planted wrong connections |
| **The model and the RTL of the MDU** | The same file `mdu_model.sv` is in both parts. `units` proves that it has the control of the RTL (`step1_control`, `step1_thm_ready`) | Solver |
| **The rule for requests to the MDU** | The same file `mdu_rule.sv`: `core` asserts it (`thm_mduhold`), `units` assumes it (`follow_rule`). `joint.py` compares what it watches | Solver and script. `core/check.sh` checks that the claims about requests do not depend on a result of the same cycle |
| **The result of the MDU** | `core` takes any result R (`env_mdu`) and proves that R reaches the register (`thm_reg`). `units` proves that R is that of `mdu_result.sv` for the operands at the ports (`step6_thm`). `thm_mdurule` proves that these are the operands of the instruction | Solver for each. That `env_mdu` and `step6_thm` speak about the same port and cycle: reader only. A mistake would hide a wrong result of the MDU |
| **The result of the MDU and Sail** | The same file `mdu_result.sv` in `proof/units`, in `proof/units/sail.sh` and in the part `muldiv` of `proof/sail` | Solver, with the same file on all sides |
| **Reset of the MDU** | `env_divreset` in `core` and `start_divreset` in `units` have the same condition | Reader only. A mistake would hide an error after a reset during a division |
| **The MDU in a system** | Theorem 1 connects it as `serv_refine.sv` shows. SERV's own wrapper `servile.v` is not part of the proof | Reader only: it has the same connections. A mistake there would make M instructions wrong in a real system |
| **The one-step description** | Both theorems read the same files, `serv_spec.sv` and `serv_priv.sv` | The files are the same. That each side gives the ports the same meaning: reader only. A mistake would hide a difference between SERV and Sail |
| **Steps that are not covered** | `serv_rows.sv` and `serv_priv.sv` (`thm_covered`), and the table in this README | Solver for the two files. That the table says the same: reader only. A mistake would hide that the proof says less than this page |
| **Compressed instructions** | `serv_expand` has the text of `cv_expand` of `cv32e40p-v1`, which is compared with Sail there | Script, it compares the texts. That comparison uses the configuration of Sail of that proof, not ours. That this makes no difference for a 16-bit word: reader only. A mistake would hide a wrong expansion |
| **Configuration** | `serv_refine.sv` sets the parameters of `serv_rf_top`, and `sail.json` configures Sail | Solver, as far as it changes which instructions and CSRs exist (`decode`, `enabled`, `chain`) or what they do. That the parameters are those of the title: reader only |
| **Memory** | `core` follows one word at any address. `access` compares the address, byte enables and data of a single load or store with Sail | Solver for each. That one word at any address stands for all words: reader only. A mistake would hide a store that changes a second word; `thm_xfer` and `thm_done` allow only one transfer |
| **From one step to the next** | `step` proves for the state after a step what the parts assume before it (`inv_out`, `inv_spec`) | A script compares each assumption with the list. That the part named there proves the same fact: reader only. A mistake would hide a state for which nothing is compared |
| **Any state before a step, every result after it** | Every register of Sail starts with any value, and the comparison fixes every result | Scripts and solver (`free_registers.py`, `determined.py`). That the reasons in `uncompared.txt` are right: reader only. A mistake would hide a register that is not compared |
| **Two memory maps** | The part `map` shows that the other parts have the same export from Sail with both | Script, it compares the exports |

`env_mdu` stands on the outputs of the model itself. No RTL lies between the unit and the place of the assumption: the way of the result through `serv_rf_top` is part of Theorem 1.

## Inputs and outputs

[proof/ports.txt](proof/ports.txt) lists every input and output of `serv_rf_top` and of the MDU, with the claims and assumptions that read it and with what is not claimed. Each run compares it with the ports of the RTL, and checks in the design of the solver that each claim named there depends on that port, and that together they reach all its bits. The script cannot see whether the claim says the right thing about the port; that is for a reader.

- **Gap: the clock.** No claim reads `clk` of the core and `i_clk` of the MDU. The proof has one cycle for each rising edge, and the build fails if a register uses the other edge.
- The value of an address, of data, byte enables, direction or operands without a request is not claimed.
- The cycle in which a request begins is not claimed, only that it comes in time (`thm_progress`).
- The address in FENCE and FENCE.I is not claimed, except that bits 1:0 are 0 (`thm_adr`).

## Values that the statement takes from the RTL

The specification machine computes the state by itself, but it takes 16 signals from inside the RTL. [proof/from_rtl.txt](proof/from_rtl.txt) lists each with what would show that it is wrong, and each run compares the list with the source.

- **When an instruction begins, when it ends, and when its waiting ends.** `thm_ack`, `thm_done` and `thm_progress` fail if these cycles are wrong.
- **The instruction word.** `thm_instr` compares it with memory.
- **The registers and CSRs when the first instruction after reset begins, and `mtval` after an interrupt.** Nothing would show that these are wrong, because any value is allowed there. Both are in the list of differences from Sail above.

## Errors at places that a program chose

Authors plant errors where they already looked. So `planted-bugs/chosen.py` takes 100 places in the elaborated RTL of SERV at random, and changes one bit at each. The number and the seed of the random numbers were fixed before the first run. The RTL of the MDU is not among the places.

The proof refuses 92 of the 100: the induction fails. It does not refuse these 8, and the errors are harmless. [planted-bugs/chosen.txt](planted-bugs/chosen.txt) lists them, and each run shows it again.

| Error | Why it is harmless | Shown by |
|---|---|---|
| 4, 17, 20: a comparison of 2 or 3 bits with a constant, in which one bit is inverted if another is 1 | The comparison gives the same answer for every value | SAT: each register and output is the same function as before |
| 91: a bit of a constant is inverted if another bit is 1, and that bit is 0 | Nothing changes | the same |
| 18: bit 0 of the offset of JAL is not cleared | `serv_ctrl.v` clears it again in the next PC | all claims still hold; simulation |
| 34: words that are not instructions of RV32IMC are taken for LUI or AUIPC | illegal instructions are not covered | the same |
| 43: the value to be written to a CSR is 0 in a step that is not a CSR instruction | nothing stores it | the same |
| 52: a write to some CSRs that SERV does not have, such as `mip`, also writes MTIE | these CSRs are not covered | the same |

- *SAT* is the solver of Yosys, without a certificate. The same check finds that error 7 does change the logic.
- *Simulation* runs the unchanged and the changed RTL side by side, with four programs of random instructions that the statement covers. All requests to the memories and to the MDU are the same in every cycle. Error 7 shows up there. This is a test and not a proof. What speaks for these four errors first is that all claims of Theorem 1 still hold with them.
- Errors 34 and 52 are harmless only for programs without illegal instructions. The statement says nothing about the others.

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

The agent of the second review looked at the changes made after it, and at the result of the complete run. Its judgement is that the statement is justified, without conditions. It found no error in the theorem, in the statement or in the result of the run. It saw the files before the [last changes](STATUS.md#changes-after-run-5). It tested these again:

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
- **Out of date.** The complete run has passed once, from a clean copy on one Mac, before the [last changes](STATUS.md#changes-after-run-5). It has not run with the files as they are now, or on Linux.
- **Not reviewed.** No reviewer has looked at these last changes: two claims, the new place of `env_mdu`, the lists of ports and of values from the RTL, the table of joints, and the new planted errors.
- **Joints.** Where the table above says "reader only", the reader was the author, an AI.
- **Assumptions.** The list compares the text of each assumption, not the definitions of the signals in it. The covers show that single bits of the free inputs are free, not that all combinations are.
- **Conditions.** `thm_live` guards `Live`, the condition before all claims, but not the other conditions before some of them, such as `Idle`; the reviewer expects the helper invariants to catch an error there, but that was not tested.
- **What the author saw.** After the errors were found, the author read the configuration of ACT for SERV, which names some known errors of this version. Then another agent compared the errors with the tracker of SERV and told the author which ones were already reported (1, 4 and 5), with the numbers, the titles and a short description of these issues and of the proposed fixes. The author has not read the issues, pull requests, changelog or history of SERV.
- **No past bugs yet.** No test has put old errors of SERV back.
- **No sample test** of the exported Sail against the stock simulator with this `sail.json`. `cv32e40p-v1` has one for its own configuration.
- **Trust.** The translators (Yosys, yosys-slang, Sail's export and the scripts that repair it) are not verified, as in `cv32e40p-v1`.
