# Proof that the rv32e core implements the Sail RISC-V model

This directory proves that `wallypipelinedcore`, in the `config/rv32e` configuration, runs RV32E instructions the way the official Sail RISC-V model says.
More exactly, the core refines the RV32E instructions extracted from that model, on memory that is accessible at every address and has no side effects, between one reset and the next.
The proof covers programs of any length and any bus and stall timing.
It does not change the RTL.

**Version of Wally.** Commit `9d081ced22f9bf5c86476574795bdbc66abb353f` of 2026-12-31. It is main at `9d7f7c91e73d0d3fed7232852b20b363e8b51c90` of 2026-12-31 and the first four commits of [cvw#2270](https://github.com/openhwfoundation/cvw/pull/2270) (Give Sail and ImperasDV the platform of each Wally configuration), which was open and not merged on 2027-01-01.
The pull request changes no RTL and no `config.vh`, and this proof reads none of the files that it changes. It has a fifth commit, `78f77e5928082f1d11b9778ffe30e75fbf9de43e` of 2027-01-01, which is not in the pinned one and changes nothing for this proof. The proof will move to main when the pull request is merged. [The commit of Wally](../../README.md#the-commit-of-wally) has more.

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
| The register file can do nothing that its model excludes | `regfile_model.sv`, `regfile_joint.sv`, `joints.sh`. [How the model gets into the core](../rv32imc/core/README.md#models-inside-the-core) | Three-step induction, two steps for each clock cycle |
| An extra step for a register file with flip-flops, which this configuration does not use | `regfile_equiv.sv` | Two-step induction |
| `rv32e_spec` agrees with the extracted Sail instructions on every instruction word | `sail/sail_equiv.sv` | One combinational check for each of ten instruction classes |
| The extraction and `rv32e_spec` leave out no instruction of Sail's decoder but those listed below | `sail/rv32e_decode_equiv.sv` | One combinational check over all 2^32 words |
| The extraction agrees with the complete Sail model on samples | `sail/samples.py`, `samples_equiv.sv` | A comparison with runs of the stock simulator. This is a test and not a proof |

Bitwuzla decides every step of the proof.
SymbiYosys runs it: `rv32e.sby` has a task for each design, and `check.sh` reports their results.
The covers and the searches from reset run on the core with the model of the register file, which can do more than the RTL. So a cover shows that this core reaches the state, and not that the RTL does.
The `netlist checks` refuse every start value in the netlists that is not in `../common/joints/starts.txt`. In the comparison with Sail none is allowed.
That would not show a register of Sail that keeps its initial value, because without a clock this is a constant. So the steps `free registers of Sail` take the list of registers from the export, and check in the netlist that each bit of each one is arbitrary before the step (`../common/free_registers.py`).
The comparison of each class also claims that Sail changes no other register: no CSR and none of x16–x31 (`eq_same`). `sail/wrap.py` makes the list from the export. For the decoder, the steps `complete` prove that the claims leave out no result of Sail. [How they do it](../rv32imc/sail/README.md#every-register-of-sail).
`../common/certify.sh` then turns each one into CNF, solves it again with CaDiCaL, and checks CaDiCaL's proof with `cake_lpr`, a proof checker that is itself formally verified.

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

## Running it

Run `bin/formal-wally rv32e --tools <prefix>`, as described in `../README.md`.
It succeeds only if every step passes, and its report lists every assumption in the elaborated designs.
`../common/assumptions.py` compares them with `assumptions.txt`, by design, file and source line, and a step fails if there is another one, also one inside `src/`.

`MUTANTS=1 bin/formal-wally rv32e --tools <prefix>` also changes a copy of the RTL in 14 ways, one at a time.
Ten changes break a theorem in a program that starts from reset, among them a byte-sized fetch, a wrong fetch address, and loads and stores of the wrong size.
Three are in the register file, and its comparison with the model finds them.
The other one adds an `assume` to `hazard.sv`, which only the comparison of the assumptions can see.
The unchanged RTL breaks nothing in the first 14 cycles, and the induction shows that it never does.

## What you have to trust

1. **Translation.** yosys-slang and Yosys read the SystemVerilog correctly, and `../common/induct.py` writes the right CNF.
2. **Checking.** `cake_lpr`, and the machine it runs on. The two solvers do not have to be trusted for the certified steps.
3. **The Sail export.** Sail 0.20.3's SystemVerilog backend, with the repairs in `../common/sail_sv.py`: its arithmetic right shift (used by `sra` and `srai`) is wrong, it does not truncate a sum whose width it computes, it can lose an exception, it gives the update of a slice the wrong width, and a Boolean without a driver has to be arbitrary instead of 0. `sail/extract.py` also binds subtraction to the compiler's `sub_bits`, because sail-riscv's binding does not exist in this backend.
4. **The Sail stand-ins.** `sail/begin.sail` replaces Sail's memory path with one aligned access, because rv32e has no virtual memory, PMP or triggers. `sail/step.sail` is a short version of Sail's step function without traps or interrupts. The decode and execute text of each instruction is copied unchanged. The certificates do not show that the extraction and the repairs keep the meaning of the complete model. The inventory and the samples above check them in part.
5. **The memory model.** `rv32e_refine.sv` models AHB memory that returns the last value written, at every address. `sail/rv32e.json` gives Sail the same platform, one RAM from 0 to 0xFFFFFFFF. It is valid for the stock simulator, which `check.sh` checks. A platform with less memory traps where this one does not: with RAM only at 0x80000000, Sail takes an access fault on `lw x5,0(x0)`.
6. **Two arguments made on paper.** The proof tracks one memory word at an arbitrary address, so it holds for each word and therefore for all of them. If the model of the register file can do everything that the RTL can do, and the rest of the core is the same, then what holds for the core with the model holds for the RTL. The scripts in `../common/joints` that cut out the register file and compare the two netlists are trusted.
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

## Blind test with past bugs

Twelve real bugs from the history of CORE-V Wally were put back into the RTL, one at a time, and the proof of `rv32e` was run on each. By the notes of the test, the builder of the proof was not told which bugs were used; no log proves it. Seven of the twelve can change what an `rv32e` program does, and the proof failed for all seven. This is a small test, not a detection rate.

- **Choice.** An AI agent that had not built the proof picked the bugs from the git history. It picked by judgement, not at random, and it knew how the proof works. By its own notes, it predicted before the first run that seven bugs would affect `rv32e` and five would not.
- **The seven: none missed.** The induction failed for each of them. A solver also found a failing run from reset for each, so the errors are real. For four, an open search found it. For the other three, the open search reached its limit of 25 minutes without an answer. A search with restricted inputs then found the run. Those restrictions were chosen by an agent that knew the bugs.
- **The other five.** For two, the induction still passes, as predicted. For three, only the induction fails, and it may start from a state that no program reaches. The open searches for these three reached the time limit, and restricted searches found no failing run. This does not prove that the three are harmless.
- **Version.** The RTL was cvw commit `4a741a101` (2026-12-10). The proof was the first version, of 2026-12-25, with the same claims, specification and register file model as commit `0d269e1b0` in cvw pull request 2234. Only the proof of the core was run, not the complete check. The unchanged RTL passed the same induction, and the restricted searches that found the three bugs. Its open search was not run.
- **How blind it was.** Only the choice of bugs was held back. The bugs and their fixes are public and older than the proof, and the AI that built the proof may have known some of them. We do not claim that every bug was of a kind that the builder had not thought of.
- **Limits.** The number is small, and some of these bugs are easier for this method than a typical bug. The proof and the RTL have changed since then, and the test was not repeated. Do not add these numbers to those of other tests, which used other versions and methods.
