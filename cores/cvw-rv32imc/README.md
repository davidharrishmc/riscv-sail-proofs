# Proof that the rv32imc core does what the Sail RISC-V model says

This directory proves that the RTL of `wallypipelinedcore`, in the `config/rv32imc` configuration, runs programs as the official Sail RISC-V model 0.17.1 does.
More exactly, the core refines instructions and a step function extracted from that model, on the memory map below, between one reset and the next.
The configuration has RV32I, M, Zca, Zicsr, Zicntr and Zihpm, machine and user mode, and no caches, virtual memory or PMP.
The proof covers programs of any length, any bus and stall timing, and interrupts at any time.
It does not change the RTL.

**Version of Wally.** Commit `9d081ced22f9bf5c86476574795bdbc66abb353f` of 2026-12-31. It is main at `9d7f7c91e73d0d3fed7232852b20b363e8b51c90` of 2026-12-31 and the first four commits of [cvw#2270](https://github.com/openhwfoundation/cvw/pull/2270) (Give Sail and ImperasDV the platform of each Wally configuration), which was open and not merged on 2027-01-01.
The pull request changes no RTL and no `config.vh`. It has a fifth commit, `78f77e5928082f1d11b9778ffe30e75fbf9de43e` of 2027-01-01, which is not in the pinned one. The SystemVerilog that Sail exports with its settings is identical. That compares the exports and does not repeat the proof. This proof reads one file that it changes, `config/rv32imc/act/sail.json`, the settings of Sail. The proof will move to main when the pull request is merged. [The commit of Wally](../../README.md#the-commit-of-wally) has more.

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

Each piece assumes something about the others. This table lists these assumptions and what proves them. [What is not proved](../../README.md#what-is-not-proved) says for each joint whether a solver, a script or only a reader checks that the two sides say the same.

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
- The SystemVerilog that Sail exports can lose an exception, so a claim that Sail raises none could hold although it did. `common/sail_sv.py` now puts these exceptions back, and stops if one is still lost. It also repairs two wrong lengths of slices. And `decode` and the comparison of the compressed instructions did not say everywhere that Sail throws no exception. Now each comparison does.

Two conditions have no machine-checked proof:

1. **One memory or two.** The condition on stored instructions above is not proved for any program. The programmer has to meet it.
2. **The joining itself.** No solver has checked the statement as a whole. It follows from the pieces by the arguments in item 6 of the next list.

## What you have to trust

This is beyond the list in `../rv32e/README.md`. Items 1 to 3 of that list (translation, checking and the Sail export) apply here too, and so does its `begin.sail`, which `units` uses. The other items are about rv32e's own theorem.

1. **More changes to Sail's SystemVerilog**, in `sail/wrap.py` and `units/sail/wrap.py`. Their headers list them. In `units`, signed division uses `sdiv.svh`, which is proved equal.
2. **Hand-written Sail** that stands in for what another part proves: `step.sail`, `data.sail`, `memory.sail`, `top.sail`, `jump.sail`, `arith.sail` and `access.sail` in `sail`, and `units/sail/step.sail`.
3. **Changes to the official Sail text** that make the export possible. `sail/extract.py`, `sail/decode.py` and `units/sail/extract.py` list them in their headers. Where a function is left out because no program reaches it, a failing assertion takes its place, so that is not trusted.
4. **The configuration.** The stock simulator accepts both `config/rv32imc/act/sail.json` and the copy for the export, which `check.sh` checks. `sail/config.py` prepares `config/rv32imc/act/sail.json` for the export: `num_triggers` is 1 instead of 0, although there are no triggers, and the memory regions are copied to separate names.
5. **Solvers and Sail's interpreter, where there is no certificate:**
   - The interpreter runs Sail's `reset()` once. It has no input.
   - Four lemmas on division in `units` rest on one solver: `step1_quot` and `step2_rem` on Bitwuzla, and `unique_result` and `width_` on cvc5. They are facts of arithmetic and do not involve the RTL. z3 and cvc5 also prove `unique_result` for integers of any size.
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

## Running it

Run `bin/formal-wally rv32imc --tools <prefix>`, as described in `../README.md`.
It starts from nothing, runs `core`, `units` and `sail`, and succeeds only if every step in `steps.txt` passes.
The run took 2 to 3 hours with 4 jobs on a busy machine, and `step` in `sail` alone needs 12 GB of memory.
`MUTANTS=1 bin/formal-wally rv32imc` also checks that broken RTL and broken specifications are caught, and takes longer: all of it took 7 hours 48 minutes with 4 jobs on the same machine.
Each directory also has its own `check.sh` and a README with the details.

SymbiYosys runs the solver steps of `core` and `sail`, from `core/core.sby` and `sail/sail.sby`.
`units` calls Yosys and the solvers from scripts instead, because most of its proofs are ladders: each step assumes what the steps before it have proved.
One short function in `units/lib.sh` builds all of them, where SymbiYosys would need a generated task for each step and solver, and a wrapper around its solver call for the uninterpreted functions of `units/uf.v`.
