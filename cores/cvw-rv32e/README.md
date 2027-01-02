# Proof that the rv32e core implements the Sail RISC-V model

**Result.** The complete check passed: all 81 steps. A verified checker accepted 34 certificates in them. [Times](#times) says which commit ran.
Together with the arguments that only a reader can check, which [What is not proved](#what-is-not-proved) lists, they show that the RTL of `wallypipelinedcore` runs programs of any length as the official Sail RISC-V model 0.17.1 does, with any bus timing, between one reset and the next.
No error was found in the RTL of this configuration.

- **RTL.** [CORE-V Wally](https://github.com/openhwfoundation/cvw): the RTL of the main branch of 2026-12-31, unchanged.
- **One pull request that is not merged.** The proof uses a commit that adds settings for the reference models to main, from the first four commits of [pull request 2270](https://github.com/openhwfoundation/cvw/pull/2270) (Give Sail and ImperasDV the platform of each Wally configuration). It is not a fix of the RTL. [The commit of Wally](#the-commit-of-wally) has the details.
- **Configuration.** `config/rv32e`: RV32E, no traps and no privileged modes. It is unchanged.
- **Limits.** The uncore, bus errors, debug, and instructions that the program itself has stored are not covered. Nothing is said after an illegal instruction, ECALL, EBREAK or a misaligned access or jump.
- **Author.** An AI (Claude) wrote this proof under the direction of a human. No outside expert has reviewed it yet.

The proof has two theorems:

- **Theorem 1 (RTL vs. One-Step):** the core does the same as a one-step description, for any program of any length.
- **Theorem 2 (One-Step vs. Sail):** the description does the same as Sail, for every single step.

[cvw-rv32imc](../cvw-rv32imc/README.md) is the proof of a larger configuration. Each of the two reads some files of the other, and [cvw-common](../cvw-common/README.md) has the scripts and the RTL for both.

This directory proves that `wallypipelinedcore`, in the `config/rv32e` configuration, runs RV32E instructions the way the official Sail RISC-V model says.
More exactly, the core refines the RV32E instructions extracted from that model, on memory that is accessible at every address and has no side effects, between one reset and the next.
The proof covers programs of any length and any bus and stall timing.
It does not change the RTL.

## The commit of Wally

Commit `9d081ced22f9bf5c86476574795bdbc66abb353f` of 2026-12-31. It is main at `9d7f7c91e73d0d3fed7232852b20b363e8b51c90` of 2026-12-31 and the first four commits of [cvw#2270](https://github.com/openhwfoundation/cvw/pull/2270) (Give Sail and ImperasDV the platform of each Wally configuration), which was open and not merged on 2027-01-01.
The pull request changes no RTL and no `config.vh`, and this proof reads none of the files that it changes. It has its own settings for Sail, [sail/rv32e.json](sail/rv32e.json). It has a fifth commit, `78f77e5928082f1d11b9778ffe30e75fbf9de43e` of 2027-01-01, which is not in the pinned one and changes nothing for this proof. The proof will move to main when the pull request is merged. [The README of rv32imc](../cvw-rv32imc/README.md#the-commit-of-wally) has more.

The configuration is the one in `config/rv32e/config.vh`, unchanged. It has `EXTERNAL_STALL_SUPPORTED` = 0, so the core ignores `ExternalStall`.

It is a first version.
The limits below are part of the result.

## What is proved

For any program, starting from reset, until the program does something listed under *Not covered*:

- Instructions retire in program order, each from the right address, and each is the word memory holds there.
- After every instruction, registers x1–x15 and memory match the Sail model.
- Each load or store makes exactly one data transfer on the bus, with the right address, size, direction, strobes and data. No other instruction makes one.
- Every instruction fetch on the bus is a read of one aligned word, at the address of the fetch PC. This holds for any program, also one listed under *Not covered*.
- Every transfer is a single one, and its address and control signals do not change while it waits for `HREADY`.
- An instruction retires within 20 cycles in which the bus is ready, however many other cycles come between them. If the bus holds the core forever, nothing has to retire.

`HREADY`, `ExternalStall`, `HRESP`, the interrupt inputs and undefined read data are arbitrary in every cycle.
A read returns memory only in the byte lanes that its size and address name, and arbitrary data in the others, as AHB allows.

**Reset** may come at any time, and the statement starts again after it, with memory as it then is. A store writes memory when its bus transfer completes, which is before it retires. If reset comes between the two, the new run finds the stored value although the store never retired.

### With `EXTERNAL_STALL_SUPPORTED` = 1

This parameter lets an external tracer stall the core through `ExternalStall`. The step `core_extstall` proves the same statement for `rv32e` with the parameter at 1, which `stallable` in `rv32e_refine.sv` sets, with two changes:

- The 20 cycles count only while `ExternalStall` is low, too. If it holds the core forever, nothing has to retire.
- `ExternalStall` keeps every instruction from retiring and raises the stall signals of the Fetch, Decode, Execute and Memory stages. It does not freeze the core: a bus transfer goes on, so a store can reach memory during the stall, and a taken branch or jump can still flush the younger instructions.

The other steps do not depend on the parameter, because only `wallypipelinedcore.sv` reads it and none of them contains that file. The comparisons with Sail are built with `config.vh` or with no configuration. The register file is proved inside both cores.

## How it fits together

The core refines `rv32e_spec`, a description of one step: this is **Theorem 1 (RTL vs. One-Step)**. The description agrees with Sail: this is **Theorem 2 (One-Step vs. Sail)**.

| Step | Files | Method |
|---|---|---|
| The core refines `rv32e_spec` | `rv32e_refine.sv`, `rv32e_spec.sv` | One-step induction |
| The same with `EXTERNAL_STALL_SUPPORTED` = 1 | `rv32e_refine.sv` with `EXTSTALL` | One-step induction |
| The register file can do nothing that its model excludes | `regfile_model.sv`, `regfile_joint.sv`, `joints.sh`. [How the model gets into the core](../cvw-rv32imc/core/README.md#models-inside-the-core) | Three-step induction, two steps for each clock cycle |
| An extra step for a register file with flip-flops, which this configuration does not use | `regfile_equiv.sv` | Two-step induction |
| `rv32e_spec` agrees with the extracted Sail instructions on every instruction word | `sail/sail_equiv.sv` | One combinational check for each of ten instruction classes |
| The extraction and `rv32e_spec` leave out no instruction of Sail's decoder but those listed below | `sail/rv32e_decode_equiv.sv` | One combinational check over all 2^32 words |
| The extraction agrees with the complete Sail model on samples | `sail/samples.py`, `samples_equiv.sv` | A comparison with runs of the stock simulator. This is a test and not a proof |

Bitwuzla decides every step of the proof.
SymbiYosys runs it: `rv32e.sby` has a task for each design, and `check.sh` reports their results.
The covers and the searches from reset run on the core with the model of the register file, which can do more than the RTL. So a cover shows that this core reaches the state, and not that the RTL does.
The `netlist checks` refuse every start value in the netlists that is not in `../cvw-common/joints/starts.txt`. In the comparison with Sail none is allowed.
That would not show a register of Sail that keeps its initial value, because without a clock this is a constant. So the steps `free registers of Sail` take the list of registers from the export, and check in the netlist that each bit of each one is arbitrary before the step (`../cvw-common/free_registers.py`).
The comparison of each class also claims that Sail changes no other register: no CSR and none of x16–x31 (`eq_same`). `sail/wrap.py` makes the list from the export. For the decoder, the steps `complete` prove that the claims leave out no result of Sail. [How they do it](../cvw-rv32imc/sail/README.md#every-register-of-sail).
`../cvw-common/certify.sh` then turns each one into CNF, solves it again with CaDiCaL, and checks CaDiCaL's proof with `cake_lpr`, a proof checker that is itself formally verified.

### Inventory of the encodings

An instruction that both `sail/extract.py` and `rv32e_spec.sv` forgot would not show up in the comparison of the ten classes.
So `sail/decode.sh` takes all clauses of Sail's decoder, in the configuration `sail/rv32e.json`, and proves for each 32-bit word that the first clause that matches is one of these:

| Clauses | Status |
|---|---|
| `UTYPE`, `JAL`, `JALR`, `BTYPE`, `ITYPE`, `SHIFTIOP`, `RTYPE`, `LOAD`, `STORE`, `FENCE`, `FENCE_TSO` | Compared with Sail. `rv32e_spec` defines the word, unless the address or jump target is misaligned |
| `ECALL`, `EBREAK`, `MRET`, `WFI`, `SRET` | Not covered. Each matches only its one encoding |

No other clause matches any word, and `rv32e_spec` defines no word that Sail's decoder refuses.
Sail's decoder still has `SRET` here and refuses it when it executes.

### Samples from the stock simulator

`sail/samples.py` runs 400 random programs on the unmodified `sail_riscv_sim` 0.17.1, with the memory map that the proof uses.
It keeps about 800 of the 21,000 instructions, among them illegal and misaligned ones, and `samples_equiv.sv` checks that the extraction and `rv32e_spec` give the same registers, PC, load, store or trap for each.

## What you have to trust

1. **Translation.** yosys-slang and Yosys read the SystemVerilog correctly, and `../cvw-common/induct.py` writes the right CNF.
2. **Checking.** `cake_lpr`, and the machine it runs on. The two solvers do not have to be trusted for the certified steps.
3. **The Sail export.** Sail 0.20.3's SystemVerilog backend, with the repairs in `../cvw-common/sail_sv.py`: its arithmetic right shift (used by `sra` and `srai`) is wrong, it does not truncate a sum whose width it computes, it can lose an exception, it gives the update of a slice the wrong width, and a Boolean without a driver has to be arbitrary instead of 0. `sail/extract.py` also binds subtraction to the compiler's `sub_bits`, because sail-riscv's binding does not exist in this backend.
4. **The Sail stand-ins.** `sail/begin.sail` replaces Sail's memory path with one aligned access, because rv32e has no virtual memory, PMP or triggers. `sail/step.sail` is a short version of Sail's step function without traps or interrupts. The decode and execute text of each instruction is copied unchanged. The certificates do not show that the extraction and the repairs keep the meaning of the complete model. The inventory and the samples above check them in part.
5. **The memory model.** `rv32e_refine.sv` models AHB memory that returns the last value written, at every address. `sail/rv32e.json` gives Sail the same platform, one RAM from 0 to 0xFFFFFFFF. It is valid for the stock simulator, which `check.sh` checks. A platform with less memory traps where this one does not: with RAM only at 0x80000000, Sail takes an access fault on `lw x5,0(x0)`.
6. **Two arguments made on paper.** The proof tracks one memory word at an arbitrary address, so it holds for each word and therefore for all of them. If the model of the register file can do everything that the RTL can do, and the rest of the core is the same, then what holds for the core with the model holds for the RTL. The scripts in `../cvw-common/joints` that cut out the register file and compare the two netlists are trusted.
7. **The statement itself.** The `thm_*` assertions in `rv32e_refine.sv` say what is listed above.

`assumptions.txt` lists every assumption:

- The run starts in reset.
- The PC given to the Sail comparison and to the samples is aligned. The core proof establishes this (`inv_pcalign`).
- In the inventory, the extension is one of Sail's enumeration, whose encoding has unused values, and the top bit of `vtype.vsew` is 0. Sail's reset clears that bit, only vector instructions write it, and the inventory shows that none decodes.

## Not covered

This configuration has no traps, so the proof says nothing after a program first:

- executes an illegal or reserved encoding, or names x16–x31
- executes ECALL, EBREAK, MRET, SRET or WFI
- makes a misaligned access, or jumps to a misaligned address

It also makes no claim about:

- the instruction fetched from a word that the program has already stored to (there is no Zifencei)
- anything outside the core: the uncore, its RAM and the peripherals
- memory with side effects, addresses without memory, and bus errors: the core ignores `HRESP`, and the memory model completes every transfer once `HREADY` is high
- full compliance with the AHB protocol, beyond what is listed under *What is proved*
- synthesis, timing, or any other configuration

## What is not proved

A pass means that every step of the proof holds. It does not mean that nothing was missed. **The proof can pass although the core has a bug, if the bug is in one of these places:**

- **Where the parts join.** The proof is made of many separate steps, and the register file of the core is replaced by a simpler model that has its own proof. The table below lists every place where two parts have to fit together, and says who checks it. This has gone wrong. An earlier version of this proof could not see a register file of 32 rows, of which only 16 are proved, because nothing compared the proved size with the size in the core. And the comparison with Sail could overlook that Sail raises an exception, because the export of Sail loses some, and our scripts did not repair that. The README of `rv32imc` lists the [sixteen gaps](../cvw-rv32imc/README.md#gaps) in the proofs of both cores that were found and closed, these and the three in the next point among them.
- **In what the claims leave out.** A solver proves the claims that were written, and does not notice one that is missing. This has gone wrong too. The inventory did not claim that Sail raises no exception there. FENCE was compared with Sail only for one start value of three registers, not for every value. And no claim said that an instruction leaves the other registers of Sail unchanged, such as `mstatus`. All three are repaired. Now a solver also checks for the decoder that the claims leave out no result of Sail, except for a list with reasons.
- **Behind an assumption.** The assumptions are listed for each design in [assumptions.txt](assumptions.txt), and a script compares that list with what Yosys has read. Only a reader can judge whether one excludes something that can happen.
- **In the tools.** Yosys, yosys-slang and Sail's export are trusted, with the repairs of the export. A translation can also be kinder than the hardware. For example, the solver gives a memory every row that its address can name, also one that the RTL does not have.
- **In Sail.** Where Sail is wrong, the proof follows Sail.
- **Outside of the core and its configuration.** The uncore and its peripherals, bus errors (the core ignores `HRESP`), debug, synthesis, timing, clock gating, and every other configuration or commit.
- **After certain events.** Nothing is said after an illegal instruction, ECALL, EBREAK, a privileged instruction, or a misaligned access or jump, or about an instruction that the program itself has stored. [Not covered](#not-covered) has the list.

### Joints between the parts

"Solver" means that a claim fails if the two sides do not fit. "Script" means that the scripts or the tools stop, or that both sides read the same file. "Reader only" means that nothing but reading the two texts shows it. For these rows, the last column says what a mistake would hide.
A solver or a script checks 7 of the 13 rows completely, and 6 have a part that only a reader checks.

| Joint | What links the two sides | Checked by |
|---|---|---|
| Register file of the core and its model | Both are in the netlist of the core, with the same inputs and at the size that the core asks for. `regfile_joint.sv` compares them there, in both halves of the clock cycle | solver |
| The rest of the core, with the RTL register file and with the model | `same_but_models.py` walks through both netlists and compares every cell | script |
| Timing of the register file | Its proof lets the inputs change only at the rising edge. `one_edge.py` checks that every register of the core outside of it uses this edge of the one clock | script |
| Description in Theorem 1 and in Theorem 2 | Both read `rv32e_spec.sv`, which has no parameters | script |
| The ten classes of instructions, and all of them | `eq_class`, `eq_only`, and `inventory` over all words that Sail decodes | solver |
| The proof of Theorem 2 assumes an aligned PC | `inv_pcalign` in the proof of Theorem 1 | solver for each side; that they say the same: reader only. Hides an instruction that is wrong at an address that Theorem 2 excludes |
| Settings of the core and of Sail | The description is proved against the RTL with `config.vh` and against Sail with `rv32e.json`. A difference that changes an RV32E instruction makes one of them fail | solver |
| Settings that no RV32E instruction shows | `rv32e.json` has memory at every address, and PMP entries that the core does not have. `wrap.py` stops if the export reads a PMP entry or a memory region | script. The statement itself is only about memory that is accessible at every address |
| Memory | `rv32e_refine.sv` models the bus with one word at an arbitrary address. `begin.sail` replaces Sail's memory functions by hand. Both use the address, bytes and data of the description | reader only. Random programs on Sail's simulator test it. Hides an error in the order of bytes that both have |
| Sail's text and the part that is exported | `extract.py` copies the clauses, and `inventory` shows that none is missing | solver for the list of instructions; reader only for the other text. Hides a function of Sail that was replaced wrongly |
| Sail and its SystemVerilog | `sail_sv.py` repairs known errors of the export. It stops if a wrong width is left, or if `sail_versions.py` finds a lost result | script for these errors; reader only for others. Hides an exception or a result of Sail that differs from the RTL |
| The registers of Sail, and the claims about them | `wrap.py` puts every result that has no port of its own into `Same`, which `eq_same` claims. For the decoder, `determined.py` proves that the claims fix every result | script, and solver for the decoder. That the exceptions in `uncompared.txt` are right: reader only. Hides a change of a register that no claim names |
| Single steps and a whole program | The first state is the same (PC 0x80000000, registers 0), and each step starts where the last one ended | reader only. Hides a wrong start |

One claim about one arbitrary register, word or halfword stands for all of them. This is also an argument that only a reader checks.
Planted and past bugs test all this, but they cannot show that no gap is left.

## What was compared

| | RTL | Specification |
|---|---|---|
| Repository | [openhwfoundation/cvw](https://github.com/openhwfoundation/cvw) | [riscv/sail-riscv](https://github.com/riscv/sail-riscv) |
| Branch | `dh/sail-platform`, the fourth of the five commits of [cvw#2270](https://github.com/openhwfoundation/cvw/pull/2270), not merged; see [The commit of Wally](#the-commit-of-wally) | `master` |
| Tag | none | `0.17.1` |
| Commit | `9d081ced22f9bf5c86476574795bdbc66abb353f` | `23337e32c831e3cb569f5c3ffd7e3bfea1c62524` |
| Date of the commit (UTC) | 2026-12-31 | 2026-12-08 |
| Used | `src/` and `config/`, unchanged | `model/`, unchanged; its export is repaired, see "Weaknesses" |
| Configuration | `config/rv32e/config.vh` of cvw | [sail/rv32e.json](sail/rv32e.json), which is part of the proof |

[The tools and their versions](../cvw-common/README.md#what-the-reported-runs-used) are in the README of `cvw-common`. `formal-wally` prints all this first, and does not run if the Sail model is another commit or was changed.

## Running it

Install the tools as [the main README](../../README.md) says. Then, in this directory:

```bash
../cvw-common/fetch-rtl.sh                                # the unmodified RTL and configurations, into src and config of cvw-common
```

A first try. It proves the pipeline against its one-step specification:

```bash
export PATH=~/riscv-sail-tools/bin:$PATH
try=~/wally-try; mkdir -p $try
./joints.sh ../cvw-common/src $try/rv32e/net_core && OUT=$try/rv32e sby -f -d $try/rv32e/core rv32e.sby core
```

This and the first try of `rv32imc` together took 8 minutes on a busy machine.

The complete check:

```bash
../cvw-common/bin/formal-wally rv32e --tools ~/riscv-sail-tools -j 4
MUTANTS=1 ../cvw-common/bin/formal-wally rv32e --tools ~/riscv-sail-tools -j 4     # also with planted bugs
```

[The README of cvw-common](../cvw-common/README.md) explains the report, and how to try another version of Wally.
The workflow [check-wally](../../.github/workflows/check-wally.yml) runs the first try or the complete check when someone starts it by hand. Both passed there, on x86-64 and on ARM Linux, before this directory was moved. [Times](#times) has the results.

`formal-wally` succeeds only if every step passes, and its report lists every assumption in the elaborated designs.
`../cvw-common/assumptions.py` compares them with `assumptions.txt`, by design, file and source line, and a step fails if there is another one, also one inside `src/`.

`MUTANTS=1` also changes a copy of the RTL in 14 ways, one at a time.
Ten changes break a theorem in a program that starts from reset, among them a byte-sized fetch, a wrong fetch address, and loads and stores of the wrong size.
Three are in the register file, and its comparison with the model finds them.
The other one adds an `assume` to `hazard.sv`, which only the comparison of the assumptions can see.
The unchanged RTL breaks nothing in the first 14 cycles, and the induction shows that it never does.

## Weaknesses

- **No outside review.** An AI wrote the statements, the proofs and these texts. No outside expert has checked them.
- **The Sail side is repaired.** The export of Sail 0.20.3 has errors, and scripts repair the generated text. An error in a repair could hide a difference. Random programs on Sail's own simulator test this, but they prove nothing.
- **The translators are not verified.** Yosys and yosys-slang read both the core and the exported Sail. An error there could hide a difference.
- **Some arguments are on paper.** These are the rows with "reader only" above, and [What you have to trust](#what-you-have-to-trust) has more on them.
- **The proof fits only this RTL.** After a change of the RTL the proof can fail although the core is right, and somebody has to repair the invariants.
- **Only Linux.** The complete check has run on x86-64 and ARM Linux, the one with planted bugs only on x86-64. Nothing of this has run on a Mac.

## Times

All runs are complete runs from a clean clone on 2027-01-01, at the lowest priority on a machine that they shared with other work and with each other. So the wall times say little, and the CPU time is somewhat higher than on a free machine.
All runs in this table were made before this directory had its present place, at the old paths (`cores/cvw-rv32/formal/rv32e`, and `cvw-rv32/formal/rv32e` in `1a13795`).

| Check | Planted bugs | Commit of this repository | Steps, all passed | CPU time | Largest process | Wall time |
|---|---|---|---|---|---|---|
| `rv32e` | without | `1a13795` | 81 | 0.84 core-hours | 4.2 GB | 21 min with 4 jobs |
| `rv32e` | without | `6e6c76c` | 81 | not measured | not measured | 52 min with 2 jobs |
| `rv32e` | with | `1a13795` | 81 | 0.92 core-hours | 4.2 GB | 25 min with 4 jobs |

The full names are `1a13795d0574050e31ef9f2e83a1d89890be58a7` and `6e6c76c2115e4e343a0c971e7963cad0f81e34ee`.
On 2027-01-02 the complete check with all planted bugs passed from the present place too, at commit `93694f0` (`93694f0e71339e12bb6760e396002e731a966de4`): 81 steps, 24 min with 3 jobs, largest process 4.2 GB. Each planted bug had the result of the table below.
No file that a proof or a check reads differs between these commits and the one that you read, except for paths, comments and printed text, for the lists of directories in `formal-wally` and in the last test of `rv32imc`, which follow the new paths, and for one repair that changes no claim and no proof.
**The repair.** Python wrote a cache file (`__pycache__`) next to our scripts during the check of `rv32imc`. Its last test, that no input changed, then failed, although all steps of the proof passed. In the runs above the directory was read-only, and this hid the error. Two runs on GitHub on 2027-01-01 showed it. Now `../cvw-common/clean_env.sh` keeps Python from writing such files, and `check.sh` of `rv32imc` names each input that did change.

With the repair, the complete check without planted bugs ran on free GitHub runners with 2 jobs, in the night to 2027-01-02 UTC, at commit `1407bd1` (`1407bd138c0051cffa551d458d6c384efed0cce4`), also at the old path. All steps passed:

| Check | Machine | Steps, all passed | CPU time | Largest process | Wall time | Log |
|---|---|---|---|---|---|---|
| `rv32e` | x86-64 | 81 | 0.50 core-hours | 4.2 GB | 23 min | [run](https://github.com/davidharrishmc/riscv-sail-proofs/actions/runs/53227844495) |
| `rv32e` | ARM | 81 | 0.61 core-hours | 4.2 GB | 28 min | the same |

From the present place, the complete check without planted bugs passed all 81 steps three times at commit `824692b` (`824692bd026e0de14572a0690e484b7b101ec040`), in the night to 2027-01-02 UTC: on GitHub runners with 2 jobs, x86-64 in 24 min and ARM in 31 min ([run](https://github.com/davidharrishmc/riscv-sail-proofs/actions/runs/53245570039)), and on our machine in 20 min with 3 jobs. Then a second solver for four lemmas on division in `units` of `rv32imc` was added (`z3int` and `ufs_yices` in `lib.sh`), one line of `../cvw-common/sby.sh`, which finds the files of that solver, and the scripts `random_mutants.sh` and `random_places.py`, which the check does not run. The complete check without planted bugs passed all 81 steps with these files on 2027-01-02 UTC, on our machine with 4 jobs, `rv32e` and `rv32imc` together in 1 h 52 min. Commit `646e77a` also passed on GitHub runners: all 81 steps, x86-64 in 37 min and ARM in 31 min ([run](https://github.com/davidharrishmc/riscv-sail-proofs/actions/runs/53278487109)).

The output takes 1.5 GB.

## Planted bugs

With `MUTANTS=1`, the scripts break a copy of the RTL in one place at a time, and check that this is noticed. This tests the scripts and the claims. No part of the proof rests on it.
"From reset" means that a claim fails in a run that begins with reset, on the core with the models of its blocks. "Induction" means that only a step of the proof fails.

| Where | Planted | From reset | Induction | Otherwise |
|---|---|---|---|---|
| RTL of the `rv32e` core | 14 | 10 | 0 | 3 in the register file: its comparison with the model fails. 1: an added assumption, which the comparison with the list finds |
| The same without the register file, at places that Yosys chose (`random_mutants.sh`) | 40 | 25 | 6 | 9 pass and are not explained yet. [random_mutants.md](random_mutants.md) has every place |

`MUTANTS=1` does not run the last row.

## Past bugs

Real bugs of Wally that were fixed between 2024-12-29 and 2026-12-29 were put back into the RTL one at a time, and the proofs of `rv32e` and `rv32imc` were run again. A separate AI agent did this. It wrote down its predictions before the runs.

**This was not a blind test.** The proofs were written after these fixes, by an AI that could read the history of the project. The study first ran on older proofs and on cvw commit a59fb564b. On 2027-01-01 the bugs that concern these two configurations were run again on the proofs of commit `824692b` of this repository, with the RTL that is proved here. The numbers below are from that second run. It left out the covers, the certificates and the comparison with Sail. The unchanged RTL passes the same parts.

Most of the 107 bugs in the study are in parts that this configuration does not have, such as caches, virtual memory and floating point. They say nothing about this proof.

Two of the bugs concern `rv32e`. Both concern [`rv32imc`](../cvw-rv32imc/README.md#past-bugs) too, for which six more do.

| | Bugs that concern it | Caught from reset | Only a helper invariant fails | Not caught |
|---|---|---|---|---|
| `rv32e` | 2 | 0 | 1 | 1 |

- **Only a helper invariant fails.** Bit 0 of a jump target was not cleared in one place. A later multiplexer clears it, so no program sees it.
- **Not caught, and harmless.** A fetch buffer had no reset. This cannot change what a program does in this configuration.

These numbers are too small for a detection rate.

## Blind test with past bugs

Twelve real bugs from the history of CORE-V Wally were put back into the RTL, one at a time, and the proof of `rv32e` was run on each. By the notes of the test, the builder of the proof was not told which bugs were used; no log proves it. Seven of the twelve can change what an `rv32e` program does, and the proof failed for all seven. This is a small test, not a detection rate.

- **Choice.** An AI agent that had not built the proof picked the bugs from the git history. It picked by judgement, not at random, and it knew how the proof works. By its own notes, it predicted before the first run that seven bugs would affect `rv32e` and five would not.
- **The seven: none missed.** The induction failed for each of them. A solver also found a failing run from reset for each, so the errors are real. For four, an open search found it. For the other three, the open search reached its limit of 25 minutes without an answer. A search with restricted inputs then found the run. Those restrictions were chosen by an agent that knew the bugs.
- **The other five.** For two, the induction still passes, as predicted. For three, only the induction fails, and it may start from a state that no program reaches. The open searches for these three reached the time limit, and restricted searches found no failing run. This does not prove that the three are harmless.
- **Version.** The RTL was cvw commit `4a741a101` (2026-12-10). The proof was the first version, of 2026-12-25, with the same claims, specification and register file model as commit `0d269e1b0` in cvw pull request 2234. Only the proof of the core was run, not the complete check. The unchanged RTL passed the same induction, and the restricted searches that found the three bugs. Its open search was not run.
- **How blind it was.** Only the choice of bugs was held back. The bugs and their fixes are public and older than the proof, and the AI that built the proof may have known some of them. We do not claim that every bug was of a kind that the builder had not thought of.
- **Limits.** The number is small, and some of these bugs are easier for this method than a typical bug. The proof and the RTL have changed since then, and the test was not repeated. Do not add these numbers to those of other tests, which used other versions and methods.
