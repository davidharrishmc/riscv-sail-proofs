# CV32E40P v1.0.0 does what the Sail RISC-V model says

**Result.** The complete check passed on x86-64 and ARM Linux, with the proof files of commit `b4e199f` (2026-12-31): 273 steps passed, 46 proofs were accepted by a verified checker, and nothing failed.
It proves that the RTL of `cv32e40p_core` runs programs of any length as the Sail RISC-V model 0.17.1 does, with any bus timing and interrupts at any time. Platform interrupts 16-31 are not compared with Sail, which has none, but with our own description.
The files of the model are the official ones, unchanged. Scripts replace parts of their text for the proof, such as the memory, and repair the export to SystemVerilog.
No error of the RTL was found.

- **RTL.** The release `cv32e40p_v1.0.0` of [CV32E40P](https://github.com/openhwfoundation/cv32e40p), unchanged. This is the RTL freeze that OpenHW lists with TRL 5. (The tag `v1.0.0` in the same repository is an older core.)
- **Versions.** "What was compared" has the exact commits, dates and tools.
- **Configuration.** RV32IMC, machine mode, no FPU, no PULP extensions, no cluster, one event counter. In parameters: `PULP_XPULP`, `PULP_CLUSTER`, `FPU` and `PULP_ZFINX` are 0, and `NUM_MHPMCOUNTERS` is 1.
- **Limits.** Debug, bus errors, the FPU and the PULP extensions are not covered. Platform interrupts 16-31 are not compared with Sail. "What is not covered" has the full list.
- **Author.** An AI (Claude) wrote this proof under the direction of a human. No outside expert has reviewed it yet.

## What was compared

| | RTL | Specification | Its configuration for this core |
|---|---|---|---|
| Repository | [openhwfoundation/cv32e40p](https://github.com/openhwfoundation/cv32e40p) | [riscv/sail-riscv](https://github.com/riscv/sail-riscv) | [riscv/riscv-arch-test](https://github.com/riscv/riscv-arch-test) |
| Branch | `master` | `master` | `act4` |
| Tag | `cv32e40p_v1.0.0` | `0.17.1` | none |
| Commit | `120ac3ee79ef56a57fe07dd8701cd4ee94458fd5` | `23337e32c831e3cb569f5c3ffd7e3bfea1c62524` | `8a599a09575c7eb0f88e09092fd638b2072cc35a` |
| Date of the commit | 2020-12-08 | 2026-12-08 | 2026-05-07 |
| Used | `rtl/` and `bhv/`, unchanged | `model/`, unchanged; its export is repaired, see "Weaknesses" | `config/cores/cve4/cv32e40p-v1-rv32imc/sail.json`, copied to `proof/sail/` |

The reported run ended on 2026-12-31 on ARM Linux, and on 2027-01-01 on x86-64 Linux, with these tools:

| Tool | Version |
|---|---|
| Yosys and yosys-smtbmc | from the OSS CAD Suite of 2026-11-16: 0.71+34, commit e419c4eef, in its files for x86-64 Linux; 0.71+39, commit 40ab7d308, in those for ARM Linux and macOS |
| yosys-slang | commit fc131711d4e8, with slang 12.1.0 |
| Bitwuzla | 0.9.1 |
| Yices | 2.7.0 |
| cvc5 | 1.0.1-dev.2, commit 77d0bec48 |
| CaDiCaL | 2.1.3 |
| `cake_lpr` | commit 2f20b1486c7c, 2026-12-15 |
| Sail | 0.20.3, commit 60695b1ea377, with z3 4.13.0 |
| `sail_riscv_sim` | 0.17.1 |
| Verilator | 5.055 devel, from the same suite; 5.054 in a run of 2026-12-30. Only the test by simulation uses it |

`check.sh` prints the same facts in its first lines (`SOURCE`, `RUN` and `TOOL`). It fails if one of the two sides is another commit or was changed.
`./identify.sh ~/riscv-sail-tools/sail-riscv` prints only these lines.

## The statement

Take any interval that begins with `rst_ni` low in a clock cycle, and that ends at the next reset or when `debug_req_i` rises for the first time. In it, if every access
reaches memory:

> The core retires or traps instructions one at a time, in program order. After each one, x1-x31, the program counter, the CSRs and every word of data memory are what
> Sail's `try_step` gives from the state before it. Sail is configured by `sail.json` for this core, or by the same file with a flat memory map.
> Each load or store makes exactly the bus transfers that its address and size need (one, or two if it crosses a word), with their address, byte enables, direction and
> data, in program order. No other data transfer is made. Fetches are word aligned.
> Between two steps the core uses fewer than 220 clock cycles in which it does not wait for the bus, for `fetch_enable_i`, or in WFI for an interrupt.

A *step* is an instruction that retires, or an exception or interrupt that is taken. Reset may come back at any time, and then the statement starts again from the
first state. It says nothing across a reset, nor about a transfer that a reset cuts off.

`sail.json` is the Sail configuration for this core from the RISC-V Architectural Certification Tests (ACT).

What may be seen on the buses, also while the core is stalled:

- **Data bus.** A transfer belongs to an instruction that is certain to execute; none is speculative. Up to two can wait for their response, while later instructions
  already execute. So the memory can be behind the program, by the stores that are not yet granted. A request stays, with the same address and data, until it is granted.
- **Instruction bus.** Up to two fetches can be open, also while the core waits for data, divides or goes to sleep. The core fetches ahead, so it can read addresses that
  the program never executes, after a branch or before a trap. The statement does not say which addresses these are, only that they are aligned and that no
  instruction executes from a wrong one. An integrator has to make sure that a fetch has no side effect.

How to read the statement:

- **Self-modifying code.** A fetch may return any value that the location has held since the last FENCE.I. After FENCE.I it is the present value.
- **Counters.** `mcycle` counts the ticks of the core's gated clock, which stops in WFI. This is proved. Sail is given the core's values of `mcycle` and `mhpmcounter3`.
  What `mhpmcounter3` counts is not specified. `minstret` is compared with Sail.
- **Interrupts.** The core samples `irq_i` in a register. An interrupt that is pending there and enabled is taken before the next instruction, with Sail's priority.
- **WFI.** Sail takes many steps to wait, which count as one instruction, and stops waiting after a limit. The core waits until an interrupt is pending and enabled in `mie`.
- **Loads from devices.** Sail is given the word that the bus returned.

Every address is covered, for code and for data, by at least one of the two memory maps for Sail. "Memory maps" below says which statement holds for which map.
Only a load or store that goes on from the last address to address 0 is compared with neither.

## Running it

Install the tools as [the main README](../../README.md) says, and put them on `PATH`. Then, in this directory:

```bash
./fetch-rtl.sh                                            # the unmodified RTL, into the directory cv32e40p
```

A first try. It took 8 minutes on a busy machine, and its largest process used 4.2 GB. It proves the pipeline against its one-step specification, and the treatment of the clock gate.
Then it runs the test of that specification on the simulator of sail-riscv:

```bash
CERTIFY=1 proof/core/check.sh ~/cv32e40p-try/core
proof/units/gate.sh ~/cv32e40p-try/gate
proof/sail/samples.sh ~/cv32e40p-try/samples
```

The complete check:

```bash
./check.sh ~/riscv-sail-tools/sail-riscv ~/cv32e40p-out 2     # sail-riscv 0.17.1, the output directory, jobs
```

It ends with `ALL STEPS PASSED` and exit code 0 only if every step passes. The main README explains the words `PASS`, `CHECKED`, `FAIL` and `ASSUME`.
It also compares the RTL with the release, and checks that no input file changes during the run.
Do not use an output directory with other files: the check deletes its own old results there.

These environment variables change a run:

| Variable | Effect |
|---|---|
| `CERTIFY=0` | `check.sh` leaves out the certificates of the core |
| `MUTANTS=1` | also breaks the RTL and the specification in many ways and checks that this is noticed. Takes hours more |
| `LIMIT=<seconds>` | the time limit of each solver run or export. The default of `check.sh` is 40000 |

To see whether the proof notices a change to the RTL that you choose, write it as a patch for the directory `cv32e40p` and run

```bash
proof/patch.sh <patch file> <new directory>
```

It reports a failure from reset (`RESET`), a failure of the proof only (`INDUCTION`) or that the proof passes with the change (`PASSES`), and runs the unchanged RTL as a control.
After `PASSES` somebody has to decide whether the change is harmless or was missed.
A `RESET` is normally a real error, but read the failing run: two claims also depend on the inner timing of this version.

## What is not covered

- Debug mode, and everything after `debug_req_i` rises. It is proved that the core never enters debug mode without it.
- The steps in which a platform interrupt (16-31) is taken or ends a WFI. They are proved against the hand-written specification `cv_priv.sv`, not against Sail, which has none.
- A load or store that goes on from address 0xFFFFFFFF to address 0. Sail refuses it in both maps. The core makes two transfers, as `core` proves of the hand-written specification `cv_spec.sv`.
- The meaning of `mhpmcounter3`, the APU, FPU, PULP and cluster configurations, the latch-based register file, synthesis and physical timing.
- That the bus or an interrupt arrives. The bound on progress counts only cycles in which the core itself is the reason for waiting.
- Bus errors and access faults. The core has no input for them, so it never traps for one. Sail does outside of its regions, which only the ACT map has.
- Errors of Sail. Where Sail and the ISA manual differ, this proof follows Sail.

## What is assumed

`proof/assumptions.txt` lists every constraint of every elaborated design with its reason and what proves it. `proof/ties.txt` lists every instance input that a property
file ties to a constant. Each build is compared with these lists, so an assumption anywhere, the RTL included, that is not listed fails the run.
About the world outside the core there are only these:

1. The first cycle is in reset (`env_reset`), and `hart_id_i` does not change (`env_hart`). The manual of the core calls it "usually static".
2. The bus protocol OBI: a response comes at least one cycle after its grant, one for each grant, in order (`env_drsp`, `env_irsp`). When a grant or response comes is free.
3. Memory is memory (`env_rdata`, `env_ifetch`): a load returns, in the byte lanes that `data_be_o` asks for, what the granted stores left there. The other lanes are
   arbitrary. No other master writes the memory. The core has no bus error input.
4. The clock gate is a latch-based cell, and its enable is stable while the clock is low (`gate_equiv.sv`).

Every other input of the core is free in every cycle.

## What you have to trust

1. **Translation.** Yosys with yosys-slang, and its SMT2 and AIGER output. `proof/core/ungate.py`, which replaces the clock gate: its theorem is proved, its text edit is not. `setundef -anyseq` turns every
   undefined bit into a free one.
2. **The Sail export to SystemVerilog**, with the repairs and changes to its text in `proof/common/sail_sv.py` and the two `wrap.py`. One change repairs an error of the export
   ([bugs/sail-sv-slice-width](bugs/sail-sv-slice-width/README.md)). Another one puts back exceptions that the export loses
   ([bugs/sail-sv-lost-exception](bugs/sail-sv-lost-exception/README.md)); it stops if one is still lost. `sail_sv.py` links each repair to the issue of Sail.
   `extract.py` and `decode.py` say what they leave out of the Sail text. `decode` proves that no left-out clause matches an instruction word.
3. **Hand-written Sail** for what another part proves: `step.sail`, `data.sail`, `memory.sail`, `access.sail`, `table.sail` in `proof/sail`, `begin.sail` and `step*.sail` in
   `proof/units/sail`.
4. **The Sail configurations:** `sail.json`, and the flat map that `proof/sail/config.py` makes from it. The simulator of sail-riscv accepts both. For the export `num_triggers` is 1
   instead of 0 (the trigger extension Sdtrig is off).
5. **The solvers, where there is no certificate.** A certificate is a proof from CaDiCaL that the verified checker `cake_lpr` accepted. With one, no solver has to be trusted, only the encoding of the
   problem (`induct.py`, AIGER). There are certificates for:
   - every formula of `core`, every comparison of `sail`, and the clock gate
   - the 18 classes of `units/sail.sh` without `*` and `/`
   - these steps of the multiplier and the divider: `width_`, `split1_`, `split3_`, `step1_`, `step2_` of `mul`, `long0_` and `step1_` to `step4_` of `div`, and `joint1_` of both

   The other steps have no certificate, and two different solvers have to agree on each:

   | Steps without a certificate | Solvers |
   |---|---|
   | lemmas `ring_expand`; `shift_out`; `low_same` and `bound_quot` | Yices, z3; Bitwuzla, Yices; Bitwuzla, Yices, z3 |
   | products: `split2_`, `split4_`, `mul` `step3_` to `step8_` with `*` as an unknown function | Bitwuzla, Yices |
   | `mul` `prod_lh` | Bitwuzla, z3 |
   | `unique_result`, with integers for bit vectors | cvc5, z3 |
   | `long1_` | Bitwuzla, cvc5, Yices |
   | `long2_left`, `long2_low`, `long2_rest`, `long2_sum`, `long9_` | Bitwuzla, Yices |
   | `long3_` to `long5_` | cvc5, z3 |
   | `long6_` to `long8_`, `div` `step5_` with `*`, `/` and `%` as unknown functions | Bitwuzla, Yices |
   | products against Sail; quotients against Sail | Bitwuzla, Yices; Bitwuzla, z3 |
   | that the ten comparisons of `sail` leave out no register (`determined.py`) | Bitwuzla, z3 |

   Sail's interpreter is trusted for `reset()`. Bitwuzla alone is trusted for the covers, which only show that the assumptions leave something to prove.
6. **Arguments on paper**, which no solver has checked:
   - One arbitrary word of memory, one half of it and one value are tracked. The core cannot see which, so what holds for them holds for all.
   - The specification picks an arbitrary load word and an arbitrary multiply or divide result at its step, and the bus or the unit returns that one later. For every run of the core there is
     a choice for which this is no restriction.
   - The steps join to a run: equal first states, equal states after each step, and the invariant of `step` in each.
   - What is proved with unknown functions for `*`, `/` and `%` holds for the real ones.

## Joints between the parts

The proof is made of parts, and each part is checked by itself. A *joint* is a place where one part uses what another part proves. If the two sides do not say the same thing,
every part can pass and the whole can still be wrong. The last column says what checks that the two sides fit: a solver, a script, or only a reader.
An AI has read these places. No outside expert has. Planted bugs test some of them, which is not a proof.

| Joint | What links the two sides | Checked by |
|---|---|---|
| **Multiplier and divider.** `core` replaces them with models that return any result. | One file, `core/mdu_rule.sv`, says what an M instruction gives to the unit in each cycle, and when the result counts. `core` proves that the pipeline keeps this rule (`thm_mulrule`, `thm_divrule`). `units` proves that the RTL has the timing of the models, and that under the same rule its result is the right function of `funct3`, `rs1` and `rs2` (`mul_joint.sv`, `div_joint.sv`). | Solver, with the same files on both sides. A script compares the netlists of both proofs, so that the rule watches the same signals of the unit in each (`joint.py`). Another one shows that the rule does not depend on a result of the same cycle, so the argument is not circular. |
| **M results and Sail.** | `units` proves the RTL and Sail against the same functions (`mul_product.sv`, `mdu_result.sv`). `muldiv` and `decode` prove which function an instruction needs. | Solver, with the same files on both sides. |
| **Clock gate.** `core` turns the gated clock into an enable. | `gate_equiv.sv` proves this for one flip-flop. `ungate.py` does it for all of them in the netlist. | Solver for the one flip-flop. The script stops if the gated clock drives anything but the clock of rising-edge flip-flops. That its edit is what was proved: reader only. A mistake would hide an error around sleep and wake-up. |
| **The one-step description.** Theorem 1 compares the RTL with it, Theorem 2 compares it with Sail. | Both read the same files, `cv_spec.sv` and `cv_priv.sv`. | The files are the same. That each proof connects the ports with the same meaning: reader only. A mistake would hide a difference in the state or value on that port. |
| **CSRs of the description and of Sail.** | `sail_abstract` in `step_equiv.sv` maps the registers of Sail to those of the description. | Mostly the solver: `step` also compares the value that a CSR read returns with Sail's, so a wrong map fails there. The map itself: reader only. |
| **From one step to the next.** Parts assume facts about the state before a step, such as an even PC. | `step` proves them again for the state after it, `reset` for the first state. `assumptions.txt` names the part that proves each one. | A script checks that no assumption is missing from the list. That the named part proves the same fact: reader only. A mistake would leave out states that the core can reach. |
| **The first state.** | `reset.py` compares the state after Sail's `reset()` with the values that `core` starts from, except `mtvec` and `mcountinhibit`, whose reset value the ISA leaves open. | Script. The list of these values is a copy, compared by a reader only. A mistake would hide a wrong reset value. |
| **Any state before a step.** The export of Sail has modules that set its registers to their initial values. If one stayed, the comparison would hold only for that value, and every other step would still pass. | `wrap.py` removes them, except for the registers that only the configuration sets: `htif_tohost_base`, `pma_regions`, `mvendorid`, `marchid`, `mimpid`, `mconfigptr`, and with the flat map `mhartid`. | Script: in each netlist, every bit of every other register of Sail has its own arbitrary value (`free_registers.py`). |
| **Every result of a step.** A comparison could say nothing about some register of Sail. If Sail changed it, every step would still pass. | `determined.py` replaces Sail by a box with any results, and keeps only what the comparison has proved about them. Then these results must be fixed. `uncompared.txt` lists the exceptions, each with its reason, such as the inputs of the stand-ins for memory. | Two solvers, for each of the ten comparisons in `proof/sail`. The reasons of the exceptions: reader only. In `units`, the comparison of compressed instructions includes every register that the export writes, and `arith` claims that MUL and DIV change only `rd`. |
| **Classes of instructions.** `jump`, `arith`, `muldiv`, `access` and `step` each take some. | `decode` proves for every word whether it is legal, and which words are in the M, CSR, load, store and fence classes. In `step`, `data.sail` stands for the other classes. | Solver for `decode`. That the classes together are all instructions, and that `data.sail` leaves out only what the others prove: reader only. A mistake would leave an instruction, or an effect of one, without a comparison. |
| **Compressed instructions.** | `units/sail.sh` proves that each one does in Sail what the 32-bit instruction from `cv_expand` does. The other parts use that one. | Solver for each class of words, and a script that every instruction of Sail's file is in one class. |
| **Fetch and execution.** `step` gets the instruction as an input. | `fetch` proves that Sail's `fetch()` returns the same word and size, and changes nothing else. | Solver on each side. That `step.sail` returns what `fetch` proves: reader only. A mistake would hide an error in what is fetched. |
| **Memory.** `core` follows one arbitrary word, `access` and `fetch` have the 8 bytes at the address. | The argument that one arbitrary word stands for all, in "Arguments on paper" above. | Reader only. A mistake would hide a wrong load, store or fetch. |
| **The two memory maps.** | `fetch` and `access` run with both. `map` compares the export of the other parts. | Script: the exported text is the same, apart from setup code that nothing uses. |
| **Text of Sail that is replaced.** | `table.sail` stands for `currentlyEnabled`. `extract.py` divides `is_CSR_accessible` into a chain. `enabled` and `chain` compare both with the official functions. | Solver. |

## Weaknesses

- **No outside review.** An AI wrote the statement, the proof and this text. No outside expert has checked them.
- **The Sail side is repaired.** The export of Sail 0.20.3 has errors, and scripts repair the generated text. An error in a repair could hide a difference. The sample test checks this with random programs only.
- **The translators are not verified.** Yosys and yosys-slang read both the core and the exported Sail. An error there could hide a difference.
- **Some steps have no certificate:** some on multiply and divide, and the check that no register of Sail is left out. They rest on two solvers that agree.
- **Some arguments are on paper.** Item 6 above lists them.
- **Some joints are checked only by reading.** The table above lists them. The aim is to replace the reading by a proof.
- **Parts of the core are left out:** debug, bus errors, the FPU, the PULP extensions, and platform interrupts 16-31 against Sail.
- **The proof fits only this RTL.** The invariants name internal signals of this exact version. After a change of the RTL the proof can fail although the core is right, and somebody has to repair the invariants.
- **Two claims are stricter than the statement.** `thm_exres` and `thm_trap` also fix some inner timing of this version, so they can fail on a changed core that is right. "Past bugs" has an example of each.
- **The tests with planted and past bugs were not all repeated with the present files.** The past bugs ran with those of commit `4a1bcb8`. Since then the rule for the multiplier and divider was rewritten, and Theorem 2 got more claims. The second run of the past bugs and of the 14 in `planted-bugs`, on a Mac, used the present files of `core` and `units`.
- **The check of the assumptions has a gap.** It compares the text of each assumption with the list, but not the condition of an `if` around it.
- **A gap: writes to `mhpmcounter3`.** Nothing claims that a CSR write to this counter takes effect. With an error that drops the write, the proof still passes, and a program reads a wrong value. The unchanged core is right in simulation. An AI that did not write the proof found this on 2027-01-02, and a claim that closes the gap is in work.
- **A read of `mip` can be one clock cycle newer** than the value on which the core decided whether to take an interrupt. So a program can read a pending interrupt that Sail would have taken first. The ISA allows both, but the comparison with Sail does not cover this case.
- **Newer rules of `AGENTS.md` are not met yet.** There is no list of the inputs and outputs of the core with the claims about each, no list of the values that the description takes from the RTL, and no planted bugs at places that a program chose.

## Times

The complete run took 1 h 44 min of wall time and 1 h 48 min of CPU time, with 1 job on a free GitHub runner with ARM Linux. The largest process used 10.0 GB. On a runner with x86-64 Linux it took 2 h 27 min.

| Part | Result | Wall time |
|---|---|---|
| `core` | first cycle, induction, covers, certificates | 215 s |
| `units` | multiplier and divider: every step with a certificate or two solvers | 93 s |
| `joint` | the rule for the multiplier and divider means the same in both proofs | 5 s |
| `gate` | first steps, induction, covers, certificates | below 1 s |
| `unit-sail` | expansion of compressed instructions, products and quotients against Sail | 1,451 s |
| `samples` | test on the simulator of sail-riscv | 22 s |
| `sail` | ten parts with the ACT map, `access_flat` and `fetch_flat`, and the comparison of the exports for the two maps | 4,366 s |
| `solver-files` | the 129 designs that a solver reads have only listed or proved constraints; 865 of these are assumptions that another step proves | 70 s |

## Planted bugs

A proof that passes could also be too weak. So errors were made on purpose, to see whether the proof notices them.
A planted bug counts as caught only if the unchanged design passes the same check (the control).
"From reset" means that a claim fails in a run that begins with reset. That normally shows a real error; "Past bugs" has two exceptions. "Induction" means that only a step of the proof fails, which does not show a wrong program.

| Where | Planted | From reset | Induction | Passes, harmless | Missed |
|---|---|---|---|---|---|
| RTL of the core (`proof/core/mutants.txt`) | 32 | 30 | 1 (`sleep_busy`) | 1 (`wb_stall`) | 0 |
| RTL of multiplier, divider, clock gate (`proof/units/mutants.txt`) | 18 | 17 | 1 (`div_zerosign`) | 0 | 0 |
| RTL, a separate set ([planted-bugs](planted-bugs/README.md)) | 14 | 5 | 9 | 0 | 0 |

- `wb_stall` changes only the timing: an ALU instruction leaves EX past an open load. It can be neither too early nor in the way: the controller (`load_stall_o`) already holds every instruction in ID that reads or writes the register of an open load.
  In simulation 40 of 40 runs made the same stores, with such loads among them. So that the proof passes is right.
- For `sleep_busy` only the induction failed on Linux: no claim failed in the first 11 cycles from reset, nor in 15 with programs of WFI and NOP, which never enable an interrupt and so never wake.
  A longer search on macOS (2027-01-01, files of commit `ebc27d7`) found a run from reset: `thm_instr` fails at step 13. The clock stops while a fetch is open, its response is lost, and after WFI the core executes the next word in its place. The search of the unchanged RTL to that step had not ended when this was written, but in simulation the unchanged core is right with the same instructions and timing, and the changed one skips an instruction. For `div_zerosign` no claim failed in 30 cycles.
  Both are real: in simulation `sleep_busy` hangs or runs wrong after WFI, and `div_zerosign` gives a wrong quotient for a negative number divided by 0.
- All 9 in the separate set that only the induction shows are real errors. 7 gave wrong results in the first simulations. This page called the other 2, `a_linger` and `a_nowake`, harmless until 2027-01-01, which was wrong: other programs or interrupts [show both](planted-bugs/README.md).
- The numbers in the table are from Linux. In a second run on macOS with Apple silicon (2027-01-01, files of commit `ebc27d7`), 8 of the 14 in the separate set failed from reset and 6 by the induction.
- 30 errors were also planted in the specification (`cv_spec.sv`, `cv_priv.sv`). The comparison with Sail catches all 30, and the sample test 29. It misses `fence_i`, which has no effect that it can see.
- The rule between the core and its multiplier and divider (`core/mdu_rule.sv`) was changed in 8 ways (`units/rule_mutants.txt`). The proofs of the units notice the 5 that make it weaker, and the induction of `core` the 3 that make it wrong.
- A register of Sail was fixed on purpose in two parts, `enabled` and `units/sail.sh addi`. `free_registers.py` found both, and no other step did.
- The planted bugs ran beside the complete run, not in it.

## Past bugs

Would the proof notice a real bug? To find out, errors that were fixed in the history of this core were put back into v1.0.0. List, patches and predictions were frozen before the first run.
Whoever wrote the proof was told not to look at the issues and the history of the core.

| | Bugs |
|---|---|
| found in the issues and commits before v1.0.0 | 136 |
| left out: outside the statement (70), without a wrong result (12), or without a place in the code of v1.0.0 (7) | 89 |
| **put back and run** | **47** |
| caught from reset, and the failing run shows the reported error | 35 |
| caught by the induction only; simulation shows the error for each | 9 |
| the proof fails, but not because of the reported error | 3 |
| missed | 0 |

- 18 of the 47 are simple decoding bugs, which one instruction shows. All 18 are among the 35.
- Of the 3 in the last but one row, one was caught through a side effect of the old RTL. In the other two the changed core did nothing wrong in the failing run: two claims, `thm_exres` and `thm_trap`, depend on the inner timing of this version.
- The best known interrupt bug of the core (issues 449 and 160) could not be tried, because its logic was redesigned before v1.0.0.
- The test was not perfectly blind. The author of the proof had seen titles of commits and of later pull requests, but none that describes a bug of this list. Author and tester were two instances of the same AI.
- It ran with the proof files of commit `4a1bcb8`, before the joint of the multiplier and divider was rewritten.
- A second run on macOS with Apple silicon (2026-12-31 to 2027-01-01, files of commit `ebc27d7`) caught all 47 again. One more failed from reset, `ebreak_mie`, so 8 and not 9 by the induction only.

[past-bugs](past-bugs/README.md) has the list, the patches, every result, and how to run it again.

## How the pieces join

| Part | Proves | How |
|---|---|---|
| `proof/core` | The pipeline does the same as a machine that makes one step at a time (`cv_spec.sv`: instructions, `cv_priv.sv`: CSRs and traps) | induction over clock cycles, from an invariant |
| `proof/units` | The RTL of the multiplier and the divider meets the two models that stand for it in `core`. A latch-based clock gate with flops is flops with an enable. The expansion of compressed instructions, and the products and quotients, are Sail's | induction in named steps; equivalence with Sail |
| `proof/sail` | One step of that machine is one step of Sail | equivalence of combinational functions |

| Relies on | Proved by |
|---|---|
| Handshake and duration of multiplier and divider are those of the models | `units`: `step2_thm_ready`, `step2_thm_other` |
| Their results, when operands and operation stay | `units`: `step7_thm`, `step8_low`, `step5_thm`; that they stay: `core`: `thm_mulrule`, `thm_divrule`; both together: `units`: `muljoint`, `divjoint` |
| Flops on the gated clock become flops with an enable (`core/ungate.py`) | `units/gate_equiv.sv` |
| `cv_expand`, the expansion of compressed instructions, is right | `units/sail.sh`: every 16-bit word |
| PC even, `misa` and the unused CSR bits constant | `core`: `inv_even`; `sail`: `reset` for the first state, `step` for every later one |
| The lemmas that a step assumes are proved, and no design that a solver reads has a constraint outside the list | `common/solver_files.py`, on every file |
| How other instructions change registers, PC and memory | `sail`: `arith`, `jump`, `access`, `access_flat`, `muldiv`, `fetch`, `fetch_flat` |

`proof/sail/samples.sh` is a test, not a proof. Random programs with traps, interrupts, compressed and misaligned instructions run on the unmodified simulator of
sail-riscv 0.17.1, and `cv_spec` and `cv_priv` have to agree with every step: 231,444 steps of 800 programs. It would show an error in the export or in the hand-written Sail that both sides of
a proof share. It uses the ACT map, and also has the simulator check `sail.json`.

## Memory maps

The core has no memory map: it sends every address to the bus. Sail always has one. `sail.json` has executable memory only below 0x02000000, with a CLINT (the timer and software interrupts) and an
interrupt generator above it. So the comparison is made with two maps, and every address is ordinary memory in at least one.

| | ACT map (`sail.json`) | Flat map (`config.py flat`) |
|---|---|---|
| Regions | memory below 0x02000000, executable; I/O above, not executable | all 4 GiB, executable |
| Sail's devices | CLINT 0x02000000-0x020BFFFF, interrupt generator 0x0C000000-0x0C00001F | the CLINT never answers; interrupt generator 0x01000000-0x0100001F |
| Hart ID | that of `sail.json`; `step` holds for any | 4095 |
| Fetch: `fetch`, `fetch_flat` | instructions that end below 0x02000000 | every instruction that does not touch the generator, also one that starts at 0xFFFFFFFE and goes on at 0 |
| Loads and stores: `access`, `access_flat` | every one that does not touch a device, cross 0x02000000 or go on at address 0 | every one that does not touch the generator or go on at address 0 |
| Everything else | `step`, `arith`, `jump`, `muldiv`, `decode`, `enabled`, `chain`, `reset` | the same: Sail writes the same SystemVerilog for both maps (`map`), and `reset` runs with both |

For a whole program this means:

- A program that does not touch the 32 bytes at 0x01000000 does what Sail does with the flat map, from the first instruction to the last. Sail's hart ID is 4095 there. So if the
  program reads `mhartid`, `hart_id_i` has to be 4095 too.
- A program with its code and data below 0x02000000 does what Sail does with the ACT map.
- In any other program each step is still compared with Sail under one of the maps, and the registers and CSRs do not depend on which. But there is no single configuration of
  Sail among these two for the whole run.

Why these devices: Sail needs a CLINT as its source of time and the generator as its source of external interrupts. A CLINT does not answer a hart with ID 4095 or more. The
generator always answers. The flat region has the type `IOMemory`, because Sail wants its devices in such a region. The type matters only for page tables, which the core does not
have. The simulator of sail-riscv accepts both configurations.

## Where Sail and the core differ by choice

The proof of `step` states each of these exactly. Sail continues from the core's result, and the ISA allows both.

| Case | Sail | Core |
|---|---|---|
| `mtvec` written with mode 2 or 3 | keeps the old mode | stores bit 0 |
| `mcause` written with a code that Sail does not know | keeps the old value | stores bits 31 and 4:0 |
| Bits 31:16 of `mhpmevent3` | stored | 0 |
| `time`, `timeh` (0xC01, 0xC81) | exist | trap as illegal |
| 0x7A0-0x7A4, 0x7A8, 0x7AA (trigger CSRs) | trap as illegal | read as constants or 0; writes are ignored outside debug mode |
| Interrupts 16-31, for platform use | do not exist | exist, and come before the standard ones |
| First `mtvec` and first PC | 0, and set by the platform | bits 31:8 of `mtvec_addr_i` with mode 1 (vectored), and bits 31:2 of `boot_addr_i` |
| First `mcountinhibit` | 0 | 0xD, so the counters start stopped |

No other CSR address exists in only one of the two: `chain` proves that for all 4096.
