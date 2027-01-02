# CORE-V Wally rv32e and rv32imc do what the Sail RISC-V model says

**Result.** The complete checks passed: all 81 steps of `rv32e` and all 409 of `rv32imc`. A verified checker accepted 34 and 63 certificates in them. [Times](#times) says which commit ran.
Together with the arguments that only a reader can check, which [What is not proved](#what-is-not-proved) lists, they show that the RTL of `wallypipelinedcore` runs programs of any length as the official Sail RISC-V model 0.17.1 does, with any bus timing, between one reset and the next.
No error was found in the RTL of these two configurations. Their README files also describe a weaker proof for a parameter that neither sets, `EXTERNAL_STALL_SUPPORTED` = 1. `rv32imc` has [one known problem](formal/rv32imc/README.md#known-problem-of-the-rtl) there ([cvw issue 2213](https://github.com/openhwfoundation/cvw/issues/2213)). The proposed fix is [pull request 2214](https://github.com/openhwfoundation/cvw/pull/2214) (Hold off interrupts during ExternalStall). It was not merged on 2027-01-01, and its changes are not in the commit that was proved.

- **RTL.** [CORE-V Wally](https://github.com/openhwfoundation/cvw): the RTL of the main branch of 2026-12-31, unchanged.
- **One pull request that is not merged.** The proofs use a commit that adds settings for the reference models to main, from the first four commits of [pull request 2270](https://github.com/openhwfoundation/cvw/pull/2270) (Give Sail and ImperasDV the platform of each Wally configuration). It is not a fix of the RTL. [The commit of Wally](#the-commit-of-wally) has the details, and "What was compared" the versions of the tools.
- **Configurations.** `config/rv32e`: RV32E, no traps and no privileged modes. `config/rv32imc`: RV32IMC with Zicsr, Zicntr and Zihpm, machine and user mode, interrupts, no caches, virtual memory or PMP. Both are unchanged.
- **Limits.** The uncore, bus errors, debug, and instructions that the program itself has stored are not covered. For `rv32e`, nothing is said after an illegal instruction, ECALL, EBREAK or a misaligned access or jump.
- **Author.** An AI (Claude) wrote these proofs under the direction of a human. No outside expert has reviewed them yet.

Each core has two theorems. Each proof is the evidence that one of them holds:

- **Theorem 1 (RTL vs. One-Step):** the core does the same as a one-step description, for any program of any length. Proved in `core` and `units`; for `rv32e` in its own directory.
- **Theorem 2 (One-Step vs. Sail):** the description does the same as Sail, for every single step. Proved in `sail`, and for compressed instructions, multiply and divide in `units/sail`.

Each core has a README with the exact statement, the assumptions, what is not covered and what you have to trust. This page does not repeat them:

| | Statement and limits | Assumptions in the elaborated designs |
|---|---|---|
| `rv32e` | [formal/rv32e/README.md](formal/rv32e/README.md) | [formal/rv32e/assumptions.txt](formal/rv32e/assumptions.txt) |
| `rv32imc` | [formal/rv32imc/README.md](formal/rv32imc/README.md) | [formal/rv32imc/assumptions.txt](formal/rv32imc/assumptions.txt) |

[formal/README.md](formal/README.md) describes the report, the patches to the Sail side, and how to add a configuration.
The directories have the same places as in cvw, so the scripts find `src` and `config` where they are there.

## The commit of Wally

| | |
|---|---|
| Base | branch `main` of openhwfoundation/cvw, commit `9d7f7c91e73d0d3fed7232852b20b363e8b51c90`, 2026-12-31 |
| Added | the first four commits of [cvw#2270](https://github.com/openhwfoundation/cvw/pull/2270) (Give Sail and ImperasDV the platform of each Wally configuration). On 2027-01-01 it was open and **not merged** |
| Pinned, and proved | the fourth commit of the pull request, `9d081ced22f9bf5c86476574795bdbc66abb353f`, 2026-12-31 |
| Not in the pinned commit | the fifth commit of the pull request, `78f77e5928082f1d11b9778ffe30e75fbf9de43e` (Place Sail's optional device tree in DTIM on Wally configurations without boot ROM), 2027-01-01 |

**The pull request changes no RTL.** `src` and every `config.vh` are those of main. In `src` and `config` it changes only settings of reference models: the `sail.json` of six configurations, and three files for ImperasDV.
The proofs read one of these files, `config/rv32imc/act/sail.json`. There, Sail gets one memory region for each device that `config.vh` has. On main it has one region for all devices, and a boot ROM that this configuration does not have.
`rv32e` reads none of them. It has its own settings for Sail.

**The fifth commit** is newer than the pin. It changes `dtb_address` in the `sail.json` of `rv32i`, `rv32imc` and `rv64i`, and a comment there. This is the address of a device tree, which Sail's simulator can put into memory and into `a1` before a program starts. No claim of these proofs is about it.
We exported Sail again for every comparison of `rv32imc` with the `sail.json` of that commit. All the generated SystemVerilog is identical, byte for byte, to that of the run that is reported here, and Sail's reset gives the same state. This compares the exports. It does not repeat the proof.

`fetch-rtl.sh` gets both commits. `identify.sh` compares them, and `formal-wally` does not run if anything but such settings differs. Both commits and the changed files are in its report.
The proofs will move to main when the pull request is merged.

## What is not proved

A pass means that every step of the proof holds. It does not mean that nothing was missed. **The proof can pass although the core has a bug, if the bug is in one of these places:**

- **Where the parts join.** The proof is made of many separate steps, and some blocks of the core are replaced by a simpler model that has its own proof. The tables below list every place where two parts have to fit together, and say who checks it. This has gone wrong. The proof of `rv32imc` passed with a data memory that was one word too short, and that of `rv32e` could not see a register file of 32 rows, of which only 16 are proved. In both, nothing compared the proved size with the size in the core. And the comparison with Sail could overlook that Sail raises an exception, because the export of Sail loses some, and our scripts did not repair that. The README of `rv32imc` lists the [sixteen gaps](formal/rv32imc/README.md#gaps) in the proofs of both cores that were found and closed, these three and the three in the next point among them.
- **In what the claims leave out.** A solver proves the claims that were written, and does not notice one that is missing. This has gone wrong too. The comparison of the decoder with Sail, `decode` in `rv32imc` and the inventory in `rv32e`, did not claim that Sail raises no exception there. And FENCE of `rv32e` was compared with Sail only for one start value of three registers, not for every value. And no claim said that a load, a store or a fetch leaves the other registers of Sail unchanged, such as `mstatus`. All three are repaired. Now a solver also checks that the claims leave out no result of Sail, except for a list with reasons.
- **Behind an assumption.** The assumptions are listed for each design in `assumptions.txt`, and a script compares that list with what Yosys has read. Only a reader can judge whether one excludes something that can happen.
- **In the tools.** Yosys, yosys-slang and Sail's export are trusted, with the repairs of the export. A translation can also be kinder than the hardware. For example, the solver gives a memory every row that its address can name, also one that the RTL does not have.
- **In Sail, or in a difference from Sail that is allowed.** Where Sail is wrong, the proof follows Sail. The [legal choices](formal/rv32imc/sail/README.md#where-wally-and-sail-make-different-legal-choices) are listed, and so are [three registers](formal/rv32imc/sail/README.md#registers-of-sail-that-no-program-can-read-here) that Sail changes and that no program can read in `rv32imc`.
- **Outside of the core and its configuration.** The uncore and its peripherals, bus errors (the core ignores `HRESP`), debug, synthesis, timing, clock gating, and every other configuration or commit.
- **After certain events.** For `rv32e`, nothing is said after an illegal instruction, ECALL, EBREAK, a privileged instruction, or a misaligned access or jump. For both, nothing is said about an instruction that the program itself has stored.

### Joints between the parts

"Solver" means that a claim fails if the two sides do not fit. "Script" means that the scripts or the tools stop, or that both sides read the same file. "Reader only" means that nothing but reading the two texts shows it. For these rows, the last column says what a mistake would hide.
In `rv32e`, a solver or a script checks 7 of the 13 rows completely, and 6 have a part that only a reader checks. In `rv32imc` it is 11 of the 23 rows, and 12 have such a part.

**`rv32e`**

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

**`rv32imc`**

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
| Settings of the core and of Sail | The description is proved against the RTL with `config.vh` and against Sail with `sail.json`. A difference makes one of them fail, unless it is listed under [legal choices](formal/rv32imc/sail/README.md#where-wally-and-sail-make-different-legal-choices) | solver |
| Memory maps of the core and of Sail | `sail_only` and `wally_only` compare them for every address, size, load and store, and `fault` in `fetch` for every fetch. The accesses that only one accepts are listed in [the memory map](formal/rv32imc/sail/README.md#the-memory-map) and in the claims themselves | solver. That the listed differences are allowed: reader only. Hides an access that the core should accept or refuse, but does not |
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
| Branch | `dh/sail-platform`, the fourth of the five commits of [cvw#2270](https://github.com/openhwfoundation/cvw/pull/2270), not merged; see [above](#the-commit-of-wally) | `master` |
| Tag | none | `0.17.1` |
| Commit | `9d081ced22f9bf5c86476574795bdbc66abb353f` | `23337e32c831e3cb569f5c3ffd7e3bfea1c62524` |
| Date of the commit (UTC) | 2026-12-31 | 2026-12-08 |
| Used | `src/` and `config/`, unchanged | `model/`, unchanged; its export is repaired, see "Weaknesses" |

The two cores give the Sail model different configurations:

| Proof | Configuration of the RTL | Configuration of Sail |
|---|---|---|
| `rv32e` | `config/rv32e/config.vh` of cvw | [formal/rv32e/sail/rv32e.json](formal/rv32e/sail/rv32e.json), which is part of the proof |
| `rv32imc` | `config/rv32imc/config.vh` of cvw | `config/rv32imc/act/sail.json` of cvw, the same commit as the RTL |

The reported runs ended on 2027-01-01, on x86-64 Linux, with these tools:

| Tool | Version |
|---|---|
| SymbiYosys | 0.70-9, commit 79fc9ed, from the OSS CAD Suite of 2026-11-16 |
| Yosys and yosys-smtbmc | 0.71+34, commit e419c4eef, from the same suite |
| yosys-slang | commit fc131711d4e8, with slang 12.1.0 |
| Bitwuzla | 0.9.1 |
| Yices | 2.7.0 |
| cvc5 | 1.0.1-dev.2, commit 77d0bec48 |
| CaDiCaL | 2.1.3 |
| `cake_lpr` | commit 2f20b1486c7c, 2026-12-15 |
| Sail | 0.20.3, commit 60695b1ea377, with z3 4.13.0 |
| `sail_riscv_sim` | 0.17.1 |

`formal-wally` prints the same facts first (`SOURCE`, `RUN` and `TOOL`), and puts them into the report and the logs. It does not run if the Sail model is another commit or was changed.
`./identify.sh ~/riscv-sail-tools/sail-riscv` prints only these lines.

## Running it

Install the tools as [the main README](../../README.md) says. Then, in this directory:

```bash
./fetch-rtl.sh                                            # the unmodified RTL and configurations, into src and config
```

A first try. It proves each pipeline against its one-step specification, and the jumps and branches of that specification against Sail. It took 8 minutes on a busy machine:

```bash
export PATH=~/riscv-sail-tools/bin:$PATH
try=~/wally-try; mkdir -p $try
(cd formal/rv32e && ./joints.sh ../../src $try/rv32e/net_core && OUT=$try/rv32e sby -f -d $try/rv32e/core rv32e.sby core)
(cd formal/rv32imc/core && ./joints.sh ../../../src $try/rv32imc/net_core && OUT=$try/rv32imc sby -f -d $try/rv32imc/core core.sby core)
ONLY=jump formal/rv32imc/sail/check.sh ~/riscv-sail-tools/sail-riscv/model $try/sail 1
```

The complete checks:

```bash
bin/formal-wally rv32e rv32imc --tools ~/riscv-sail-tools -j 4
MUTANTS=1 bin/formal-wally rv32e rv32imc --tools ~/riscv-sail-tools -j 4     # also with planted bugs, which takes hours more
```

- The last line is `ALL STEPS PASSED`, and the exit code is 0, only if every step passed.
- `PASS` and `FAIL` mean what the main README says. `formal-wally` prints `PASS` also for a certificate that `cake_lpr` accepted. The report calls it "PASS, proof checked by cake_lpr", and `formal/<config>/work/check.log` has `CHECKED`.
- The report, `formal/work/report.md`, lists the assumptions that Yosys has read in the elaborated designs, the RTL included. `ASSUME` in `check.log` means the same.
- The report also says if a file of the RTL or of the proofs differs from its commit.

### Another version of Wally

```bash
./fetch-rtl.sh main                                       # the newest main branch, or any commit
```

`formal-wally` then says at the start, at the end and in the title of the report that this is not the pinned commit. It does the same if you change a file of the RTL.
If a step fails there, the RTL can still be right: the invariants name internal signals, and a change can break them. A counterexample from reset shows a program.
Until the pull request above is merged, main also has another memory map for the Sail side of `rv32imc` than the one that is proved here.
Without an argument, `fetch-rtl.sh` goes back to the pinned commit. It replaces `src` and `config` only if they are unchanged.

The workflow [check-wally](../../.github/workflows/check-wally.yml) runs the first try or a complete check, for the pinned commit or for the newest main branch, when someone starts it by hand. The first try and both complete checks passed there, on x86-64 and on ARM Linux. [Times](#times) has the results.

## Weaknesses

- **No outside review.** An AI wrote the statements, the proofs and these texts. No outside expert has checked them.
- **The Sail side is repaired.** The export of Sail 0.20.3 has errors, and scripts repair the generated text. An error in a repair could hide a difference. `rv32e` tests this with random programs on Sail's own simulator. `rv32imc` has no such test.
- **The translators are not verified.** Yosys and yosys-slang read both the core and the exported Sail. An error there could hide a difference.
- **Some steps have no certificate.** Four lemmas on division rest on one solver, and other steps of the multiplier, the divider and the memories on two or three that agree. The README of `rv32imc` lists them.
- **Some arguments are on paper.** These are the rows with "reader only" above, and the two READMEs have more on them.
- **The proof fits only this RTL.** After a change of the RTL the proof can fail although the core is right, and somebody has to repair the invariants.
- **Only Linux.** The complete checks have run on x86-64 and ARM Linux, those with planted bugs only on x86-64. Nothing of this has run on a Mac.

## Times

All runs are complete runs from a clean clone on 2027-01-01, at the lowest priority on a machine that they shared with other work and with each other. So the wall times say little, and the CPU time is somewhat higher than on a free machine.

| Check | Planted bugs | Commit of this repository | Steps, all passed | CPU time | Largest process | Wall time |
|---|---|---|---|---|---|---|
| `rv32e` | without | `1a13795` | 81 | 0.84 core-hours | 4.2 GB | 21 min with 4 jobs |
| `rv32e` | without | `6e6c76c` | 81 | not measured | not measured | 52 min with 2 jobs |
| `rv32e` | with | `1a13795` | 81 | 0.92 core-hours | 4.2 GB | 25 min with 4 jobs |
| `rv32imc` | without | `1a13795` | 409 | 4.6 core-hours | 12.3 GB | 3 h 2 min with 4 jobs |
| `rv32imc` | without | `a6617c1` | 409 | 4.0 core-hours | 12.3 GB | 2 h 3 min with 4 jobs |
| `rv32imc` | with | `1a13795` | 409 | 8.5 core-hours | 12.3 GB | 7 h 48 min with 4 jobs |

The full names are `1a13795d0574050e31ef9f2e83a1d89890be58a7`, `6e6c76c2115e4e343a0c971e7963cad0f81e34ee` and `a6617c1a82065931fb06dc98be91ae006e062c27`.
In `1a13795` this directory was `cvw-rv32` at the top of the repository. It is `cores/cvw-rv32` in the other two and now. So the runs with planted bugs were made before this change of paths. From the new place, five planted bugs were run alone and caught: `quot_rem`, `mul_stall`, `c_lui_zero`, `load_byte` and `assume_nostall`.
No file that a proof or a check reads differs between these three commits and the one that you read, except for paths, comments and printed text in `bin/formal-wally`, `identify.sh` and `fetch-rtl.sh`, and for one repair that changes no claim and no proof.
**The repair.** Python wrote a cache file (`__pycache__`) next to our scripts during the check of `rv32imc`. Its last test, that no input changed, then failed, although all steps of the proof passed. In the runs above the directory was read-only, and this hid the error. Two runs on GitHub on 2027-01-01 showed it. Now `formal/common/clean_env.sh` keeps Python from writing such files, and `check.sh` names each input that did change.

With the repair, the complete checks without planted bugs ran on free GitHub runners with 2 jobs, in the night to 2027-01-02 UTC, at commit `1407bd1` (`1407bd138c0051cffa551d458d6c384efed0cce4`). All steps passed:

| Check | Machine | Steps, all passed | CPU time | Largest process | Wall time | Log |
|---|---|---|---|---|---|---|
| `rv32e` | x86-64 | 81 | 0.50 core-hours | 4.2 GB | 23 min | [run](https://github.com/davidharrishmc/riscv-sail-proofs/actions/runs/53227844495) |
| `rv32e` | ARM | 81 | 0.61 core-hours | 4.2 GB | 28 min | the same |
| `rv32imc` | x86-64 | 409 | 3.7 core-hours | 11.3 GB | 2 h 5 min | [run](https://github.com/davidharrishmc/riscv-sail-proofs/actions/runs/53227831316) |
| `rv32imc` | ARM | 409 | 3.1 core-hours | 11.4 GB | 1 h 43 min | the same |

`step` in `formal/rv32imc/sail` alone needs the 12.3 GB of memory. The output takes 1.5 GB for `rv32e` and 3.7 GB for `rv32imc`, and 11.8 GB for `rv32imc` with planted bugs.

## Planted bugs

With `MUTANTS=1`, the scripts break a copy of the RTL or the specification in one place at a time, and check that this is noticed. This tests the scripts and the claims. No part of the proof rests on it.
"From reset" means that a claim fails in a run that begins with reset, on the core with the models of its blocks. "Induction" means that only a step of the proof fails.

| Where | Planted | From reset | Induction | Otherwise |
|---|---|---|---|---|
| RTL of the `rv32e` core | 14 | 10 | 0 | 3 in the register file: its comparison with the model fails. 1: an added assumption, which the comparison with the list finds |
| RTL of the `rv32imc` core | 54 | 39 | 2: the limit of 2^16 cycles on WFI, which no search from reset reaches | 11 in the register file, the memories, the multiplier or the divider: the comparison with the model fails. 1: an added assumption. 1 is missed (`decomp_shared`), and `units` catches it |
| RTL of multiplier, divider and decompressor | 20 | | | 20: a named claim of `units` fails |
| Specification of `rv32imc` | 33 | | | 33: the comparison with Sail fails |
| Claims of the comparison of `rv32imc` with Sail | 5, one claim or exception taken away in each | | | 5: the check `complete` names the register that no claim is about |
| Repair of the Sail export | 3 | | | 3: the check at its end refuses the export |
| The same, with that check turned off | 1 | | | 1: a claim about the length of a vector fails |

## Past bugs

Real bugs of Wally that were fixed between 2024-12-29 and 2026-12-29 were put back into the RTL one at a time, and the proofs were run again. A separate AI agent did this. It wrote down its predictions before the runs.

**This was not a blind test.** The proofs were written after these fixes, by an AI that could read the history of the project. It ran on the version of the proofs before the last changes, on cvw commit a59fb564b, and was not repeated.

Most of the 107 bugs in the study are in parts that these two configurations do not have, such as caches, virtual memory and floating point. They say nothing about these proofs.

| | Bugs that concern it | Caught from reset | Only a helper invariant fails | Not caught |
|---|---|---|---|---|
| `rv32imc` | 8 | 4 | 1 | 3 |
| `rv32e` | 2, both also in `rv32imc` | 0 | 1 | 1 |

- **Caught from reset.** Two bugs in illegal instructions and counters that do not exist, one in `mstatus.MPP`, and one in the divider, which was also in the list of planted bugs.
- **Only a helper invariant fails.** Bit 0 of a jump target was not cleared in one place. A later multiplexer clears it, so no program sees it.
- **Not caught, and harmless.** A fetch buffer had no reset, and bits of `mstatus` for absent modes were writable. Neither can change what a program does in these configurations.
- **Not caught, because the proof had a gap.** The local memories of `rv32imc` were one word too short, and a program that uses the last word can see this. The proof replaces the memories by models, and proves the RTL of the memories separately, at one size. Nothing compared that size with the one that the core asks for. The gap is closed now: the models fail with any other size. The data memory with one word less is one of the planted bugs above (`dtim_short`). The proof before this change passes with it, and the proof here fails from reset.

These numbers are too small for a detection rate.

For an early version of the proof of `rv32e` there was a [blind test with past bugs](formal/rv32e/README.md#blind-test-with-past-bugs) as well.
