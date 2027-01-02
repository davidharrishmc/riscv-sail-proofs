# SERV does what the Sail RISC-V model says, except for ten known errors

**Result: interim.** On 2027-01-02 all steps of one complete run from a clean copy passed, with ten known errors of the RTL left out of the statement. The run was made with the files of commit `5799fe0`, and only texts were changed since. AI agents reviewed the proof twice and looked at later changes four more times, the last time at these files. The first review found that the statement was not justified as written, and it was corrected. The second and the later looks found it justified, as [Review](#review) says. But the proof is not finished: [Weaknesses](#weaknesses) lists its weak places, and [STATUS.md](STATUS.md) the runs and what is open.
This is **not a clean pass**. The proof found errors in the unmodified RTL, in privileged operations and in the handling of FENCE. The statement leaves out what they touch.

**Known errors of this RTL: ten.** At the end of each run `check.sh` prints this list, from `bugs/known-errors.txt`. [bugs/README.md](bugs/README.md) has the details and the reproducers. The run also prints two observations that are not counted as errors:

- **A.** At a halfword address SERV always fetches the next word too, and stops if nothing answers there.
- **B, a limitation that SERV's author accepts.** An instruction for a CSR that SERV does not have reads and changes another one, to save area ([comment](https://github.com/olofk/serv/issues/133#issuecomment-2306928806)). This is against the ISA for `misa` and others, which must be readable in every implementation. In SERV a read of `misa` gives `mtvec`, and a write moves the trap handler. A read of `mhartid` clears `mie.MTIE`, and one of `marchid` or `minstret` can set `mstatus.MIE`. The statement says what each such instruction does in SERV ([details](#csrs-that-serv-does-not-have)), which is not what Sail does, and goes on after it. [bugs/README.md](bugs/README.md) has the table.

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
- **Author.** An AI (Claude) wrote this proof under the direction of a human. AI agents that did not write it reviewed it twice, and looked at later changes four more times. No outside expert has reviewed it.
- **Origin.** The method and many files come from [`cv32e40p-v1`](../cv32e40p-v1/README.md). Its README explains them in more detail.

## Running it

```
./fetch-rtl.sh && ../cv32e40p-v1/fetch-rtl.sh      # one script of cv32e40p-v1 is used again, and it reads a file of that core
MUTANTS=1 ./check.sh ~/riscv-sail-tools/sail-riscv <output directory> [jobs]
```

The measured run was `check.sh` with `MUTANTS=1` and 1 job. It began on 2027-01-02 at 13:15 UTC, on a Mac (Apple M4 Pro, 48 GB, macOS 27.3.1):

| | |
|---|---|
| Result | `ALL STEPS PASSED`, after the list of the ten known errors |
| Files | Commit `5799fe0`, unchanged. The run prints sha256 `ad2ccbd0e4a191004087cd4476dca095b987946d9f3dbb6e579756e85117d90f` for the scripts, the proof, the RTL and the Sail model. The files that it reads are still the same |
| Steps | 295 lines `PASS`; 35 certificates that `cake_lpr` accepted (lines `CHECKED`); no `FAIL`, `MISSED` or `UNKNOWN` |
| Planted errors that the author chose | 128 of 128 caught: 63 in the RTL of SERV, 21 in the statement, 34 in the specification, 6 in the MDU, and 4 in the expansion and the M results |
| Errors at [places that a program chose](#errors-at-places-that-a-program-chose) | 92 of 100 make a claim fail from reset, and 8 are harmless |
| Wrong lists of ports and of values from the RTL, and wrong sources | 21 of 21 refused. With them the log has 241 lines `CAUGHT` |
| Time | 13,594 s, which is 3 h 47 min. Other heavy jobs ran on the same machine, which makes this time and those of the parts high |
| CPU time | 13,780 s user and 2,174 s system, together 4.4 core-hours |
| Largest process | 8.5 GB. The log does not say which part needs it |

| Part | Time |
|---|---|
| `core` | 499 s, of which 440 s for the covers |
| `needed`, tests that each exclusion is necessary | 236 s |
| `units` and `joint`, with the 6 planted errors in the MDU | 48 s |
| `lists`, the wrong lists and sources | 9 s |
| `unit-sail`, with its 4 planted errors | 1,445 s |
| `sail`, with the 34 planted errors in the specification | 4,589 s |
| `solver-files` | 54 s |
| `planted`, the 63 planted errors in the RTL and 21 in the statement | 2,885 s |
| `chosen`, the 100 errors at places that a program chose | 3,817 s |

The clean copy was a new clone at this commit, and the RTL was fetched again. The run was made on this one machine, and nobody has made it on Linux.
The author cannot see how many tokens the work used.

## The statement

Take any interval that begins when reset ends, and in which the assumptions below hold. It ends at the next reset, or at the first step that is not covered.

> SERV retires or traps instructions one at a time, in program order. Each one takes its operands from, and changes, x1-x31, the program counter, the CSRs and every word of data memory as
> Sail's `try_step` does from the same state before it, except for the differences listed below.
> An instruction for a CSR that SERV does not have is such a difference. What it does is stated [exactly](#csrs-that-serv-does-not-have), but it is not what Sail does. The instructions after it are compared with Sail again, from the state that it leaves.
> Each load or store that does not trap and is not interrupted makes exactly one bus transfer, with the right byte enables, direction and data. Its address is that of the word, so bits 1:0 are 0. Each FENCE or FENCE.I that is not interrupted makes exactly one read, whose result is not used. There is no other data transfer.
> For an instruction at a word address there is exactly one fetch, from the program counter. At a halfword address there are always two, from PC and from PC + 4, also if the instruction has only 16 bits.
> A request to one of the memories, once made, stays with the same address, and for data with the same direction, byte enables and data, until its answer or a reset.
> Between two steps the core uses fewer than 110 clock cycles in which it does not wait for a bus.

The parameters of `serv_rf_top` are `COMPRESSED=1`, `MDU=1`, `WITH_CSR=1` and `W=1`. The others that change the logic keep their defaults: `ALIGN=COMPRESSED`, so 1 here, `PRE_REGISTER=1` and `RESET_STRATEGY="MINI"`. `RESET_PC` is 0.

These claims of Theorem 1, all in `proof/core/serv_refine.sv`, prove the parts of it. Theorem 2 (`proof/sail`) says that the description in them is that of Sail, except for an instruction for a CSR that SERV does not have.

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

**For who connects the core to a system.**

- A fetch and a data request are never active together. `thm_iadr` allows a fetch only while the core fetches, and `thm_xfer` a transfer on the data bus only after that.
- At a halfword address `o_ibus_cyc` stays 1 between the two fetches, while the address changes after the first answer. So each answer ends one fetch, and a memory must not wait for the request to go to 0 in between. `thm_ihold` keeps the address only until the answer.

**Interrupts.** The timer interrupt is sampled in one cycle of each step, the one in which the core accepts the instruction, which is the last answer of the instruction memory for it. Sail's step is compared with the interrupt line at that value. A change in any other cycle has no effect.

**Each step is compared by itself.** Sail starts it from the state that SERV has reached, not from the state that Sail would have after the steps before. So after a listed difference the two do not run on apart from each other: the next step takes over what SERV has.
This matters for interrupts. If software sets MPIE and then executes MRET, or executes two MRETs, Sail enables interrupts. SERV keeps its old MPIE, so MIE can stay 0. All these steps are covered, and no claim fails, but in Sail a program would take interrupts there that SERV does not take. `bugs/rtl/run.sh` shows it (`mret_twice`).

**Reset.** While reset is asserted there is no fetch (`thm_rstfetch`). From the second cycle of reset on there is no data request either (`thm_rstdata`). In the first cycle there can be one, because `o_dbus_cyc` does not depend on reset directly: a load, store or FENCE that waits for memory keeps its request for that cycle. If the claim had not ended before, a request in that cycle is always the one of such an instruction, not answered before, with its direction, and for a load or store with its address and byte enables (`thm_rstfirst`). Two things are left open there: the data of a store, and whether memory carries the transfer out. At power-up any state is possible before the first clock edge with reset.

### Steps that are not covered

The claim ends at the first of these steps. The same table is in `proof/core/serv_rows.sv`, and that file decides where the claims of Theorem 1 end. Theorem 1 also proves that the one-step description, which is compared with Sail, covers exactly the other steps (`thm_covered`). The numbers are those of [bugs/README.md](bugs/README.md).

| Step | Why |
|---|---|
| An illegal instruction, such as SRET. An instruction for a CSR that SERV does not have is not meant here, see [below](#csrs-that-serv-does-not-have) | SERV has no illegal-instruction exception, and says so |
| An interrupt taken on one of these | 2. Sail takes the interrupt before it looks at the instruction. SERV looks at a few bits of it, and takes some of these words for MRET. Others work, but we have not separated them |
| WFI, if no interrupt is taken instead of it | 8: SERV takes it for EBREAK |
| FENCE.I with a field that is not 0 | 7 |
| MRET while `mepc[1]` is 1 | 1 |
| An access to `mie` whose result depends on its old value | 5 |
| An interrupt taken on ECALL, on MRET, or on a CSR instruction for `mstatus`, `mie`, `mepc` or `mtval`, or for a CSR that SERV takes for one of these | 2, 3, 4, 10 |

### Differences from Sail in covered steps

`step_equiv.sv` states each one exactly.

- `mstatus.MPIE` reads as 0, software cannot write it, and MRET does not set it.
- `mtvec[1:0]` and `mepc[0]` are stored and read back. Traps and MRET ignore them. In Sail they are 0.
- `mcause` takes any value in bit 31 and bits 3:0. Sail keeps the old cause if the new one is not legal.
- After an interrupt `mtval` has any value. In Sail it is 0.
- x1-x31 and the CSRs have any value after reset, also `mstatus.MIE`. Only `mie.MTIE` is 0.

Theorem 1 states two more, because Sail's comparison is about the instruction and not about the bus:

- At a halfword address SERV always fetches the next word too. Sail does so only for a 32-bit instruction. So a 16-bit instruction in the last halfword of a memory makes SERV read beyond it. This is harmless in ordinary memory. If the next address belongs to a device, the read can have an effect there, and if nothing ever answers at it, SERV stops. `bugs/rtl/run.sh` shows both fetches and the stop.
- For a step that is interrupted, SERV has already fetched the instruction (`thm_ack`). Sail takes the interrupt before it fetches. This matters only if a fetch has an effect in the system, or if nothing answers at the address: then SERV does not take the interrupt.

### CSRs that SERV does not have

SERV looks only at bits 6, 2, 1 and 0 of the address of a CSR. So an instruction for a CSR that it does not have, such as `misa` or `mhartid`, reads and writes one or two others (observation B). `serv_priv.sv` describes this for all 4,089 such addresses, and Theorem 1 proves that SERV does exactly that (`thm_reg`, `thm_pc`, `thm_csrfile`, `thm_csrs`):

| Bits 6, 2, 1, 0 | It uses | Examples |
|---|---|---|
| 0xx1 | `mtvec` | `misa`, `mvendorid`, `mimpid`, `time` |
| 1x00 | `mscratch` | `mip` |
| 1x01 | `mepc` | 0x741 |
| 1x11 | `mtval` | 0x743 |
| 1x10 | `mcause` | 0x742 |
| 0000 | `mstatus` | `mcycle`, `cycle` |
| 0010 | `mstatus` and `mcause` | `marchid`, `minstret` |
| 0100 | `mie` | `mhartid` |
| 0110 | `mie` and `mcause` | `mcounteren` |

- `rd` gets the OR of the two. `mie` reads as 0 here.
- The new value is made from this value, as for any CSR instruction, and is written to both. This also happens if CSRRS or CSRRC has x0 as its operand, so a read can change a CSR.
- **Theorem 2 leaves these steps out.** Sail does something else there, or raises an exception. So they are proved against our description only, and not against Sail. The output `Alias` of `serv_priv.sv` marks them. `chain_equiv.sv` proves that no access to one of the seven CSRs of SERV has this mark (`list`).
- The next step begins with any values in the registers and CSRs, and the PC is even (`inv_pc0`). That is all that Theorem 2 assumes about these. So every later step is compared with Sail as before, until the claim ends at a step of the table above.
- If an interrupt is taken instead of such an instruction, the step is compared with Sail. This is so for CSRs that SERV takes for `mtvec`, `mscratch` or `mcause`. For the others the claim ends.

### Memory maps

Sail needs a map that says where memory is, and has devices of its own in it. SERV has neither: every address goes to the bus. So loads, stores and fetches are compared with two maps.

| Map | No claim about loads and stores, because Sail has a device there | No claim about fetches |
|---|---|---|
| `sail.json` | 0x02000000-0x020BFFFF (timer), 0x0C000000-0x0C00001F (interrupt generator) | from 0x02000000 on: not executable in this map |
| the flat map of `config.py` | 0x01000000-0x0100001F (interrupt generator) | the same 32 bytes |

- Each address is ordinary memory in at least one of the two, so each single load, store and fetch is compared with Sail. A misaligned load or store traps at every address in both.
- No single map covers all addresses. So there is no one configuration of Sail whose run is compared with a whole program that uses the left-out addresses of both.
- In the flat map the hart has the ID 4095, because then Sail's timer device does not answer. For an access to `mhartid` nothing is compared with Sail. The other parts have the same export from Sail with both maps (`map`).

## What is assumed

`proof/assumptions.txt` lists every assumption with its reason, and a script compares it with the elaborated designs. Those on the surroundings of the core:

- The run begins with a cycle of reset. Reset does not begin in the cycle in which a division finishes, and the flag `div_ready` is 0 at power-up (error 6).
- The instruction memory answers only a request, and not in its first cycle (error 9). The data memory answers only a request.
- A load or fetch returns what the stores left there. The timer interrupt may change in any cycle.
- The memory ignores bits 1:0 of a fetch address. At a halfword address bit 1 is 1 in both fetches, and the core expects the whole word. For data these bits are always 0.

**Reset and the buses: a duty of the system.** A reset can interrupt an open fetch, load or store. The proof assumes that no answer to it comes after that reset, and that an old store no longer changes memory then (`env_iack`, `env_irdata`, `env_dack`, `env_drdata`). SERV cannot tell an old answer from a new one. In simulation of the unmodified RTL, a late answer after reset gave wrong register values or stopped the core; one during reset did no harm. So reset the memories together with the core, or hold reset until all old answers have come. One cycle can be too short, because a data request can still be there in the first cycle of reset.

The condition of each assumption is part of its text in the list. The script refuses an assumption that has another condition around it.

`core/needed.py` takes back one exclusion or assumption at a time, 19 in all, with a case for each of the errors 1 to 10. A claim then fails in simulation, and in the control nothing fails. For illegal instructions without an interrupt there is no case, because SERV does not claim to handle them.

## What the parts prove

| Part | What it proves |
|---|---|
| `proof/core` | Theorem 1, the claims `thm_*` above: the RTL does what the one-step description `serv_spec.sv` and `serv_priv.sv` says. By induction over one clock cycle, so for programs of any length. The MDU is replaced by a model that returns any result |
| `proof/units` | The RTL of the MDU gives the results of `mdu_result.sv`, if the core follows `mdu_rule.sv` (`step6_thm`), and it answers in the same cycles as the model (`step1_thm_ready`). `core` proves that the core follows the rule (`thm_mduhold`) |
| `proof/units/sail.sh` | Those results, and the expansion of compressed instructions, are those of Sail. It runs the script of `cv32e40p-v1`, with the `sail.json` and `table.sail` of that proof, not with those of SERV. The expansion has the same text in both proofs, which is checked first. The comparison asks only whether a 16-bit word does the same in Sail as its 32-bit form, and what MUL, DIV and REM return |
| `proof/sail` | Theorem 2, the assertions of the files `proof/sail/*_equiv.sv`: the one-step description does what Sail's `try_step` does, from any state that satisfies an invariant, which the step keeps. Each register of Sail has a claim; `uncompared.txt` lists the exceptions |
| `planted-bugs/run.py` | Tests with errors of our own. 63 in the RTL of SERV, each to be found by a claim of Theorem 1 in simulation, and by the induction. 21 changes of the statement: 12 that leave out more than it says, or say something else about a CSR that SERV does not have, to be found by the induction, by the list of assumptions or by a cover that cannot be reached any more, and 9 wrong connections of the MDU, to be found by `joint.py` or by the build |
| `planted-bugs/chosen.py` | 100 errors at places that a program chose, [below](#errors-at-places-that-a-program-chose) |
| other planted errors | 34 in the specification (`proof/sail/mutants.sh`), to be found by the comparison with Sail; 6 in the MDU (`proof/units/mutants.sh`); 4 in the expansion and the M results (`proof/units/sail.sh`) |

## Joints between the parts

A joint is a place where one part uses what another part proves. If the two sides do not say the same thing, every part can pass and the whole can still be wrong.

| Joint | What links the two sides | Checked by |
|---|---|---|
| **The model of the MDU and the core.** In `core` a model stands for the MDU | `joint.py` compares the bits of each of the 8 ports of the MDU with those of its partner at `serv_rf_top` | Script, on the design that the solver reads. It makes each connection wrong in turn, and has to notice. 9 planted wrong connections |
| **The model and the RTL of the MDU** | The same file `mdu_model.sv` is in both parts. `units` proves that it has the control of the RTL (`step1_control`, `step1_thm_ready`) | Solver |
| **The rule for requests to the MDU** | The same file `mdu_rule.sv`: `core` asserts it (`thm_mduhold`), `units` assumes it (`follow_rule`). `joint.py` compares what it watches | Solver and script. `core/check.sh` checks that the claims about requests do not depend on a result of the same cycle |
| **The result of the MDU** | `core` takes any result R (`env_mdu`) and proves that R reaches the register (`thm_reg`). `units` proves that R is that of `mdu_result.sv` for the operands at the ports (`step6_thm`). `thm_mdurule` proves that these are the operands of the instruction | Solver for each. That `env_mdu` and `step6_thm` speak about the same port and cycle: reader only. A mistake would hide a wrong result of the MDU |
| **The result of the MDU and Sail** | The same file `mdu_result.sv` in `proof/units`, in `proof/units/sail.sh` and in the part `muldiv` of `proof/sail` (`md_value`, `md_rd`) | Solver, with the same file on all sides |
| **Reset of the MDU** | `env_divreset` in `core` and `start_divreset` in `units` have the same condition | Reader only. A mistake would hide an error after a reset during a division |
| **The MDU in a system** | Theorem 1 connects it as `serv_refine.sv` shows. SERV's own wrapper `servile.v` is not part of the proof | Reader only: it has the same connections. A mistake there would make M instructions wrong in a real system |
| **The one-step description** | Both theorems read the same files, `serv_spec.sv` and `serv_priv.sv`. Theorem 1 compares them with the RTL (`thm_reg`, `thm_pc`, `thm_csrs`, `thm_mem`), Theorem 2 with Sail (`value`, `keep` and `eq_reg` for x1-x31; `next_pc` and `step_pc`; `step_csrs`; `same_st` and `st_data` for memory) | The files are the same. That each side gives the ports the same meaning: reader only. A mistake would hide a difference between SERV and Sail |
| **An instruction for a CSR that SERV does not have** | `core` proves what it does against `serv_priv.sv`; `step` leaves it out and starts again from the state after it | Solver for the RTL. That the description is not what the ISA says, and that Sail has a state for each one after it: reader only. A mistake would hide a wrong description |
| **Steps that are not covered** | `serv_rows.sv` and `serv_priv.sv` (`thm_covered`), and the table in this README | Solver for the two files. That the table says the same: reader only. A mistake would hide that the proof says less than this page |
| **Compressed instructions** | `serv_expand` has the text of `cv_expand` of `cv32e40p-v1`, which is compared with Sail there | Script, it compares the texts. That comparison uses the configuration of Sail of that proof, not ours. That this makes no difference for a 16-bit word: reader only. A mistake would hide a wrong expansion |
| **Configuration** | `serv_refine.sv` sets the parameters of `serv_rf_top`, and `sail.json` configures Sail | Solver, as far as it changes which instructions and CSRs exist (`decode`, `enabled`, `chain`) or what they do (`legal` and `csr` of `decode_equiv.sv`, `same` of `enabled_equiv.sv`, `list` of `chain_equiv.sv`). That the parameters are those that this page names: reader only. A mistake would hide that the proof is about another SERV than the page says, for example one without the multiplier |
| **Memory** | `core` follows one word at any address. `access` compares the address, byte enables and data of a single load or store with Sail (`same_st`, `st_data`, `eq_reg`, `trap_ram`) | Solver for each. That one word at any address stands for all words: reader only. A mistake would hide a store that changes a second word; `thm_xfer` and `thm_done` allow only one transfer |
| **From one step to the next** | `step` proves for the state after a step what the parts assume before it (`inv_out`, `inv_spec`) | A script compares each assumption with the list. That the part named there proves the same fact: reader only. A mistake would hide a state for which nothing is compared |
| **The next PC, a misaligned address, and the rest of an ordinary instruction** | `step` does not run Sail's fetch, loads, stores, jumps and arithmetic again. It assumes what they return: the size of the instruction (`fetch_size`), and for an instruction that is not SYSTEM the next PC, whether it traps, whether it is a store, and its address (`other`) | Other parts prove these facts: `fetched` and `word` of `fetch_equiv.sv`; `next_pc` and `retire` of `jump_equiv.sv` and `arith_equiv.sv`; `next_pc`, `retires`, `trap_ret` and `trap_cause` of `access_equiv.sv`; `mem_next` and `muldiv` of `decode_equiv.sv`; `md_value` and `md_rd` of `muldiv_equiv.sv`. That these together are what `step` assumes: reader only. A mistake would hide a wrong next PC or a wrong trap |
| **The instruction word** | In `core`, `thm_instr` builds the instruction from one or two words of the bus. `fetch_equiv.sv` compares it with a memory of 8 bytes that begins at the PC (`window`) | Solver for each. That the same bytes are at the same addresses on both sides: reader only. A mistake would hide that SERV runs another instruction than the one at the PC |
| **The interrupt line** | `core` samples the line in the cycle in which the instruction is accepted (`IrqQ`). In `step_equiv.sv` it is `mtimecmp <= mtime` of Sail | Solver for each: `thm_int`, and `eq_mip` and `step_csrs`. That the line and the comparison mean the same, and that this is the right cycle: reader only. A mistake would hide an interrupt that is taken too early, too late or not at all |
| **Any state before a step, every result after it** | Every register of Sail starts with any value, and the comparison fixes every result | Scripts and solver (`free_registers.py`, `determined.py`). That the reasons in `uncompared.txt` are right: reader only. A mistake would hide a register that is not compared |
| **Two memory maps** | The part `map` shows that the other parts have the same export from Sail with both | Script, it compares the exports |

`env_mdu` stands on the outputs of the model itself. No RTL lies between the unit and the place of the assumption: the way of the result through `serv_rf_top` is part of Theorem 1.

## Inputs and outputs

[proof/ports.txt](proof/ports.txt) lists every input and output of `serv_rf_top` and of the MDU, with the claims and assumptions that read it and with what is not claimed. Each run compares it with the ports of the RTL, and checks in the elaborated design that each claim named there depends on every bit of that port that it is named for, and that together they reach all its bits. The script follows single bits through wires, registers, multiplexers, sums and bitwise logic, and takes any other cell as a whole. So it notices if a claim no longer compares some bits of a port, such as bits 1:0 of an address, as `lists_test.py` shows for `thm_adr`, `thm_rstfirst` and `thm_iadr`. But behind a cell that it takes as a whole it can see a dependence where there is none. And it cannot see whether the claim says the right thing about the port. Planted errors test that: `data_low` and `fetch_low` for bits 1:0 of the two addresses.

- **Left out: a late answer on a bus after a reset** (`i_ibus_ack`, `i_ibus_rdt`, `i_dbus_ack`, `i_dbus_rdt`). The proof assumes that no answer to a request from before a reset comes after it, and that no old store changes memory then. To see to this is a [duty of the system](#what-is-assumed).
- **Gap: the clock.** No claim reads `clk` of the core and `i_clk` of the MDU. The proof has one cycle for each rising edge, and the build fails if a register uses the other edge.
- The value of an address, of data, byte enables, direction or operands without a request is not claimed.
- The cycle in which a request begins is not claimed, only that it comes in time (`thm_progress`).
- The address in FENCE and FENCE.I is not claimed, except that bits 1:0 are 0 (`thm_adr`).

## Values that the statement takes from the RTL

The specification machine computes the state by itself, but it takes 16 signals from inside the RTL. [proof/from_rtl.txt](proof/from_rtl.txt) lists each with what would show that it is wrong, and each run compares the list with the source. That includes the files that `serv_refine.sv` includes: they give names to many signals of the RTL for the helper invariants, and the script follows such a name if the specification uses it.

- **When an instruction begins, when it ends, and when its waiting ends.** `thm_ack`, `thm_done` and `thm_progress` fail if these cycles are wrong.
- **The instruction word.** `thm_instr` compares it with memory.
- **The registers and CSRs when the first instruction after reset begins, and `mtval` after an interrupt.** Nothing would show that these are wrong, because any value is allowed there. Both are in the list of differences from Sail above.

## Errors at places that a program chose

Authors plant errors where they already looked. So `planted-bugs/chosen.py` takes 100 places in the elaborated RTL of SERV at random, and changes one bit at each. The number and the seed of the random numbers were fixed before the first run. The RTL of the MDU is not among the places.

**92 of the 100 do harm, and the proof refuses each of them.** The induction fails, and a claim of the theorem fails in a random program from reset. The other 8 are harmless. [planted-bugs/chosen.txt](planted-bugs/chosen.txt) lists them, and each run proves it again. Seven of them the proof does not refuse. For the eighth, 78, the induction fails, but only at a helper invariant.

| Error | Why it is harmless | Every register and output is the same function as before |
|---|---|---|
| 4, 17, 20: a comparison of 2 or 3 bits with a constant, in which one bit is inverted if another is 1 | The comparison gives the same answer for every value | always |
| 91: a bit of a constant is inverted if another bit is 1, and that bit is 0 | Nothing changes | always |
| 18: more words are taken for a branch | No instruction of RV32IMC has such a word | unless bits 6:2 are 1xx10 |
| 34: more words are taken for LUI or AUIPC | No instruction of RV32IMC has such a word | unless bits 6:2 are 1x1x1 |
| 43: the value to be written to a CSR is 0 if funct3[1:0] is 0 | No CSR instruction has funct3 = 100 | unless funct3 is 100 and bits 6 and 4 are 1 |
| 78: FENCE and FENCE.I also shift bits 30:25 of the immediate | It changes only high bits of the address at which FENCE.I reads (error 7), and the statement does not compare these | not the same; see below |

- The SAT solver of Yosys proves the last column, without a certificate. For 18, 34 and 43 it proves the condition too: every word for which it holds is in the first row of the [steps that are not covered](#steps-that-are-not-covered), interrupted or not. So these three errors change only what the statement says nothing about.
- The condition is about the bits of the instruction that the decoder holds. The invariant `inv_dec` of Theorem 1 says that they are those of the instruction that runs. Before the first instruction after a reset they can be anything. That this does no harm follows from the induction, which passes with these errors.
- For 78 the whole theorem is proved for the changed RTL, by the first cycle and the induction. Eight helper invariants say less there about FENCE.I, and their texts are in `chosen.txt`. No claim and no assumption is changed.
- Error 52 was in this list until the statement was widened. A write to some CSRs that SERV does not have, such as `mip`, also writes MTIE. Now `thm_csrs` fails for it.
- Errors 64 and 83 need SB at a byte address of 1 modulo 4. No random program showed them at first. The programs now have a store and a load at every offset.
- Controls: error 7, which the induction finds, is not the same function; without its condition none of 18, 34 and 43 is; and if a part of the condition is left out, there is a word that is covered.

## Past bugs

**The test, with the proof of commit `c4609dc`: 34 of 39 caught from reset, 4 by the induction only, 1 harmful one missed.** With the present files 37 are caught from reset, 35 of them by a random program, and none is missed. The other two are R26, which is harmless, and R30. This is no longer a blind test for what was changed because of its result: the statement goes on after an instruction for `misa`, and the random programs have more resets. So the result of the test stays the one above.

Would the proof notice a real bug? To find out, another agent put 39 bugs that were fixed in the history of SERV back into `f200eb2`, with the proof of commit `c4609dc`. List, patches and predictions were frozen before the first run. Whoever wrote the proof had not seen the list, nor read the issues and the history of the core; [Weaknesses](#weaknesses) says what was seen.

| | Bugs |
|---|---|
| rows found in the history of SERV and its MDU | 91 |
| left out: only for a tool (26), not in this configuration (10), not in files that the proof reads (8), code that no longer exists (4), no wrong result (4) | 52 |
| **put back and run** | **39** |
| **missed** | **1** |
| caught from reset by a random program | 30 |
| caught from reset only by a program that was written for this bug | 4 |
| only the induction fails | 4 |

- **The miss does harm.** With the old decoder an access to `misa` also changes `mstatus` (R39), so a write to `misa` can enable interrupts. The statement ended at an instruction for `misa` then, until the next reset, so the proof said nothing about it. It was predicted. The statement now says what SERV does there, and `thm_csrs` fails in a random program.
- **R13 and R15, which only the induction showed, do harm.** They are registers that a reset does not clear. A failed induction does not show that a program goes wrong, so they do not count as caught. The random programs reset the core only about every 1,024 cycles. Since this test two runs reset it about every 64 cycles, and both bugs now make a claim fail in a random program. So the test is no longer blind for these two. Whether a random program meets such a cycle is a matter of chance: with slightly other resets the program for R13 did not show it in 300 instructions.
- **R30, which only the induction showed, does harm only from an unusual power-up state; otherwise it is harmless.** A program from that state makes `thm_reg` fail. Without the state the theorem is proved.
- **R26, the fourth of them, is harmless:** the theorem is proved for the RTL with this bug. [past-bugs/only_induction.py](past-bugs/only_induction.py) does both, for R30 and R26. [past-bugs](past-bugs/README.md#the-four-that-only-the-induction-showed) has the details of all four.
- R28 is among the 30, but it is harmless here: a claim fails through a side effect.
- Three of the 39 are also planted errors of this proof, R05, R10 and R37, so they say little.
- None of them is in the MDU: none of its commits corrects a wrong result.
- None of the 39 is one of the ten known errors, which were never fixed.
- Author and tester were two instances of the same AI.

[past-bugs](past-bugs/README.md) has the list, the patches, every result, and how to run it again.

## Review

AI agents that did not write the proof reviewed it twice on 2027-01-01, and looked at later changes four more times.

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

The agent of the second review looked at the changes made after it, and at the result of run 5 in [STATUS.md](STATUS.md#the-complete-runs). Its judgement is that the statement is justified, without conditions. It found no error in the theorem, in the statement or in the result of the run. It saw the files before the [changes after that run](STATUS.md#changes-after-run-5). It tested these again:

| Test | Result |
|---|---|
| The unmodified RTL | passes the first cycle and the induction |
| The claims end earlier than the table says | caught by `thm_live` |
| Two errors in the RTL that a weaker statement had hidden in the second review | caught by `inv_immd` and `inv_misal` |
| A wrong data request in the first cycle of a reset | caught by `thm_rstfirst` |
| The tracked word is only in the lower half of memory | noticed: `cov_word1` is not reached |

### Fourth look

It looked at the changes after run 5, as they were in commit `c4609dc`. Its judgement is that the statement is justified. It planted 24 errors of its own. The induction refused 22 of them, and the build 2. It found no new error of the RTL. The author then changed the following.

| Finding | What was done |
|---|---|
| The explanation of chosen error 18 was wrong: it is about branches, not about JAL | Corrected. The reasons for 18, 34, 43 and 52 are now proved, and not only simulated |
| The list of values from the RTL did not see a signal that reaches the specification through an included file | `from_rtl.py` reads these files too. The case of the reviewer is in `lists_test.py` |
| The list of ports did not notice if bits 1:0 of the addresses were taken out of `thm_adr`, `thm_rstfirst` and `thm_iadr` | `ports.py` follows single bits. All three cases are in `lists_test.py` |
| Three rows were missing in the table of joints, and the row on the configuration did not say what a mistake would hide | Added, with the names of the claims |
| The README did not name all parameters, nor that an interrupted instruction has already been fetched, nor how the two requests overlap | Added |
| No random program showed six of its errors. Five of them were refused only by a helper invariant; for the sixth, the late interrupt line, `thm_int` failed too | The programs also use x1, C.ADDI16SP and C.BNEZ, resets of 1 to 4 cycles, and several results of the MDU. The six are among the planted errors, and a claim now fails in simulation for each |

### Fifth look

It was made at commit `6f14e6d`, by the agent of the fourth look. It found the statement justified. The findings of the fourth look are corrected in the files. Statement, assumptions and invariants are the same as in `c4609dc`: the files for the solver are identical except for paths.

| Test in the fifth look | Result |
|---|---|
| The build, the list of assumptions, `lists_test.py` and `bugs/rtl/run.sh` (83 cases) | all passed |
| Nine wrong lists and sources of its own | Six were refused. One that was not was a gap in `from_rtl.py`, which is closed since. The other two are the known limit of `ports.py`, under [Weaknesses](#weaknesses) |
| Five planted errors of its own | The induction refused all. The random programs showed three |

In its fourth look, at `c4609dc`, this agent ran the first cycle, the induction and the 42 covers, `proof/units/check.sh`, `joint.py` and `lists_test.py`.

In neither look did it run the complete check, the certificates of Theorem 1, `proof/sail`, `proof/units/sail.sh`, `needed.py`, the `mutants.sh` scripts, or `run.py` and `chosen.py` as a whole. It did not repeat the past-bugs test, nor check whether its list of bugs is complete.

### Sixth look

It was made at `5799fe0`, by the same agent, and looked at the [changes after run 6](STATUS.md#changes-after-run-6). It found the statement justified.

- It planted 15 errors of its own. All were refused by the induction or by the comparison with Sail. Simulation showed harm for each of the 14 in the RTL.
- It wrote a model of its own of the CSRs that SERV does not have. This agreed with the unmodified RTL in 120,360 simulated steps, 47,439 of them for such CSRs.
- A SAT check of its own showed that the statement only became wider.
- It found that the README did not say what the proof assumes about late bus answers after a reset. This is now under [What is assumed](#what-is-assumed). It also found a limit of `from_rtl.py`, which is under [Weaknesses](#weaknesses).
- It did not check the complete run, the certificates, the other parts of `proof/sail`, `proof/units/sail.sh`, and 93 of the 100 chosen errors.

### What the reviews did not check

- No reviewer has seen the result of the [complete run](#running-it), which ended after the sixth look. No reviewer has read the texts that were changed after that look.
- No reviewer made the complete run or the certificates of Theorem 1 and of the comparison with Sail.
- Of the comparison with Sail the reviewers ran only the part `step`, in the second review with exports of Sail from an earlier run. They did not run the other parts of `proof/sail` or the classes of `proof/units/sail.sh`.
- In the second review `planted-bugs/run.py` was run only for its control, on a changed copy, and `proof/sail/mutants.sh`, `proof/units/mutants.sh` and `proof/units/sail.sh` not at all. The reviewer planted errors of its own instead. It did run `bugs/rtl/run.sh`, and saw all 37 cases.
- The third look did not run again `needed.py`, the planted errors as `run.py` runs them, all 42 covers, any certificate, the MDU or any part of the comparison with Sail.
- The [fifth](#fifth-look) and the [sixth look](#sixth-look) say what they did not run, the fifth also for the fourth.
- The logs of the first two reviews show no check of the translators and scripts named under Trust below, and no run on another machine.

## Weaknesses

- **Review.** By AI agents only. [Review](#what-the-reviews-did-not-check) says what they left out.
- **One run, one machine.** The complete run of the present files has passed once, from a clean copy on one Mac. Nobody has made it on Linux.
- **Late bus answers after a reset** are left out by assumption. They can give wrong results or stop the core, and the system has to prevent them ([What is assumed](#what-is-assumed)).
- **The list of values from the RTL.** `from_rtl.py` does not see some values, for example one that reaches the specification through a function with `return`, or through a nested concatenation on the left side of an assignment. Of 35 new wrong inputs it let 13 pass. Nothing is hidden in the present files: a new script, which reads or refuses every form, finds the same 16 signals. It is being tested and is not here yet.
- **The list of ports.** `ports.py` takes some cells as a whole, for example comparisons with a constant and shifts, as [Inputs and outputs](#inputs-and-outputs) says. Behind them it can miss that a claim no longer reads a bit.
- **Random programs.** They have every instruction of RV32IMC, but not each in every situation. 32-bit loads and stores have every byte offset. Some 16-bit instructions have few immediates: C.LW and C.SW only offset 0, C.ADDI4SPN, C.ADDI, C.SLLI and C.J only one, and C.LI two.
- **Joints.** Where the table above says "reader only", the reader was the author, an AI.
- **Assumptions.** The list compares the text of each assumption, not the definitions of the signals in it. The covers show that single bits of the free inputs are free, not that all combinations are.
- **Conditions.** `thm_live` guards `Live`, the condition before all claims, but not the other conditions before some of them, such as `Idle`; the reviewer expects the helper invariants to catch an error there, but that was not tested.
- **What the author saw.** After the errors were found, the author read the configuration of ACT for SERV, which names some known errors of this version. Then another agent compared the errors with the tracker of SERV and told the author which ones were already reported (1, 4 and 5), with the numbers, the titles and a short description of these issues and of the proposed fixes. The author has not read the issues, pull requests, changelog or history of SERV. The result of the past-bugs test was read only after it was final, and so was the remark that the author of SERV accepts observation B.
- **CSRs that SERV does not have.** An instruction for one is compared with our description only, and not with Sail, which does something else there. So a mistake in that description, for which the RTL is the only model, would not be noticed as a difference from the ISA. If an interrupt is taken on one that SERV takes for `mstatus`, `mie`, `mepc` or `mtval`, the claim ends until the next reset.
- **Resets in simulation.** A register without a reset was found by the induction, but not by the random programs, until the past bugs showed it. The programs are tests: other bugs can need a cycle that they do not meet.
- **No sample test** of the exported Sail against the stock simulator with this `sail.json`. `cv32e40p-v1` has one for its own configuration.
- **Trust.** The translators (Yosys, yosys-slang, Sail's export and the scripts that repair it) are not verified, as in `cv32e40p-v1`.
