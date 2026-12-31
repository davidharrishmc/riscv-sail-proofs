# CORE-V Wally rv32e and rv32imc do what the Sail RISC-V model says

**Result.** The complete checks passed: all 67 steps of `rv32e` and all 338 of `rv32imc`. A verified checker accepted 30 and 47 certificates in them.
They prove that the RTL of `wallypipelinedcore` runs programs of any length as the official Sail RISC-V model 0.17.1 does, with any bus timing, between one reset and the next.
No error was found in the RTL of these two configurations. Their README files also describe a weaker proof for a parameter that neither sets, `EXTERNAL_STALL_SUPPORTED` = 1. `rv32imc` has [one known problem](formal/rv32imc/README.md#known-problem-of-the-rtl) there.

- **RTL.** [CORE-V Wally](https://github.com/openhwfoundation/cvw), main branch, unchanged.
- **Versions.** "What was compared" has the exact commits, dates and tools.
- **Configurations.** `config/rv32e`: RV32E, no traps and no privileged modes. `config/rv32imc`: RV32IMC with Zicsr, Zicntr and Zihpm, machine and user mode, interrupts, no caches, virtual memory or PMP. Both are unchanged.
- **Limits.** The uncore, bus errors, debug, and instructions that the program itself has stored are not covered. For `rv32e`, nothing is said after an illegal instruction, ECALL, EBREAK or a misaligned access or jump.
- **Author.** An AI (Claude) wrote these proofs under the direction of a human. No outside expert has reviewed them yet.

Each proof has a README with the exact statement, the assumptions, what is not covered and what you have to trust. This page does not repeat them:

| | Statement and limits | Assumptions in the elaborated designs |
|---|---|---|
| `rv32e` | [formal/rv32e/README.md](formal/rv32e/README.md) | [formal/rv32e/assumptions.txt](formal/rv32e/assumptions.txt) |
| `rv32imc` | [formal/rv32imc/README.md](formal/rv32imc/README.md) | [formal/rv32imc/assumptions.txt](formal/rv32imc/assumptions.txt) |

[formal/README.md](formal/README.md) describes the report, the patches to the Sail side, and how to add a configuration.
The directories have the same places as in cvw, so the scripts find `src` and `config` where they are there.

## What was compared

| | RTL | Specification |
|---|---|---|
| Repository | [openhwfoundation/cvw](https://github.com/openhwfoundation/cvw) | [riscv/sail-riscv](https://github.com/riscv/sail-riscv) |
| Branch | `main` | `master` |
| Tag | none | `0.17.1` |
| Commit | `9d7f7c91e73d0d3fed7232852b20b363e8b51c90` | `23337e32c831e3cb569f5c3ffd7e3bfea1c62524` |
| Date of the commit (UTC) | 2026-12-31 | 2026-12-08 |
| Used | `src/` and `config/`, unchanged | `model/`, unchanged; its export is repaired, see "Weaknesses" |

The two proofs give the Sail model different configurations:

| Proof | Configuration of the RTL | Configuration of Sail |
|---|---|---|
| `rv32e` | `config/rv32e/config.vh` of cvw | [formal/rv32e/sail/rv32e.json](formal/rv32e/sail/rv32e.json), which is part of the proof |
| `rv32imc` | `config/rv32imc/config.vh` of cvw | `config/rv32imc/act/sail.json` of cvw, the same commit as the RTL |

The reported runs ended on 2026-12-31, on x86-64 Linux, with these tools:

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

Install the tools as [the main README](../README.md) says. Then, in this directory:

```bash
./fetch-rtl.sh                                            # the unmodified RTL and configurations, into src and config
```

A first try. It proves each pipeline against its one-step specification, and the jumps and branches of that specification against Sail. It took 8 minutes on a busy machine:

```bash
export PATH=~/riscv-sail-tools/bin:$PATH
mkdir -p ~/wally-try
(cd formal/rv32e && sby -f -d ~/wally-try/rv32e rv32e.sby core)
(cd formal/rv32imc/core && sby -f -d ~/wally-try/rv32imc core.sby core)
ONLY=jump formal/rv32imc/sail/check.sh ~/riscv-sail-tools/sail-riscv/model ~/wally-try/sail 1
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
Without an argument, `fetch-rtl.sh` goes back to the pinned commit. It replaces `src` and `config` only if they are unchanged.

The workflow [check-wally](../.github/workflows/check-wally.yml) runs the first try or a complete check, for the pinned commit or for the newest main branch, when someone starts it by hand. It has not run yet.

## Weaknesses

- **No outside review.** An AI wrote the statements, the proofs and these texts. No outside expert has checked them.
- **The complete checks have not yet run from this repository.** They passed in the cvw repository, where the proofs were written, on the same RTL and the same proof files and scripts. Only `bin/formal-wally` and the texts differ.
- **The Sail side is repaired.** The export of Sail 0.20.3 has errors, and scripts repair the generated text. An error in a repair could hide a difference. `rv32e` tests this with random programs on Sail's own simulator. `rv32imc` has no such test.
- **The translators are not verified.** Yosys and yosys-slang read both the core and the exported Sail. An error there could hide a difference.
- **Some steps have no certificate.** Four lemmas on division rest on one solver, and other steps of the multiplier, the divider and the memories on two or three that agree. The README of `rv32imc` lists them.
- **Some arguments are on paper.** The two READMEs list them.
- **The proof fits only this RTL.** After a change of the RTL the proof can fail although the core is right, and somebody has to repair the invariants.
- **Only x86-64 Linux.** Nothing of this has run on ARM Linux or a Mac.

## Times

On a shared machine, with 4 jobs at the lowest priority, so the wall times say little:

| Check | Planted bugs | Steps | Wall time |
|---|---|---|---|
| `rv32e` | with | 67 | 28 min |
| `rv32imc` | without | 338 | 1 h 53 min |
| `rv32imc` | with | 338 | 4 h 8 min |

`step` in `formal/rv32imc/sail` alone needs about 8 GB of memory. The output takes 0.6 GB for `rv32e` and 3.8 GB for `rv32imc`.

## Planted bugs

With `MUTANTS=1`, the scripts break a copy of the RTL or the specification in one place at a time, and check that this is noticed. This tests the scripts and the claims. No part of the proof rests on it.
"From reset" means that a claim fails in a run that begins with reset, so the bug is real. "Induction" means that only a step of the proof fails.

| Where | Planted | From reset | Induction | Otherwise |
|---|---|---|---|---|
| RTL of the `rv32e` core | 11 | 10 | 0 | 1: an added assumption, which the comparison with the list finds |
| RTL of the `rv32imc` core | 44 | 40 | 2: the limit of 2^16 cycles on WFI, which no search from reset reaches | 1: an added assumption. 1 is missed (`decomp_shared`), and `units` catches it |
| RTL of multiplier, divider and decompressor | 20 | | | 20: a named claim of `units` fails |
| Specification of `rv32imc` | 31 | | | 31: the comparison with Sail fails |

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

These numbers are too small for a detection rate. For `rv32e`, a small blind test with other past bugs was made as well. Its summary is not here yet.
