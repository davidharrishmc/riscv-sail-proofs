# Proof that the rv32imc core does what the Sail RISC-V model says

**Result.** The complete check passed: all 409 steps. A verified checker accepted 63 certificates in them. [Times](#times) says which commit ran.
Together with the arguments that only a reader can check, which [What is not proved](#what-is-not-proved) lists, they show that the RTL of `wallypipelinedcore` runs programs of any length as the official Sail RISC-V model 0.17.1 does, with any bus timing, between one reset and the next.
No error was found in the RTL of this configuration. This page also describes a weaker proof for a parameter that it does not set, `EXTERNAL_STALL_SUPPORTED` = 1. There is [one known problem](#known-problem-of-the-rtl) there ([cvw issue 2213](https://github.com/openhwfoundation/cvw/issues/2213)). The proposed fix is [pull request 2214](https://github.com/openhwfoundation/cvw/pull/2214) (Hold off interrupts during ExternalStall). It was not merged on 2027-01-01, and its changes are not in the commit that was proved.

- **RTL.** [CORE-V Wally](https://github.com/openhwfoundation/cvw): the RTL of the main branch of 2026-12-31, unchanged.
- **One pull request that is not merged.** The proof uses a commit that adds settings for the reference models to main, from the first four commits of [pull request 2270](https://github.com/openhwfoundation/cvw/pull/2270) (Give Sail and ImperasDV the platform of each Wally configuration). It is not a fix of the RTL. [The commit of Wally](#the-commit-of-wally) has the details.
- **Configuration.** `config/rv32imc`: RV32IMC with Zicsr, Zicntr and Zihpm, machine and user mode, interrupts, no caches, virtual memory or PMP. It is unchanged.
- **Limits.** The uncore, bus errors, debug, and instructions that the program itself has stored are not covered.
- **Author.** An AI (Claude) wrote this proof under the direction of a human. No outside expert has reviewed it yet.

The proof has two theorems:

- **Theorem 1 (RTL vs. One-Step):** the core does the same as a one-step description, for any program of any length. Proved in `core` and `units`.
- **Theorem 2 (One-Step vs. Sail):** the description does the same as Sail, for every single step. Proved in `sail`, and for compressed instructions, multiply and divide in `units/sail`.

[cvw-rv32e](../cvw-rv32e/README.md) is the proof of a smaller configuration. Each of the two reads some files of the other, and [cvw-common](../cvw-common/README.md) has the scripts and the RTL for both.

This directory proves that the RTL of `wallypipelinedcore`, in the `config/rv32imc` configuration, runs programs as the official Sail RISC-V model 0.17.1 does.
More exactly, the core refines instructions and a step function extracted from that model, on the memory map below, between one reset and the next.
The configuration has RV32I, M, Zca, Zicsr, Zicntr and Zihpm, machine and user mode, and no caches, virtual memory or PMP.
The proof covers programs of any length, any bus and stall timing, and interrupts at any time.
It does not change the RTL.

## The commit of Wally

| | |
|---|---|
| Base | branch `main` of openhwfoundation/cvw, commit `9d7f7c91e73d0d3fed7232852b20b363e8b51c90`, 2026-12-31 |
| Added | the first four commits of [cvw#2270](https://github.com/openhwfoundation/cvw/pull/2270) (Give Sail and ImperasDV the platform of each Wally configuration). On 2027-01-01 it was open and **not merged** |
| Pinned, and proved | the fourth commit of the pull request, `9d081ced22f9bf5c86476574795bdbc66abb353f`, 2026-12-31 |
| Not in the pinned commit | the fifth commit of the pull request, `78f77e5928082f1d11b9778ffe30e75fbf9de43e` (Place Sail's optional device tree in DTIM on Wally configurations without boot ROM), 2027-01-01 |

**The pull request changes no RTL.** `src` and every `config.vh` are those of main. In `src` and `config` it changes only settings of reference models: the `sail.json` of six configurations, and three files for ImperasDV.
This proof reads one of these files, `config/rv32imc/act/sail.json`. There, Sail gets one memory region for each device that `config.vh` has. On main it has one region for all devices, and a boot ROM that this configuration does not have.
[`rv32e`](../cvw-rv32e/README.md) reads none of them. It has its own settings for Sail.

**The fifth commit** is newer than the pin. It changes `dtb_address` in the `sail.json` of `rv32i`, `rv32imc` and `rv64i`, and a comment there. This is the address of a device tree, which Sail's simulator can put into memory and into `a1` before a program starts. No claim of the proof is about it.
We exported Sail again for every comparison of `rv32imc` with the `sail.json` of that commit. All the generated SystemVerilog is identical, byte for byte, to that of the run that is reported here, and Sail's reset gives the same state. This compares the exports. It does not repeat the proof.

`../cvw-common/fetch-rtl.sh` gets both commits. `../cvw-common/identify.sh` compares them, and `formal-wally` does not run if anything but such settings differs. Both commits and the changed files are in its report.
The proof will move to main when the pull request is merged.

## The statement

Take the core that `config/rv32imc/config.vh` describes, unchanged. It has `EXTERNAL_STALL_SUPPORTED` = 0, so the input `ExternalStall` has no effect.
Hold `reset` high for at least two cycles. From then on, compare the core with Sail, configured by `config/rv32imc/act/sail.json`:

> The core retires or traps instructions one at a time, in the order in which Sail steps through them. After each one, x1–x31, the program counter, the privilege mode, the CSRs and every word of data memory are what Sail's `try_step` gives from the state before it.
> An instruction other than WFI takes at most 29 cycles in which the bus is ready.
> Each load or store to a peripheral that does not trap makes exactly one bus transfer, with the address, size and data of the instruction. Nothing else makes one.

This holds until one of the events under *Where the statement stops*, and with the following understanding.

- **Counters and time.** Before each step, Sail is given the core's value of `mcycle`, `time` and `mhpmcounter3`–`6`, because the two do not count the same things. That `mcycle` counts clock cycles is proved separately. `minstret` is compared like any other CSR.
- **Accesses to peripherals.** For a load, Sail is given the word that the bus returned, and the address, size and data of a store are compared with Sail's. At seven words, Sail answers from its own CLINT and interrupt generator: 0x02000000, 0x02004000, 0x02004004, 0x0200BFF8, 0x0200BFFC, 0x0C000000 and 0x0C000004. There, the statement compares how the instruction uses the word that the device gives, and what a store sends to it. It does not say that the two devices hold the same values.
- **Interrupts.** Sail takes every pending and enabled interrupt before its next instruction. The core does too, except that it first retires a completed bus access or a WFI that has waited, and may first take an exception of that instruction. In these cases Sail is given the interrupt one step later. None of these instructions can see the difference.
- **WFI.** Sail takes many steps to wait, and they count as one instruction. Sail also stops waiting after 200 steps. The core waits until an interrupt is pending, or in user mode with `mstatus.TW` = 1 for 2^16 cycles, so Sail is told to stop only then.
- **Progress.** The 29 cycles count only those in which the bus is ready. If the bus holds the core forever, nothing has to retire.
- **Legal choices.** Where the ISA allows several results and the two differ, Sail continues from the core's result. This happens when `mtvec` is written with mode 2 or 3, when `mcause` is written with an unsupported code, and in the time that WFI waits. `sail/README.md` lists them with the reasons.

### Where the statement stops

- The program makes an access to a peripheral that only one of the two platforms accepts. `sail/README.md` lists all of these, and `access` proves that the list is exact.
- The program fetches an instruction that it has stored. The core has separate instruction and data memories at the same addresses, and Sail has one memory. For the same reason, both memories must start with the same contents.
- `reset` returns. After two cycles of it, the statement starts again, with memory as it then is. A store can write before it retires. If reset comes between the two, its data stays in the memory or the peripheral although it never retired.

### A weaker statement with `EXTERNAL_STALL_SUPPORTED` = 1

The `extstall_` derivatives set this parameter, so that an external tracer can stall the core. For `rv32imc` with the parameter at 1, the step `core_extstall` proves the statement with these changes:

- It also stops when an interrupt goes away during `ExternalStall`. The core then has a known problem (see below).
- The 29 cycles count only while `ExternalStall` is low, too.
- `ExternalStall` keeps every instruction from retiring and raises the stall signals. It does not freeze the core: a bus transfer goes on, so a store can reach a peripheral during the stall, and a flush can still remove younger instructions.

`units` and `sail` serve both statements. They are built with `config.vh`, where the parameter is 0, but contain no module that reads it.

## How the pieces join

```text
 wallypipelinedcore           core/     rv32imc_spec.sv      sail/     Sail 0.17.1
 with models of its       ----------->  rv32imc_priv.sv  ----------->  try_step
 five blocks                            (one instruction)
      ^                                    ^        ^
      | core/                              |        | units/
 irom, dtim, regfile,                      |     decompress.sv = Sail's compressed instructions
 timing of div.sv                          | units/
                                        mul.sv, div.sv = Sail's MUL, DIV, REM
```

`core` and the RTL blocks of `units` prove **Theorem 1 (RTL vs. One-Step)**. `sail` and the comparisons with Sail in `units/sail` prove **Theorem 2 (One-Step vs. Sail)**.

1. **`core`** proves that the pipeline runs each instruction as a one-step specification says, by induction over clock cycles. Five blocks are replaced by small models. The multiplier and divider models return arbitrary results.
2. **`units`** proves that the real multiplier and divider return the results that Sail gives, and that the decompressor turns each 16-bit instruction into one with the same effect in Sail.
3. **`sail`** proves that one step of the specification is one step of Sail.

Each piece assumes something about the others. This table lists these assumptions and what proves them. [Joints between the parts](#joints-between-the-parts) says for each joint whether a solver, a script or only a reader checks that the two sides say the same.

| Piece | Relies on | Proved by |
|---|---|---|
| `core` | The register file, the memories and the timing of the multiplier and divider behave like the models | `joint` steps of `core`: `regfile_joint.sv` of `rv32e`, `mem_joint.sv` and `mdu_joint.sv`, inside the netlist of the core |
| `core` | The product, quotient and remainder of the operands in `mdu_operands.sv` | `units`: `step4_thm`, `mul_case.sv`, `thm_result`. `thm_divsize` in `core` shows that they are about a divider with the same parameters |
| `units` | The operands in `mdu_operands.sv` are those of the instruction, and the division starts in reset | `core`: `thm_muldiv`, `thm_mulflush`, and the same reset |
| `core`, `sail` | `decompress.sv`, which the specification uses too, is right | `units`: `decompress_equiv.sv` |
| `units` | Only Zca clauses match a 16-bit word | `sail`: `decode` (`kept`) |
| `units`, `sail` | The PC is even | `core`: `inv_pcalign`; `sail`: `inv_out`, `inv_spec` |
| `units`, `sail` | `misa` has C and M set, and the CSRs have only the bits of this configuration | `sail`: `reset` for the first state, and `inv_out` and `inv_spec` for every later one |
| `sail`: `step` | How fetches, loads and stores end | `sail`: `fetch` and `access` |
| `sail`: `step` | The other instructions retire, set the next PC and change no CSR | `sail`: `jump` and `arith` |
| `sail` | The value that an M instruction writes | `units`: `mdu_sail.sv`; `sail`: `muldiv` for the choice of the half |

### Gaps

A search for something that one piece assumes and no other proves, and later a study with past bugs and a comparison with the proof of another core, found sixteen gaps, between the pieces or in what a piece claims, in the proofs of both cores. All are closed:

- Arithmetic instructions that name x16–x31 had no link to Sail, because the link went through rv32e, which has only x1–x15. The `arith` part now compares them directly.
- `step` ran no arithmetic, jump, M or FENCE instruction, so `minstret`, interrupts and the CSRs were argued on paper for them. It now runs all instructions, and `jump` and `arith` prove that these change no other state.
- Nothing showed that the specification's own result satisfies the invariant of `step` where Wally makes a different legal choice than Sail. `inv_spec` does.
- Sail's reset was known to satisfy that invariant, but not to give the state that `core` starts from. `reset` now checks this.
- The models of the multiplier and the divider hold their outputs after a flush, and nothing proved that the RTL does. `step5_hold` and `thm_keep` do.
- That no other extension's clause matches a 16-bit word was not proved in `units`. `decode` proves it.
- `units` used another Sail configuration than `sail`. Both now use the one in `config/rv32imc/act`.
- `core` had to describe writes to `minstret` and `minstreth` as the RTL did them, and not as Sail does. The RTL now follows the ISA, and `core` and `sail` use the same rule.
- `core` proved the RTL of its memories at one size, and nothing compared it with the size that the core asks for. So the proof passed with a data memory that was one word too short. The memories are now proved inside the core, at the size that they have there.
- The same was true for the register file. For `rv32imc`, a program would have shown the difference, but the proof of `rv32e` could not see it. The register file is now proved inside the core too, in both.
- The model of the instruction memory gave the contents of its row even before the first read after power-up, which the RTL need not do. Nothing but reading the two texts could show that. The model now gives any value until the first read. The proof passes with it, so this hid no error.
- For `rv32e`, FENCE was compared with Sail only for the initial values of `menvcfg`, `senvcfg` and `henvcfg`, although the text said that every register starts arbitrary. `wrap.py` now removes these initial values, as it did for `rv32imc`, and a step of each comparison with Sail (`free registers`) fails if a register has a value before the step. With the old files it finds these three.
- The comparison of a compressed instruction with its expansion in Sail left out the registers that are arrays, `mhpmcounter` and `mhpmevent`. Sail passes them on unchanged for all of these instructions, so this hid no error. The claim `Same` now includes them.
- Some comparisons with Sail did not say that Sail leaves its other registers alone. `access` and `fetch` had no claim about `mstatus`, the privilege mode, the PC and the other CSRs, and `step` none about registers that this configuration does not have, such as `stvec`. `rv32e` compared only x1–x15, the next PC and memory. Each comparison now has such a claim, and a step of its own (`complete`) proves that the claims leave out no result of Sail but the listed ones.
- Nothing showed that a step of Sail ends in the hart state (active, or waiting after WFI) from which the next step starts in the proof. The claim `linked` of `step` does.
- The SystemVerilog that Sail exports can lose an exception, so a claim that Sail raises none could hold although it did. `../cvw-common/sail_sv.py` now puts these exceptions back, and stops if one is still lost. It also repairs two wrong lengths of slices. And `decode` and the comparison of the compressed instructions did not say everywhere that Sail throws no exception. Now each comparison does.

Two conditions have no machine-checked proof:

1. **One memory or two.** The condition on stored instructions above is not proved for any program. The programmer has to meet it.
2. **The joining itself.** No solver has checked the statement as a whole. It follows from the pieces by the arguments in item 6 of the next list.

## What you have to trust

This is beyond the list in `../cvw-rv32e/README.md`. Items 1 to 3 of that list (translation, checking and the Sail export) apply here too, and so does its `begin.sail`, which `units` uses. The other items are about rv32e's own theorem.

1. **More changes to Sail's SystemVerilog**, in `sail/wrap.py` and `units/sail/wrap.py`. Their headers list them. In `units`, signed division uses `sdiv.svh`, which is proved equal.
2. **Hand-written Sail** that stands in for what another part proves: `step.sail`, `data.sail`, `memory.sail`, `top.sail`, `jump.sail`, `arith.sail` and `access.sail` in `sail`, and `units/sail/step.sail`.
3. **Changes to the official Sail text** that make the export possible. `sail/extract.py`, `sail/decode.py` and `units/sail/extract.py` list them in their headers. Where a function is left out because no program reaches it, a failing assertion takes its place, so that is not trusted.
4. **The configuration.** The stock simulator accepts both `config/rv32imc/act/sail.json` and the copy for the export, which `check.sh` checks. `sail/config.py` prepares `config/rv32imc/act/sail.json` for the export: `num_triggers` is 1 instead of 0, although there are no triggers, and the memory regions are copied to separate names.
5. **Solvers and Sail's interpreter, where there is no certificate:**
   - The interpreter runs Sail's `reset()` once. It has no input.
   - Four lemmas on division in `units` have two solvers and no certificate: `step1_quot` and `step2_rem` Bitwuzla and Yices, and `unique_result` and `width_` cvc5 and z3. Yices gets a formula in which `units/sdiv_def.v` has written signed division with unsigned division. They are facts of arithmetic and do not involve the RTL. z3 and cvc5 also prove `unique_result` for integers of any size.
   - The memories in `core` are too large to certify. Bitwuzla, Yices and z3 agree on them.
   - Two or more solvers agree on the other steps of `units` that have no certificate.
   - Bitwuzla decides all covers. They only show that the proofs are not empty.
   - Everything else has a certificate from CaDiCaL that the verified checker `cake_lpr` has checked: the core's induction, its register file, the timing of the multiplier and divider, the comparison with `rv32e_spec`, every solver proof in `sail`, and the steps of `units` that the report marks so.
6. **Arguments on paper:**
   - The core proof tracks one arbitrary halfword of the instruction memory and one arbitrary word of the data memory. So it holds for every one.
   - A block may be replaced by a model that can do everything that the block can do. A solver proves that for each block, inside the core. That this is enough is the argument.
   - The steps join to a run: the first states are equal, each step from equal states gives equal states, and the invariant holds in each.
   - Within a step, `fetch`, `decode`, `step`, `access`, `jump`, `arith` and `units` look at pieces of the same Sail text. What a stand-in in one of them returns is what the others prove.
   - Giving Sail an interrupt one step later, as described above, is allowed because an interrupt may arrive at any time.
   - What is proved with unknown functions in place of `*`, `/` and `%` (`units/uf.v`) holds for the real ones.
   - The three joins that `units/README.md` lists in its item 7.
7. **The statement itself.** It says in words what the assertions named `thm_*` in `core`, `units` and the assertions in `sail/*_equiv.sv` say.

## What is assumed

- `reset` is high in the first cycle, and nothing is claimed until it has been high for two cycles in a row. This is the only assumption about the RTL's environment. Bus responses, stalls, interrupts and `time` are arbitrary.
- The first program counter and the contents of memory. The core starts at 0x80000000. Sail's simulator sets its first PC and loads memory outside the model, and must do the same.
- Every other assumption is in the table above, selects a case, or is a lemma that is proved by itself. The READMEs of the parts explain each one.

`assumptions.txt` lists them for each elaborated design, by source file and line.
`check.sh` compares the list with what Yosys has read, and fails if there is another one, also one inside `src/`.
In `units`, a later step of a proof also assumes what an earlier step has proved. Those have to come from an `assert` in the source, which the comparison checks.

## What is not covered

- What peripherals do, the values that they return, and everything else outside the core. The core ignores `HRESP`, so a program does not see a bus error.
- Which events `mhpmcounter3`–`6` count, and how `time` advances.
- Bus errors, beyond the core ignoring them, and full compliance with the AHB protocol. `core/README.md` lists what is proved about the transfers.
- Debug, synthesis, physical timing, clock gating cells other than their model, and other configurations. The only exception is `EXTERNAL_STALL_SUPPORTED` = 1, as said above.
- Errors in the Sail model. If Sail and the ISA manual differ, this proof follows Sail.

## Known problem of the RTL

No fix was merged on 2027-01-01, and the commit that is proved here has none.

| Error | Issue | Fix in cvw |
|---|---|---|
| During `ExternalStall`, an interrupt that goes away can make the core lose an instruction | [cvw 2213](https://github.com/openhwfoundation/cvw/issues/2213) | proposed: [pull request 2214](https://github.com/openhwfoundation/cvw/pull/2214) (Hold off interrupts during ExternalStall), an open draft |

**Interrupt withdrawn during `ExternalStall`.** An instruction can be lost: it turns into a NOP. This needs `EXTERNAL_STALL_SUPPORTED` = 1, so `rv32imc` itself does not have the problem. `core/README.md` describes it, and `core/check.sh` shows from reset that the core with the parameter at 1 still has it.
The runs reported here do not include the proposed fix. [Pull request 2251](https://github.com/openhwfoundation/cvw/pull/2251) (Hold off exceptions during ExternalStall) builds on 2214 and is about exceptions. It was an open draft on 2027-01-01 too.

Two earlier problems are fixed, and the proof now requires the fixed behavior:

- An instruction that wrote one half of `minstret` could still increment the other half ([issue 2220](https://github.com/openhwfoundation/cvw/issues/2220), fixed by [pull request 2227](https://github.com/openhwfoundation/cvw/pull/2227), Fix RV32 counter writes to suppress the increment in both halves, merged on 2026-12-30).
- A read of `mip` could return 1 in bit 9 without supervisor mode (no issue of its own; fixed by the second commit of [pull request 2224](https://github.com/openhwfoundation/cvw/pull/2224), csri: read mip.SEIP as zero when S mode is not supported, merged on 2026-12-25).

The proofs in `units` and `sail` found no further problem.

## What is not proved

A pass means that every step of the proof holds. It does not mean that nothing was missed. **The proof can pass although the core has a bug, if the bug is in one of these places:**

- **Where the parts join.** The proof is made of many separate steps, and some blocks of the core are replaced by a simpler model that has its own proof. The table below lists every place where two parts have to fit together, and says who checks it. This has gone wrong. The proof passed with a data memory that was one word too short, because nothing compared the proved size with the size in the core. And the comparison with Sail could overlook that Sail raises an exception, because the export of Sail loses some, and our scripts did not repair that. [Gaps](#gaps) lists the sixteen gaps in the proofs of `rv32imc` and `rv32e` that were found and closed, these and those in the next point among them.
- **In what the claims leave out.** A solver proves the claims that were written, and does not notice one that is missing. This has gone wrong too. The comparison of the decoder with Sail, `decode`, did not claim that Sail raises no exception there. And no claim said that a load, a store or a fetch leaves the other registers of Sail unchanged, such as `mstatus`. Both are repaired. Now a solver also checks that the claims leave out no result of Sail, except for a list with reasons.
- **Behind an assumption.** The assumptions are listed for each design in [assumptions.txt](assumptions.txt), and a script compares that list with what Yosys has read. Only a reader can judge whether one excludes something that can happen.
- **In the tools.** Yosys, yosys-slang and Sail's export are trusted, with the repairs of the export. A translation can also be kinder than the hardware. For example, the solver gives a memory every row that its address can name, also one that the RTL does not have.
- **In Sail, or in a difference from Sail that is allowed.** Where Sail is wrong, the proof follows Sail. The [legal choices](sail/README.md#where-wally-and-sail-make-different-legal-choices) are listed, and so are [three registers](sail/README.md#registers-of-sail-that-no-program-can-read-here) that Sail changes and that no program can read here.
- **Outside of the core and its configuration.** The uncore and its peripherals, bus errors (the core ignores `HRESP`), debug, synthesis, timing, clock gating, and every other configuration or commit.
- **After certain events.** Nothing is said about an instruction that the program itself has stored. [Where the statement stops](#where-the-statement-stops) has the list.

### Joints between the parts

"Solver" means that a claim fails if the two sides do not fit. "Script" means that the scripts or the tools stop, or that both sides read the same file. "Reader only" means that nothing but reading the two texts shows it. For these rows, the last column says what a mistake would hide.
A solver or a script checks 11 of the 23 rows completely, and 12 have a part that only a reader checks.
"As in `rv32e`" means the row of [the table of `rv32e`](../cvw-rv32e/README.md#joints-between-the-parts) about the same joint.

| Joint | What links the two sides | Checked by |
|---|---|---|
| Register file and its timing | As in `rv32e`, with 32 registers | as in `rv32e` |
| The rest of the core, with the RTL blocks and with the models | As in `rv32e`, for every block that a model replaces | as in `rv32e` |
| Instruction and data memories and their models | As for the register file: both are in the netlist of the core, at the size that the core asks for, and `mem_joint.sv` compares them | solver |
| Parameters of the divider | `thm_divsize` compares those of the instance in the core with `config.vh`, which the proofs of the divider use | solver |
| Timing of the multiplier and the divider | In the same way: `mdu_joint.sv` compares when a result changes and how long the divider takes | solver |
| Width of the multiplier | The connections in `mdu.sv` need equal widths, or yosys-slang refuses the core | script |
| Results of multiplier and divider | `mdu_operands.sv` says to which operands a result belongs. `core` proves that these are the operands of the instruction, and `units` that the RTL gives the result for them. Both read this file | script, and solver on each side |
| These results and Sail | `units` and `sail` use the same `mdu_result.sv` | script, and solver on each side |
| Compressed instructions | The core and the description use the same `decompress.sv`, so the proof of Theorem 1 cannot see an error in it. `units` proves it against Sail | solver. `units` assumes an even PC and `misa.C` = 1, which `core` and `sail` prove. That they say the same: reader only. Hides a wrong expansion in a case that `units` excludes |
| Description in the three parts | All read `rv32imc_spec.sv` and `rv32imc_priv.sv` with the parameters of `config.vh` | script |
| `step` and the other parts of `sail` | `step` assumes how fetches, data accesses, and the instructions that it leaves out end. `fetch`, `access`, `jump`, `arith` and `decode` prove that | reader only. Hides an outcome that `step` assumes and no other part proves |
| Bits of the CSRs that never change | `step` proves an invariant. The other parts of `sail` assume parts of it, with the constants written again by hand | reader only. Hides an error in a state that a wrong constant excludes |
| First state | `core` starts with its own list of values, and `reset.py` runs Sail's `reset()` and compares with a second list | reader only. Hides a CSR that starts with another value than in Sail |
| Settings of the core and of Sail | The description is proved against the RTL with `config.vh` and against Sail with `sail.json`. A difference makes one of them fail, unless it is listed under [legal choices](sail/README.md#where-wally-and-sail-make-different-legal-choices) | solver |
| Memory maps of the core and of Sail | `sail_only` and `wally_only` compare them for every address, size, load and store, and `fault` in `fetch` for every fetch. The accesses that only one accepts are listed in [the memory map](sail/README.md#the-memory-map) and in the claims themselves | solver. That the listed differences are allowed: reader only. Hides an access that the core should accept or refuse, but does not |
| Sail's own CLINT and interrupt generator | `eq_reg`, `dev_msip`, `dev_time` and `dev_sig` compare which word a load gets and what a store changes, at the seven words that Sail answers | solver. That Wally's devices hold the same values is not claimed |
| One memory in Sail, two in the core | Same contents at the start, and the program does not fetch what it has stored | reader only. Hides every error that needs such a program |
| Interrupts | Sail may get an interrupt one step later than the core shows it | reader only. Hides an interrupt that is taken too late in a way that a program can see |
| Sail's text and the part that is exported | `decode` proves that no instruction is missing. The hand-written parts are listed in the README of `sail` | solver for the list of instructions; reader only for the other text. Hides a function of Sail that was replaced wrongly |
| Sail and its SystemVerilog | As in `rv32e`, but without random programs | as in `rv32e` |
| Steps of one unit | A later step assumes what an earlier one proved, and `assumptions.py` checks that it was a claim. The 16 cases of the multiplier are run by a list | script; that the cases cover all operands: reader only. Hides a wrong product in a case that is left out |
| The registers of Sail, and the claims about them | `determined.py` proves for each part of `sail` that the claims fix every result of Sail. In `units`, `wrap.py` puts every result into `Same` | solver. That the exceptions in `uncompared.txt` are right: reader only. Hides a change of a register that no claim names |
| Single steps and a whole program | `step` proves that its invariant holds again after each step | solver for the invariant; reader only for the rest, as in `rv32e` |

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
| Configuration | `config/rv32imc/config.vh` of cvw | `config/rv32imc/act/sail.json` of cvw, the same commit as the RTL |

[The tools and their versions](../cvw-common/README.md#what-the-reported-runs-used) are in the README of `cvw-common`. `formal-wally` prints all this first, and does not run if the Sail model is another commit or was changed.

## Running it

Install the tools as [the main README](../../README.md) says. Then, in this directory:

```bash
../cvw-common/fetch-rtl.sh                                # the unmodified RTL and configurations, into src and config of cvw-common
```

A first try. It proves the pipeline against its one-step specification, and the jumps and branches of that specification against Sail:

```bash
export PATH=~/riscv-sail-tools/bin:$PATH
try=~/wally-try; mkdir -p $try
(cd core && ./joints.sh ../../cvw-common/src $try/rv32imc/net_core && OUT=$try/rv32imc sby -f -d $try/rv32imc/core core.sby core)
ONLY=jump sail/check.sh ~/riscv-sail-tools/sail-riscv/model $try/sail 1
```

This and the first try of `rv32e` together took 8 minutes on a busy machine.

The complete check:

```bash
../cvw-common/bin/formal-wally rv32imc --tools ~/riscv-sail-tools -j 4
MUTANTS=1 ../cvw-common/bin/formal-wally rv32imc --tools ~/riscv-sail-tools -j 4     # also with planted bugs
```

[The README of cvw-common](../cvw-common/README.md) explains the report, and how to try another version of Wally.
The workflow [check-wally](../../.github/workflows/check-wally.yml) runs the first try or the complete check when someone starts it by hand. Both passed there, on x86-64 and on ARM Linux, before this directory was moved. [Times](#times) has the results.

`formal-wally` starts from nothing, runs `core`, `units` and `sail`, and succeeds only if every step in `steps.txt` passes.
The run took 2 to 3 hours with 4 jobs on a busy machine, and `step` in `sail` alone needs 12 GB of memory.
`MUTANTS=1` also checks that broken RTL and broken specifications are caught, and takes longer: all of it took 7 hours 48 minutes with 4 jobs on the same machine.
Each directory also has its own `check.sh` and a README with the details.

SymbiYosys runs the solver steps of `core` and `sail`, from `core/core.sby` and `sail/sail.sby`.
`units` calls Yosys and the solvers from scripts instead, because most of its proofs are ladders: each step assumes what the steps before it have proved.
One short function in `units/lib.sh` builds all of them, where SymbiYosys would need a generated task for each step and solver, and a wrapper around its solver call for the uninterpreted functions of `units/uf.v`.

## Weaknesses

- **No outside review.** An AI wrote the statements, the proofs and these texts. No outside expert has checked them.
- **The Sail side is repaired.** The export of Sail 0.20.3 has errors, and scripts repair the generated text. An error in a repair could hide a difference. [`rv32e`](../cvw-rv32e/README.md#samples-from-the-stock-simulator) tests this with random programs on Sail's own simulator. This proof has no such test.
- **The translators are not verified.** Yosys and yosys-slang read both the core and the exported Sail. An error there could hide a difference.
- **Some steps have no certificate.** Steps of the multiplier, the divider and the memories, and four lemmas on division, rest on two or three solvers that agree. [What you have to trust](#what-you-have-to-trust) lists them.
- **Some arguments are on paper.** These are the rows with "reader only" above, and [What you have to trust](#what-you-have-to-trust) has more on them.
- **The proof fits only this RTL.** After a change of the RTL the proof can fail although the core is right, and somebody has to repair the invariants.
- **Only Linux.** The complete check has run on x86-64 and ARM Linux, the one with planted bugs only on x86-64. Nothing of this has run on a Mac.

## Times

All runs are complete runs from a clean clone on 2027-01-01, at the lowest priority on a machine that they shared with other work and with each other. So the wall times say little, and the CPU time is somewhat higher than on a free machine.
All runs in this table were made before this directory had its present place, at the old paths (`cores/cvw-rv32/formal/rv32imc`, and `cvw-rv32/formal/rv32imc` in `1a13795`).

| Check | Planted bugs | Commit of this repository | Steps, all passed | CPU time | Largest process | Wall time |
|---|---|---|---|---|---|---|
| `rv32imc` | without | `1a13795` | 409 | 4.6 core-hours | 12.3 GB | 3 h 2 min with 4 jobs |
| `rv32imc` | without | `a6617c1` | 409 | 4.0 core-hours | 12.3 GB | 2 h 3 min with 4 jobs |
| `rv32imc` | with | `1a13795` | 409 | 8.5 core-hours | 12.3 GB | 7 h 48 min with 4 jobs |

The full names are `1a13795d0574050e31ef9f2e83a1d89890be58a7` and `a6617c1a82065931fb06dc98be91ae006e062c27`.
On 2027-01-02 the complete check with all planted bugs passed from the present place too, at commit `93694f0` (`93694f0e71339e12bb6760e396002e731a966de4`): 409 steps, 5 h 6 min with 3 jobs, largest process 12.2 GB. Each planted bug had the result of the table below.
No file that a proof or a check reads differs between these commits and the one that you read, except for paths, comments and printed text, for the lists of directories in `formal-wally` and in the last test of `rv32imc`, which follow the new paths, and for one repair that changes no claim and no proof.
**The repair.** Python wrote a cache file (`__pycache__`) next to our scripts during the check of `rv32imc`. Its last test, that no input changed, then failed, although all steps of the proof passed. In the runs above the directory was read-only, and this hid the error. Two runs on GitHub on 2027-01-01 showed it. Now `../cvw-common/clean_env.sh` keeps Python from writing such files, and `check.sh` of `rv32imc` names each input that did change.

With the repair, the complete check without planted bugs ran on free GitHub runners with 2 jobs, in the night to 2027-01-02 UTC, at commit `1407bd1` (`1407bd138c0051cffa551d458d6c384efed0cce4`), also at the old path. All steps passed:

| Check | Machine | Steps, all passed | CPU time | Largest process | Wall time | Log |
|---|---|---|---|---|---|---|
| `rv32imc` | x86-64 | 409 | 3.7 core-hours | 11.3 GB | 2 h 5 min | [run](https://github.com/davidharrishmc/riscv-sail-proofs/actions/runs/53227831316) |
| `rv32imc` | ARM | 409 | 3.1 core-hours | 11.4 GB | 1 h 43 min | the same |

From the present place, the complete check without planted bugs passed all 409 steps three times at commit `824692b` (`824692bd026e0de14572a0690e484b7b101ec040`), in the night to 2027-01-02 UTC: on GitHub runners with 2 jobs, x86-64 in 2 h 5 min and ARM in 1 h 10 min ([run](https://github.com/davidharrishmc/riscv-sail-proofs/actions/runs/53245557777)), and on our machine in 2 h 4 min with 4 jobs. Then a second solver for four lemmas on division in `units` of `rv32imc` was added (`z3int` and `ufs_yices` in `lib.sh`), with four new steps, one line of `../cvw-common/sby.sh`, which finds the files of that solver, and the scripts `random_mutants.sh` and `random_places.py`, which the check does not run. The complete check without planted bugs passed all 413 steps with these files on 2027-01-02 UTC, on our machine with 4 jobs, `rv32e` and `rv32imc` together in 1 h 52 min. Commit `646e77a` also passed on GitHub runners: all 413 steps, x86-64 in 2 h 20 min and ARM in 1 h 42 min ([run](https://github.com/davidharrishmc/riscv-sail-proofs/actions/runs/53278497328)).

`step` in `sail` alone needs the 12.3 GB of memory. The output takes 3.7 GB, and 11.8 GB with planted bugs.

## Planted bugs

With `MUTANTS=1`, the scripts break a copy of the RTL or the specification in one place at a time, and check that this is noticed. This tests the scripts and the claims. No part of the proof rests on it.
"From reset" means that a claim fails in a run that begins with reset, on the core with the models of its blocks. "Induction" means that only a step of the proof fails.

| Where | Planted | From reset | Induction | Otherwise |
|---|---|---|---|---|
| RTL of the `rv32imc` core | 54 | 39 | 2: the limit of 2^16 cycles on WFI, which no search from reset reaches | 11 in the register file, the memories, the multiplier or the divider: the comparison with the model fails. 1: an added assumption. 1 is missed (`decomp_shared`), and `units` catches it |
| The same without the register file, the memories, the multiplier and the divider, at places that Yosys chose (`core/random_mutants.sh`) | 60 | 36 | 5 | 19 pass and are not explained yet. [random_mutants.md](core/random_mutants.md) has every place. `MUTANTS=1` does not run these |
| RTL of multiplier, divider and decompressor | 20 | | | 20: a named claim of `units` fails |
| Specification of `rv32imc` | 33 | | | 33: the comparison with Sail fails |
| Claims of the comparison of `rv32imc` with Sail | 5, one claim or exception taken away in each | | | 5: the check `complete` names the register that no claim is about |
| Repair of the Sail export | 3 | | | 3: the check at its end refuses the export |
| The same, with that check turned off | 1 | | | 1: a claim about the length of a vector fails |

## Past bugs

Real bugs of Wally that were fixed between 2024-12-29 and 2026-12-29 were put back into the RTL one at a time, and the proofs of `rv32e` and `rv32imc` were run again. A separate AI agent did this. It wrote down its predictions before the runs.

**This was not a blind test.** The proofs were written after these fixes, by an AI that could read the history of the project. The study first ran on older proofs and on cvw commit a59fb564b. On 2027-01-01 the bugs that concern these two configurations were run again on the proofs of commit `824692b` of this repository, with the RTL that is proved here. The numbers below are from that second run. It left out the covers, the certificates and the comparison with Sail. The unchanged RTL passes the same parts; its open-ended search from reset was stopped, because the induction already covers every length.

Most of the 107 bugs in the study are in parts that this configuration does not have, such as caches, virtual memory and floating point. They say nothing about this proof.

Eight of the bugs concern `rv32imc`. Two of them concern [`rv32e`](../cvw-rv32e/README.md#past-bugs) too.

| | Bugs that concern it | Caught from reset | Caught in the proof of a memory | Only a helper invariant fails | Not caught |
|---|---|---|---|---|---|
| `rv32imc` | 8 | 4 | 1 | 1 | 2 |

- **Caught from reset.** Two bugs in illegal instructions and counters that do not exist, one in `mstatus.MPP`, and one in the divider, which was also in the list of planted bugs. The first three are shown by a program, the last by a run of the divider alone.
- **Only a helper invariant fails.** Bit 0 of a jump target was not cleared in one place. A later multiplexer clears it, so no program sees it.
- **Not caught, and harmless.** A fetch buffer had no reset, and bits of `mstatus` for absent modes were writable. Neither can change what a program does in this configuration.
- **Caught in the proof of a memory; the first study missed it, because the proof had a gap.** The local memories of `rv32imc` were one word too short, and a program that uses the last word can see this. The proof replaces the memories by models, and proves the RTL of the memories separately, at one size. Nothing compared that size with the one that the core asks for. The gap is closed now: the models fail with any other size. With this bug `thm_ramsize` fails at step 0 of the proof of the data memory, and the netlist checks fail too. No run of a program shows it. The data memory with one word less is one of the planted bugs above (`dtim_short`). The proof before this change passes with it, and the proof here fails from reset.

These numbers are too small for a detection rate.
