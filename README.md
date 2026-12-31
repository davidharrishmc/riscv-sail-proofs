# Proofs against the Sail RISC-V model

This repository holds finished formal proofs against the official [Sail RISC-V model](https://github.com/riscv/sail-riscv), with everything needed to run them again.
Each proof has its own directory. Its README states exactly what is proved, what is left out, and what you have to trust.

**Who made this.** The proofs, the scripts and the texts were written by an AI (Claude, from Anthropic) under the direction of a human.
No outside expert has reviewed them yet. Please read them with that in mind.
The solvers check the logic, but only a reader can check that the right thing was proved. Every README lists where to look.
Repeating a proof needs no AI. [The role of AI](#the-role-of-ai) says more.

## Cores (RTL)

A proof in this section is about the RTL of one exact version of one core, in one configuration.
It says: for programs of any length, the core does what the Sail model says, under the assumptions and within the limits that the README of the core lists.
It says nothing about other versions or configurations, synthesis or physical timing.

| Core | RTL | Sail model | Configuration | Result | Not covered, among others |
|---|---|---|---|---|---|
| [CV32E40P](cv32e40p-v1/README.md) | branch `master`, tag `cv32e40p_v1.0.0`, commit 120ac3ee, 2020-12-08 | branch `master`, tag `0.17.1`, commit 23337e32, 2026-12-08 | RV32IMC, machine mode, no FPU, no PULP extensions | Every step passes. No error of the RTL was found. | debug, bus errors, FPU, PULP, platform interrupts 16-31 against Sail |
| [CORE-V Wally](wally/README.md) | branch `main`, no tag, commit 9d7f7c91, 2026-12-31 | branch `master`, tag `0.17.1`, commit 23337e32, 2026-12-08 | `rv32e`: RV32E, no traps | Every step passes. No error of this RTL was found. | everything after an illegal instruction, ECALL, EBREAK or misaligned access; uncore, bus errors |
| [CORE-V Wally](wally/README.md) | branch `main`, no tag, commit 9d7f7c91, 2026-12-31 | branch `master`, tag `0.17.1`, commit 23337e32, 2026-12-08 | `rv32imc`: RV32IMC, machine and user mode, interrupts | Every step passes. No error of this RTL was found. | uncore, bus errors, debug, instructions that the program has stored |

### How a proof works

![The RTL and the official Sail model are each compared with a one-step description. Proof 1 covers any program of any length, proof 2 covers each single step.](figures/two-proofs.svg)

The one-step description divides a hard problem into two easier ones. Proof 1 is about the pipeline, and proof 2 is about the meaning of each instruction.
**You do not have to trust this description.** If it said something else than Sail, proof 2 would fail, and if the RTL did something else than it says, proof 1 would fail.

The next figure shows the files and the tools. Large pages are source files, boxes are tools, and small pages are the files that a tool writes. File names can differ between cores.

![The source files, the tools that read them, and the files that each tool writes, down to the results PASS and CHECKED](figures/tool-flow.svg)

You do have to trust the translation of Sail to SystemVerilog with its repairs, and Yosys. For CV32E40P and Wally `rv32e`, random programs that run on Sail's own simulator test the description and that translation.
The figure leaves out the separate proofs of large units, such as a multiplier or a divider. Some steps have no certificate, and then two different solvers have to agree, except for four lemmas of Wally `rv32imc` that rest on one. The README of each core says which.

### Running a check of a core

You need an x86-64 or ARM (aarch64) Linux machine with `bash`, `curl`, `git`, `make`, `patch`, `perl`, `python3` (3.9 or later) and a C++ compiler that knows C++20.
A Mac with Apple silicon works too. It needs the Xcode command line tools, [Homebrew](https://brew.sh), and `brew install bash coreutils findutils flock gmp gnu-sed grep opam pkgconf`.
`install-tools.sh` builds Sail there, which takes longer than a download.

No root access is needed. The tools take 2.6 GB of disk space, and the output of a complete check takes up to 4 GB.

For CV32E40P:

```bash
./install-tools.sh ~/riscv-sail-tools                 # once
export PATH=~/riscv-sail-tools/bin:$PATH
cd cv32e40p-v1
./fetch-rtl.sh                                        # the unmodified RTL, from GitHub
./check.sh ~/riscv-sail-tools/sail-riscv ~/cv32e40p-out 2
```

The last line runs the complete check with 2 jobs. It takes hours and needs a process of 10 GB.
[cv32e40p-v1/README.md](cv32e40p-v1/README.md) has a short first try that takes minutes.

For Wally, with the same tools:

```bash
cd wally
./fetch-rtl.sh
bin/formal-wally rv32e rv32imc --tools ~/riscv-sail-tools -j 4
```

This runs the two complete checks with 4 jobs, takes hours, and needs a process of 8 GB. [wally/README.md](wally/README.md) has a first try too.

The reported results come from x86-64 Linux. ARM Linux and macOS are new: the first try of CV32E40P passes on both, and the complete check has not finished on them yet. Nothing of Wally has run on them.
The workflow [check-cv32e40p-v1](.github/workflows/check-cv32e40p-v1.yml) runs the first try on all three kinds of machine, or the complete check on x86-64 and ARM Linux, when someone starts it by hand.
[check-wally](.github/workflows/check-wally.yml) does the same for Wally on the two kinds of Linux. It has not run yet.

`install-tools.sh` installs the tools for the proofs of cores, in fixed versions. Except for Verilator, they are the ones that the proofs used:

| Tool | Version | Used for |
|---|---|---|
| OSS CAD Suite | 2026-11-16 | Yosys with yosys-slang, SymbiYosys (for Wally), yosys-smtbmc, Bitwuzla, Yices, cvc5, Verilator |
| Sail | 0.20.3, with its z3 4.13.0 | the export of the Sail model to SystemVerilog |
| sail-riscv | 0.17.1, source and released simulator | the model itself |
| CaDiCaL | 2.1.3 | a second solution of a step, with a proof |
| `cake_lpr` | commit 2f20b14 | the verified checker for those proofs |

Verilator was 5.054 in the run that the README of CV32E40P reports, and the suite has a development version after 5.054.
Only the tests by simulation use it, not the proof.

Each proof names the branch, the commit and the date of both sides, and the versions of the tools, in its README and in the first lines of its log.

### Reading the result

- `SOURCE` names one side of the comparison or the proof itself, with branch, commit and date. `RUN` and `TOOL` give the date of the run, the machine and the version of each tool.
- The last line is `ALL STEPS PASSED`, and the exit code is 0, only if every step passed. A missing tool or a step without an answer is a failure.
- `PASS` stands before each step that passed.
- `CHECKED` means that CaDiCaL solved the step again and wrote a proof, and that `cake_lpr` accepted this proof.
- `FAIL` names the step and its log.
- `ASSUME` lists each assumption in the proof files with its place. Assumptions limit what is proved, so read them.

A pass says that the steps hold. That the steps together mean what the README says is an argument for a person to read.

### How this differs from riscv-formal

[riscv-formal](https://github.com/YosysHQ/riscv-formal) of YosysHQ is a framework for the formal verification of many RISC-V cores.
This section holds finished proofs, each made for one exact version of one core. The table follows the
[documentation of riscv-formal](https://riscv-formal.readthedocs.io/).

| | riscv-formal | The proofs of cores here |
|---|---|---|
| Reference | its own formal description of the ISA, compared with the Spike simulator | the official Sail model, exported to SystemVerilog |
| Connection to the core | the core gets an extra port, the RISC-V Formal Interface (RVFI), and a wrapper | the RTL has no extra port; the proof reads its internal signals |
| Method | many separate checks: one for each instruction, and others for registers, PC, order, progress, CSRs and buses | one statement about the whole run of a program, from reset |
| Length of the runs | the generated checks are bounded model checks up to a chosen depth; an unbounded mode can be chosen | unbounded, by induction |
| Multiply and divide | a core may put simpler operations in their place for the checks | the RTL of the multiplier and the divider is proved in separate steps |
| Another core | a wrapper and a configuration file | a new proof, with new invariants |
| Faults on the bus | has checks for them | not covered |

So riscv-formal is much easier to use on a new or changed core. A proof of a core here takes more work, and says more about one version of the RTL.

## The role of AI

**What the AI did.** Claude wrote the one-step description, the claims, the invariants and the scripts. The work began with CORE-V Wally, and CV32E40P started from scripts of those proofs.
It ran the solvers, read each counterexample, and decided what to change: usually a missing invariant or an error of its own.
It also planted the test bugs and reviewed the result.
A human chose the cores and the goals, and decided questions of scope.

**No AI is needed to repeat a proof.** The checks are ordinary files and scripts. They run fixed versions of the tools and call no AI.
A changed RTL is different: if the change breaks an invariant, a person or an AI has to repair the proof.

**A super compiler?** That is a useful picture. The AI takes the RTL and the Sail model, and produces the models, invariants and case splits that the solvers need.
But a compiler is normally trusted, and it gives the same output each time. Here the AI is not trusted, and another attempt would give a different proof.
What counts is that the solvers check the output:

- If an invariant or the one-step description is wrong, the proof fails. It does not pass by mistake.
- The solvers cannot tell whether the claims are the right ones, whether an assumption is too strong, or whether the repairs of the translation from Sail are correct.
  The AI wrote these too. Planted bugs and random tests give some evidence, but a person should read them.

**Compared with earlier work.** The methods are not new:

- [Burch and Dill](https://doi.org/10.1007/3-540-58179-0_44) compared a pipeline with a one-step specification automatically in 1994.
- [Kami](https://adam.chlipala.net/papers/KamiICFP17/) proved RISC-V processors in the Coq proof assistant (2017). They were written in its own language for that purpose.
- [ISA-Formal](https://alastairreid.github.io/papers/CAV_16) at Arm translated the official Arm specification to Verilog, and checked eight processors with commercial model checkers (2016).
- The [proof of CHERIoT-Ibex](https://arxiv.org/abs/2502.04738) translated a Sail model to SystemVerilog, and proved the core for runs of any length with a commercial tool (2025).
  It is the closest to the proofs here. [Ibex](https://github.com/lowRISC/ibex/tree/master/dv/formal) has a similar proof.
- [ACL2](https://www.cs.utexas.edu/~moore/acl2/) is a theorem prover, not an AI. It has long been used for floating-point hardware, where solvers alone often get stuck.
  The [proposed proof of the Wally rv64gc core](https://github.com/openhwfoundation/cvw/pull/2260) uses it for the FPU. No proof here uses it so far.

What changes is who does the slow part. The authors of the CHERIoT-Ibex proof write that their invariants "are almost entirely discovered iteratively and manually by observing counterexample traces".
The AI does the same loop, only faster: CV32E40P took about 14 hours from the first file to the complete run that passed, with about 40 failed inductions on the way for the core alone.
This is one small core, and not a controlled comparison. Those experts also had to develop the methods that are used here.

## Origins and licences

The files are under the Solderpad Hardware License 2.1, or at your option the Apache License 2.0 (`Apache-2.0 WITH SHL-2.1`, see [LICENSE](LICENSE)), if they do not say otherwise.

- `install-tools.sh` and many scripts, and some of the specification and helper files, contain code adapted from the formal proofs of CORE-V Wally, which are in [wally](wally/README.md). The files say so. The proof of CV32E40P does not rest on the proofs of Wally.
- The files in `wally` belong to the [CORE-V Wally](https://github.com/openhwfoundation/cvw) project and keep its notices. The RTL itself is not in this repository.
- `cv32e40p-v1/proof/sail/sail.json` is the Sail configuration for this core from the [RISC-V Architectural Certification Tests](https://github.com/riscv/riscv-arch-test), Copyright (c) 2026 Eclipse Foundation, under Apache-2.0.
- Some scripts hold short pieces of the text of [sail-riscv](https://github.com/riscv/sail-riscv), which is under a BSD two-clause licence. Its notice is in [LICENSES/sail-riscv.txt](LICENSES/sail-riscv.txt).
- The patches, the lists of mutants and the models of the multiplier and the divider hold short pieces of the RTL of [CV32E40P](https://github.com/openhwfoundation/cv32e40p), which is under the Solderpad Hardware License 0.51 ([LICENSES/cv32e40p.txt](LICENSES/cv32e40p.txt)). The RTL itself is not in this repository.
