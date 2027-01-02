# CV32E20 (cve2) does what the Sail RISC-V model says

**Result.** The complete check passed on ARM Linux, with the proof files of commit `d8b9430` (2027-01-01): 272 steps passed, 37 proofs were accepted by a verified checker, and nothing failed.
It proves that the RTL of `cve2_top` runs programs of any length as the Sail RISC-V model 0.17.1 does, with any bus timing, bus errors, and interrupts at any time. Fast interrupts are not compared with Sail, which has none, but with our own description.
The files of the model are the official ones, unchanged. Scripts replace parts of their text for the proof, such as the memory and the functions for devices, and repair the export to SystemVerilog.
No error of the RTL was found.

- **RTL.** Commit `48e6c278868278fe24e8f7d7bfd7a1dff4d10e8e` of [CV32E20](https://github.com/openhwfoundation/cve2), unchanged. The repository has no release, so this is the state of its branch `main` on 2026-12-07 (UTC).
- **Versions.** "What was compared" has the exact commits, dates and tools.
- **Configuration.** RV32IMC, machine mode, no PMP, no B extension. These are the default parameters of `cve2_top`: `RV32E` and `XInterface` are 0, `RV32M` is `RV32MFast`, `MHPMCounterNum` is 10 and `MHPMCounterWidth` is 40.
- **Limits.** Debug mode, the non-maskable interrupt and the values of the performance counters 3-31 are not covered. Fast interrupts are not compared with Sail. "What is not covered" has the full list.
- **Author.** An AI (Claude) wrote this proof under the direction of a human. No outside expert has reviewed it yet.
- **Credit.** CV32E20 comes from lowRISC's Ibex, which has its own [formal proof against Sail](https://github.com/lowRISC/ibex/tree/35c95d7a1324/dv/formal). The author of this proof studied it first and borrowed a few invariants. [A comparison of the two proofs](comparison-with-ibex.md) says what each one covers.

## What was compared

| | RTL | Specification | Its configuration for this core |
|---|---|---|---|
| Repository | [openhwfoundation/cve2](https://github.com/openhwfoundation/cve2) | [riscv/sail-riscv](https://github.com/riscv/sail-riscv) | [riscv/riscv-arch-test](https://github.com/riscv/riscv-arch-test) |
| Branch | `main` | `master` | `act4` |
| Tag | none | `0.17.1` | none |
| Commit | `48e6c278868278fe24e8f7d7bfd7a1dff4d10e8e` | `23337e32c831e3cb569f5c3ffd7e3bfea1c62524` | `56719623b41db23b553ce2f0bf0864bd2cd1b578` |
| Date of the commit | 2026-12-07 | 2026-12-08 | 2026-12-08 |
| Used | `rtl/` and two directories of `vendor/lowrisc_ip`, unchanged | `model/`, unchanged; its export is repaired, see "Weaknesses" | `config/cores/cve2/cv32e20/sail.json`, copied to `proof/sail/` |

The reported run ended on 2027-01-01. The tools are those of [CV32E40P](../cv32e40p-v1/README.md#what-was-compared) on ARM Linux, installed by `install-tools.sh`, and also SymbiYosys (`sby`) and `slang` from the same OSS CAD Suite.
`check.sh` prints all versions in its first lines (`SOURCE`, `RUN` and `TOOL`). It fails if one of the two sides is another commit or was changed.

## The statement

From reset on, for a program of any length and any timing of the buses and interrupts, under the assumptions below:

> The core retires or traps instructions one at a time, in program order. After each one, x1-x31, the program counter, the CSRs and every word of data memory are what Sail's `try_step` gives from the state before it.
> Each load or store makes its bus transfers, in order, with their address, byte enables, direction and data, and no other data transfer is made.
> If the bus answers a fetch, load or store with an error, the core takes the access fault that Sail takes.
> Between two steps the core uses at most 52 clock cycles in which it does not wait for the environment.

The proof has two theorems. **Theorem 1, RTL vs. One-Step:** the core does what a machine does that executes one instruction at a time (`proof/core/cve2_spec.sv` for instructions, `cve2_priv.sv` for CSRs and traps).
**Theorem 2, One-Step vs. Sail:** each step of that machine is a step of Sail, with the exceptions listed under "Where Sail and the core differ by choice".

These are the claims of Theorem 1:

| Claim | Where |
|---|---|
| x1-x31, PC, and the CSRs of machine mode with `mcycle`, `minstret` and `mcountinhibit` are those of the machine | `core/cve2_refine.sv` |
| Each instruction is what memory holds at its address, or held since the last FENCE.I; bus errors in either half of it trap | `thm_fetch` |
| Each load and store makes its transfers, in order, with the right address, byte enables and data, also when it crosses a word, and nothing else makes one | `thm_xfer`, `thm_adr`, `thm_wdata`, `thm_count`, `thm_nospare` |
| Traps, interrupts, MRET and WFI | `thm_trap`, `thm_int`, `thm_nowint`, `thm_mret`, `thm_wake` |
| Between two steps of the machine at most 52 cycles pass that are not a wait for the environment | `thm_progress` |
| At most one branch of each unique case matches | `thm_unique_*`, `assertpmux`, `unique.txt` |
| MUL, MULH, MULHSU, MULHU, DIV, DIVU, REM, REMU give the result of `units/mdu_result.sv` for all operands, a multiplication after 3 or 4 cycles and a division after at most 37 | `units/md_equiv.sv` |
| The latch-based `cve2_clock_gate` in front of a flop does what an enable on the flop does. This is an induction over 4 time steps, which are shorter than a clock cycle; all other inductions here are over one step | `units/gate_equiv.sv` |

## Running it

Install the tools as [the main README](../../README.md) says, and put them on `PATH`. Then, in this directory:

```bash
./fetch-rtl.sh                                                # the unmodified RTL, into the directory cve2
./check.sh ~/riscv-sail-tools/sail-riscv ~/cv32e20-out 2     # sail-riscv 0.17.1, the output directory, jobs
```

The check ends with `ALL STEPS PASSED` and exit code 0 only if every step passes. Do not use an output directory with other files: the check deletes its own old results there.
For a first try, `PARTS=core proof/check.sh` with the same arguments runs only the core part of Theorem 1, and says at its end that this is not the whole.

| Variable | Effect |
|---|---|
| `MUTANTS=1` | also breaks the RTL and the specification in many ways and checks that this is noticed. Takes hours more |
| `LIMIT=<seconds>` | the time limit of each solver run or export. The default of `check.sh` is 40000 |

## What is not covered

- Debug mode and the non-maskable interrupt; other parameters, `XInterface` = 1 among them.
- `mhpmcounter3`-`31`, their high halves and `mhpmevent3`-`31`: the values read are not claimed. An access disturbs nothing else.
- Trigger CSRs and `secureseed` are custom; the specification has their constant values. Fast interrupts have no counterpart in Sail.
- A load or store that goes on from address 0xFFFFFFFF to 0 is proved against the specification, not against Sail.
- Errors of Sail: where Sail and the manual differ, this proof follows Sail.
- Outputs: `outputs.txt` lists every output of `cve2_top` with its claims and with what is not claimed about it. `check.sh` compares it with the ports and prints the gaps. The largest: which words are fetched ahead, that the core really goes to sleep on WFI, that `core_sleep_o` is 0 before the core has started, and `crash_dump_o` during a trap or an unfinished load or store.
- Asynchronous interrupts, clock-domain crossings, power and timing.

## What is assumed

`assumptions.txt` lists every constraint in the netlists that the solvers read, with its reason and who meets it; `check.sh` fails if the netlist has one more or one less. In short: the run starts in reset; bus answers come after their grant, in order; a fetch address always or never fails; memory returns what the core stored there; `hart_id_i` and `boot_addr_i` are constant; `debug_req_i` and `irq_nm_i` are 0. For the clock gate: its enable is stable while the clock is low, and since `irq_*_i` and `test_en_i` reach the enable without a flop, the integrator has to make them synchronous to `clk_i`.

| Input of `cve2_top` | In the proof |
|---|---|
| `clk_i` | the clock, or its enable behind the clock gate |
| `rst_ni` | low in the first cycle, then free: reset may come again at any time, if the memory then forgets its open transfers |
| `boot_addr_i`, `hart_id_i` | any constant |
| `debug_req_i`, `irq_nm_i` | 0 |
| `instr_rvalid_i`, `data_rvalid_i` | one answer for each grant, in order, at least a cycle later |
| `instr_rdata_i`, `instr_err_i` | as memory has it, see above |
| `instr_gnt_i`, `data_gnt_i`, `data_rdata_i`, `data_err_i` | free in every cycle |
| `irq_software_i`, `irq_timer_i`, `irq_external_i`, `irq_fast_i`, `fetch_enable_i`, `test_en_i` | free in every cycle |
| `dm_halt_addr_i`, `dm_exception_addr_i`, `ram_cfg_i`, `x_issue_ready_i`, `x_issue_resp_i`, `x_result_valid_i`, `x_result_i` | free in every cycle; they have no effect on what is claimed |

No input is tied off or left open (`ties.txt`, checked on the netlist).

## What is proved about Sail

`sail/` and `units_sail/` prove that one step of the machine is one step of Sail: Sail's `try_step`, exported to SystemVerilog, gives the same x1-x31, PC, CSRs and memory accesses from every state that satisfies an invariant, for every instruction word.

| Part | Compares with the official text |
|---|---|
| `decode` | which of all 2^32 words are legal, and the class of each |
| `units_sail` | each compressed instruction with its expansion; the results of MUL, DIV and REM |
| `arith`, `jump`, `muldiv` | results, targets and the next PC of the instructions that make no access |
| `access`, `fetch` | loads, stores and fetches: address, bytes, data, access faults. `_flat`: with the second memory map |
| `step` | CSR accesses, traps, MRET, WFI, interrupts, counters |
| `chain` | which of the 4096 CSR addresses exist |
| `enabled`, `map` | our table of the extensions that are on; that the other parts have the same export with both maps |
| `reset` | the state after Sail's own `reset()`, by its interpreter |

`sail/samples.sh` is a test, not a proof: random programs on the unmodified simulator of sail-riscv, with traps, interrupts, compressed and misaligned instructions and access faults of every kind below. The specification has to agree with every step. It would show an error of the export, or in our Sail text, that both sides of a proof share.

### Bus errors

Sail has no bus. It raises an access fault from its memory map, from PMP, or when a memory-mapped device refuses an access. We use the last one: `extract.py` lets the official functions for devices (`within_mmio_readable`, `within_mmio_writable`, `mmio_read`, `mmio_write`) also refuse every part of an access that lies in a word which the bus answers with an error, with the same result as the official CLINT gives for an offset that it does not have. Which words fail is free. Everything after that is Sail's.

Compared with Sail, for a load, store or fetch in which either word, both or none fail:

- that it traps, and the cause: 5, 7 or 1;
- `mtval`: the address of the part that failed first. For an access in two words that is its start, or the start of the second word if only that one fails; for an instruction in two words the PC, or PC + 2;
- `mepc`, `mstatus`, the next PC, that no register is written and that `minstret` does not count;
- that a store whose second word fails has written its bytes of the first, and one whose first word fails has written nothing according to Sail;
- that a fetch does not fail for the half after a compressed instruction, and that nothing else changes.

Still our own text (`core/cve2_refine.sv`):

- that an error is the answer `data_err_i` or `instr_err_i` to a transfer of that instruction, and that fetches of one word always or never fail;
- that the core makes the second transfer of a load or store also when the first has failed. So a store can write its second word, where Sail stops. The ISA allows it: the parts of a misaligned access may take effect separately, also if another one faults ("a portion of a misaligned store that passes the PMP check may become visible, even if another portion fails the PMP check", privileged manual; "may succeed before an access-fault exception occurs");
- what a failed transfer leaves in memory: each of its bytes, old or new. The core does not depend on it.

In ACT's map Sail refuses an access that lies in two of its regions as a whole and reports its first address; the ISA asks for the address of the part that faults. These accesses are compared with the flat map.

### Where Sail and the core differ by choice

`step` and `chain` state each of these exactly, so there are no others. The ISA allows both.

| Case | Sail | Core | In the comparison |
|---|---|---|---|
| `mcause` written with a code that Sail does not know | keeps the old value | stores bits 31 and 5:0 | Sail's value is the old one, everything else is equal |
| `mcountinhibit` bits 31:13 | 0 | read as 1; no such counters | bits 12:0 are equal, and what is stored |
| `mie` and `mip` bits 31:16, for platform use | 0 | the fast interrupts | bits 15:0 are equal; steps in which one is taken, or ends a WFI, are left out |
| `mhpmcounter3`-`31`, high halves, `mhpmevent3`-`31` | registers | registers of the core | the value read is not compared; everything else is, also after a write |
| 0x7A0-0x7A3, 0x7A8, 0x7AA (trigger CSRs), 0x7C1 (`secureseed`) | illegal instruction | exist | steps that access them are left out |
| First `mcountinhibit` | 0 | 0xFFFFFFFD, the counters are stopped | not compared |
| First `mtvec` base and PC | 0, and set by the platform | from `boot_addr_i` | not compared |
| WFI | waits, and stops after a limit | waits for an interrupt that is enabled in `mie` | the wait, the wake-up, and the end at the limit as a further possible step |

No other CSR address exists in only one of the two. `mtvec` needs no line: ACT's file says that only vectored mode exists, with 256-byte alignment, as in the core.

### What stays our own text

- Fast interrupts: that they come before the standard ones, the lowest first, with cause 16 + n.
- The constant values of the trigger CSRs and of `secureseed`, and that writes to them have no effect outside debug mode.
- `mcycle`: Sail counts cycles outside of `try_step`; `step` compares reads and writes, and `core` that it counts the cycles of the core's gated clock.
- FENCE.I and what a fetch may return before it, the order of the transfers, the bound on progress.

### Memory maps

`sail/sail.json` is ACT's file for this core, `config/cores/cve2/cv32e20/sail.json` of riscv-arch-test at commit `56719623b41d`, unchanged. The simulator accepts it. Where it does not fit the RTL:

- Its memory map: executable memory below 0x02000000, I/O without execution up to 0x0FFFFFFF, nothing above, a CLINT at 0x02000000-0x020BFFFF and an interrupt generator at 0x0C000000-0x0C00001F. The core has no map; it sends every address to the bus.
- The hart ID is 0. The core has `hart_id_i`. `step` holds for any value.
- The differences by choice in the table below, for which Sail has no option, or the file does not use one.

The second configuration, `config.py flat`, is for the addresses that ACT's map leaves out: all 4 GiB are one region with the attributes of ACT's first one, the hart ID is 4095, to which Sail's CLINT does not answer, and the interrupt generator is at 0x01000000. The simulator accepts it too. So each address is ordinary memory in at least one of the two; only a load or store that goes on from 0xFFFFFFFF to 0 is refused by Sail in both and compared in neither. A program below 0x02000000 follows Sail with ACT's map from the first step to the last, and one that does not touch the generator at 0x01000000 follows Sail with the flat map. In any other program each step is compared under one of the maps. For the export, `num_triggers` is 1 instead of 0 in both, because the backend cannot make an empty vector; Sdtrig is off.

## What you have to trust

1. Yosys with yosys-slang and its SMT2 and AIGER output; `setundef -anyseq`, which makes every undefined bit free; `SYNTHESIS` being defined, which removes simulation code from the RTL; `core/ungate.py`, whose theorem is proved but whose edit of the netlist is not.
2. Sail's export to SystemVerilog, with the repairs in `common/sail_sv.py`, and what `extract.py` and `decode.py` take out of the official text; `decode` proves that no clause left out matches a word. `samples` tests all of it.
3. Our Sail text that stands for what another part proves: `step.sail`, `data.sail`, `memory.sail`, `access.sail`, the refusal of words by the bus in `extract.py`, and `begin.sail` and `step*.sail` in `units_sail/`.
4. The solvers, but none alone. Every formula of `core`, of `sail/`, of the clock gate and of the 18 classes of compressed instructions, and the unit steps `width_`, `split1_`, `assertpmux`, `long0_`, `div1_` and `div2_`, have a second proof from CaDiCaL that the verified checker `cake_lpr` accepted (CHECKED); for these only the encoding into clauses is trusted (AIGER, `common/induct.py`). The other unit steps, and MUL, DIV and REM against Sail with their two lemmas, contain products or quotients, or took too long; two or three different solvers agree on each. Bitwuzla and z3 agree that the comparisons of `sail/` leave out no register (`determined.py`). Bitwuzla alone finds the covers, which only show that something is left to prove.
5. Sail's interpreter for `reset()`, and the steps on paper: "How the steps join", the argument about the circle above, and that one tracked word of memory, which the core cannot tell from the others, stands for all.

## Joints between the parts

The proof is made of parts, and each part is checked by itself. A *joint* is a place where one part uses what another part proves. If the two sides do not say the same thing, every part can pass and the whole can still be wrong.
The last column says what checks that the two sides fit: a solver, a script, or only a reader. An AI has read these places. No outside expert has.

| Joint | What links the two sides | Checked by |
|---|---|---|
| **Multiplier and divider.** The core proof replaces `cve2_multdiv_fast` by a model that returns any result after any time up to cycle 36. | One file, `core/md_protocol.sv`, says what the core gives to the unit in each cycle. The core proof asserts it, the unit proof assumes it, and proves that the RTL then meets the model (`units/md_equiv.sv`). | Solver, with the same file on both sides. `solver_files.py` checks that each assumption of the units is proved, `feedback.py` that no promise depends on a result of the same cycle, and `ex_params.sv` that the block has the same settings in both proofs. |
| **M results and Sail.** | The RTL and Sail are both compared with `mdu_result.sv`. | Solver, with the same file on both sides. |
| **Clock gate.** The core proof turns the gated clock into an enable. | `gate_equiv.sv` proves this for one flip-flop. `ungate.py` does it for all of them in the netlist. | Solver for the one flip-flop. That the edit is what was proved: reader only. |
| **The one-step description.** | Both theorems read the same files, `cve2_spec.sv` and `cve2_priv.sv`. | The files are the same. That each proof connects the ports with the same meaning: reader only. |
| **Bus errors.** | Both proofs use the same module `cve2_fault` to say which word failed. | The file is the same. That "the bus answers with an error" and "a device of Sail refuses" mean the same: reader only. |
| **From one step to the next.** | `step` proves again for the state after a step what the parts assume before it. | A script checks that no assumption is missing from the list. That the named part proves the same fact: reader only. |
| **Any state before a step.** | Every register of Sail has to start with an arbitrary value, except those that only the configuration sets. | Script, on each netlist (`free_registers.py`). |
| **Every result of a step.** A comparison could say nothing about some register of Sail. | `determined.py` replaces Sail by a box with any results, keeps only what the comparison has proved about them, and then these results must be fixed. `uncompared.txt` lists the exceptions, each with its reason. | Two solvers, for each comparison. That the reasons are right: reader only. |

### How the core and its multiplier fit together

The core is proved with a model in place of `cve2_multdiv_fast`, whose outputs are arbitrary, except that `valid_o` comes in cycle 36 at the latest (`core/multdiv_model.sv`), and with an enable on each flop behind the clock gate (`core/ungate.py`). `units/` proves that the RTL does what these two stand for.

The unit is not proved alone: `units/md_equiv.sv` holds the RTL of the whole EX block, with the ALU whose adder the unit shares, behind the same clock enable. It relies on these signals of the ID and EX stages, and the core proof provides each of them:

| What the unit relies on | Claim of the core proof |
|---|---|
| `mult_en_i`, `div_en_i`: an operation is not given up before `valid_o` | `thm_mdhold` |
| `multdiv_operand_a_i`, `multdiv_operand_b_i` and the instruction do not change during an operation | `thm_mdsame` |
| the operands are the values of rs1 and rs2 | `thm_md` |
| `mult_en_i`, `div_en_i`, `mult_sel_i`, `div_sel_i` fit the instruction and each other | `thm_mdsel` |
| `multdiv_operator_i`, `multdiv_signed_mode_i` fit the instruction | `thm_mdop` |
| `alu_operator_i` is ADD while the unit is selected. The operand muxes of the adder are unique cases, so a subtraction would overlap with the unit | `thm_mdalu` |
| the registers `imd_val_q` of the ID stage take what the EX block writes, and nothing else | `thm_imd` |
| the result is used only in the cycle of `valid_o` | `thm_mddone` |

All other inputs of the EX block are free in the unit proof. The first six are one file, `core/md_protocol.sv`: the core proof asserts its statements and the unit proof assumes the same ones. `common/solver_files.py` checks that every statement which a unit step assumes is proved by the core or by another step, and that no step needs itself.

Why the two proofs do not lean on each other in a circle: take a run of the real core, and give the free outputs of the model the values of the RTL unit, cycle by cycle. This is a run of the core with the model as long as `valid_o` keeps to its limit. The unit proof shows that it does in a cycle if the promises held up to and including that cycle. The core proof gives the promises in a cycle from the run before it, because no output of the unit reaches a signal of the promises without a flop between, which `core/feedback.py` checks on the netlist. So both hold in every cycle, by induction over the cycles.

### How the steps join

1. The first state. `reset` shows that Sail's `reset()` gives machine mode, 0 in the registers and CSRs of the machine, except those in the table, and what the invariant asks of the rest (`misa`, `mstatus`, ...). `core` shows that the core starts there.
2. One step. `step` runs the official `try_step` with stand-ins for what the other parts compare: `fetch` returns an arbitrary word, or an access fault; an instruction that is neither SYSTEM nor a CSR access retires with an arbitrary next PC, or ends in the access fault of a load or store. `fetch`, `access`, `arith`, `jump` and `muldiv` prove that the official functions return exactly such a result, with the values of the specification, and change nothing else. `decode` proves which words the stand-ins get.
3. Every later step. `step` shows that the invariant holds again, for Sail's state and for the machine's, also where they differ by choice. After such a step Sail is taken to continue from the core's state, which is a legal one.
4. The core. `core` proves that the pipeline makes the steps of the machine. Its induction uses the invariant of the machine's own state, not of Sail's.
5. The machine's inputs in `core` are the ones that `step` leaves free: the word, the interrupt lines, `FetchErr`, `FetchErr2`, `AccErr`, `AccAdr`, the M result, the value of a counter, the hart ID. `AccErr` and `AccAdr` come from `cve2_fault` in both, and `FetchErr` and `FetchErr2` are formed alike in `thm_fetch` and in `fetch_equiv.sv`.

## Weaknesses

- **No outside review.** An AI wrote the statement, the proof and this text. No outside expert has checked them.
- **The Sail side is repaired.** The export of Sail 0.20.3 has errors, and scripts repair the generated text, with links to the issues (`common/sail_sv.py`). An error in a repair could hide a difference. The sample test checks this with random programs only.
- **Bus errors go through Sail's devices.** Sail has no bus, so `extract.py` lets its device functions refuse an access. This is a change of the Sail text, not the official model alone.
- **The translators are not verified.** Yosys and yosys-slang read both the core and the exported Sail. An error there could hide a difference.
- **Some steps have no certificate:** some on multiply and divide, and the check that no register of Sail is left out. They rest on two or three solvers that agree.
- **Some joints and arguments are checked only by reading.** The table above lists them.
- **The proof fits only this RTL.** The invariants name internal signals of this exact version.
- **The check of the assumptions has a gap.** It compares the text of each assumption with the list, but not the condition of an `if` around it.
- **Reset and the bus.** If the core is reset while a bus transfer is open, the memory has to forget that transfer too. The proof assumes this: an answer that still came after the reset is excluded. In simulation, a core that was reset alone took such late answers for its own and ran wrong. Whoever builds the system has to take care of it; it is not counted as an error of the RTL.
- **Sleep after WFI.** Nothing claims directly that the core waits at a WFI and does not go on with the next instruction. An AI that did not write the proof found this and the point before on 2027-01-02. In a trial, a claim for it passed with the unchanged core.
- **Newer rules of `AGENTS.md` are not met yet.** The run compares a list of the outputs, with the claims about each, with the ports of the core. For the inputs there is only the table above, which no script compares. There is no list of the values that the description takes from the RTL, and no planted bugs at places that a program chose.

## Times

The complete run took 1 h 23 min of wall time and 1 h 26 min of CPU time, with 1 job on a free GitHub runner with ARM Linux. The largest process used 7.8 GB. The first try takes 7 to 20 minutes with the installation of the tools; it passed on x86-64 Linux, ARM Linux and macOS.

| Part | Result | Wall time |
|---|---|---|
| `core` | first cycle, induction, covers, certificates, lists | 201 s |
| `units` | multiplier and divider: every step with a certificate or two solvers; clock gate | 46 s |
| `units_sail` | expansion of compressed instructions, products and quotients against Sail | 1,347 s |
| `samples` | test on the simulator of sail-riscv | 20 s |
| `sail` | ten parts with the ACT map, `access_flat` and `fetch_flat`, and the comparison of the exports for the two maps | 3,293 s |
| joints | inputs of the units, no feedback, and every assumption in 143 designs is listed or proved; 1,283 of these are assumptions that another step proves | 67 s |

## Planted bugs

`core/mutants.txt` and `units/mutants.txt` hold our own bugs, one place each. RESET: a claim fails in a run from reset. INDUCTION: only a proof step fails. MISSED: nothing fails, and the check fails. A control runs the unchanged RTL in the same narrowed environment. The searches look at one step, so the step in a result need not be the first with a failure. They have a limit of 4 hours of wall-clock time, far more than any needs, so that a loaded machine does not turn a result into INDUCTION. The controls of the core pass by induction, for every depth, except the one with `thm_wakes`, which checks each step up to 40. The controls of the multiplier and divider repeat the search, at the same step; that the unchanged unit is right is what the proof shows.
The two bugs that let the core sleep on, `wfi_wake` and `sleep_clock`, are found in 40 steps by `thm_wakes`, a tighter limit for one fixed program. `sleep_progress` is the bug of `sleep_clock` again, with `thm_progress` as the only claim about it: that fails from reset too, at step 74.

`sail/mutants.sh` has 45 bugs in the specification itself. The comparison with Sail has to catch each one (CAUGHT), after the unchanged specification has passed the same part.

| Where | Planted | Caught | Missed |
|---|---|---|---|
| RTL of the core (`proof/core/mutants.txt`) | 44 | 44, all from reset | 0 |
| RTL of multiplier, divider, clock gate (`proof/units/mutants.txt`) | 22 | 22, all from reset | 0 |
| specification (`proof/sail/mutants.sh`) | 45 | 45, by the comparison with Sail | 0 |

All of this is with the proof files of the reported run, on 2027-01-01. The 26 controls of the RTL bugs pass, and the unchanged specification passes every part.

## Past bugs

Would the proof notice a real bug? To find out, errors that were fixed in the history of this core were put back into the proved version. List, patches and predictions were frozen before the first run.
Whoever wrote the proof did not look at the issues and the history of the core.

| | Fixed in cve2 | Inherited from Ibex, and fixed there from 2020 to the fork |
|---|---|---|
| found | 23 | 68 |
| left out: outside the statement | 12 | 51 |
| left out: without a wrong result, or without a place in the present code | 1 | 8 |
| **put back and run** | **10** | **9** |
| caught from reset | 9 | 9 |
| missed | 1 | 0 |

- **The miss** is [cve2 issue 121](https://github.com/openhwfoundation/cve2/issues/121). The statement is too weak for the output `core_sleep_o`: it allows 1 before the core has started. The miss was predicted. No instruction gives another result.
- 6 of the 19 are simple decoding bugs, which one instruction shows. Two others are nearly the same as planted bugs, so they say little.
- The test has one bug of the pipeline and one of the bus, and none about a hang, a lost instruction or forwarding. It has none in the multiplier, the divider or the clock gate. Most of the hard bugs in the history need the writeback stage, debug mode, PMP or the instruction cache.
- The author of the proof had read lowRISC's formal proof of Ibex, which can hint at old bugs. Author and tester were two instances of the same AI.

[past-bugs](past-bugs/README.md) has the list, the patches, every result, and how to run it again.

## Files

In `proof/`: `check.sh`; the lists `assumptions.txt`, `ties.txt`, `unique.txt`, `outputs.txt`; `core/` (`core.sby`), `units/` (`check.sh` with the order of the lemmas, `step.sby`, `gate.sby`), `sail/`, `units_sail/`, `common/`. Steps with uninterpreted multiplication and division run `yosys-smtbmc` directly, because sby cannot pass it the template that declares them.
Files taken from the proofs of CORE-V Wally and CV32E40P have a line `Origin`. A few invariants in `core/cve2_inv.svh` are borrowed from lowRISC's Ibex proof, marked there and credited in [LICENSES/ibex-NOTICE.txt](../../LICENSES/ibex-NOTICE.txt).
