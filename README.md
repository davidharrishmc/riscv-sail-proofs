# Proofs against the Sail RISC-V model

This repository holds formal proofs against the official [Sail RISC-V model](https://github.com/riscv/sail-riscv), with everything needed to run them again.
Each proof has its own directory: those of cores and peripherals are in `cores/`, and those of floating-point units in `fp/`. Its README states exactly what is proved, what is left out, and what you have to trust.
The table of cores marks a proof that is not finished as interim.

**Who made this.** The proofs, the scripts and the texts were written by an AI (Claude, from Anthropic) under the direction of a human.
No outside expert has reviewed them yet. Please read them with that in mind.
The solvers check the logic, but only a reader can check that the right thing was proved. Every README lists where to look.
**Floating-point arithmetic is the exception.** Sail has no definition of it: its model calls an external C library for each operation.
So the proofs of [floating-point units](#floating-point-units-fpus) compare with the rules of IEEE 754, written in the theorem prover ACL2, and not with Sail.
**Peripherals are another exception.** Sail does not describe a UART or an SPI controller. Their [rules](#peripherals) are our reading of a manual.

Repeating a proof needs no AI. [The role of AI](#the-role-of-ai) says more, and [CONTRIBUTING.md](CONTRIBUTING.md) says which contributions are welcome.

## Cores (RTL)

A proof in this section is about the RTL of one exact version of one core, in one configuration.
It says: for programs of any length, the core does what the Sail model says, under the assumptions and within the limits that the README of the core lists.
It says nothing about other versions or configurations, synthesis or physical timing.

| Core | Lines of RTL <sup>a</sup> | Pipeline <sup>b</sup> | Extensions <sup>c</sup> | Modes <sup>c</sup> | Memory system <sup>d</sup> | Result <sup>e</sup> | Known RTL errors | Not covered <sup>f</sup> |
|---|---|---|---|---|---|---|---|---|
| [CV32E40P](cores/cv32e40p-v1/README.md) | 10,300 | 4 stages, in order | RV32IMC, Zicsr, Zifencei, Zicntr, Zihpm | M | no caches, MMU or PMP; two OBI buses | passes | none found | debug, bus errors, FPU, PULP |
| [CV32E20](cores/cv32e20/README.md) | 7,700 | 2 stages, in order | RV32IMC, Zicsr, Zifencei, Zicntr, Zihpm | M | no caches, MMU or PMP; two OBI buses | passes | none found | debug, non-maskable interrupt, values of event counters; fast interrupts are not compared with Sail |
| [Wally rv32e](cores/cvw-rv32/README.md) | 2,200 | 5 stages, in order | RV32E | M | no caches, MMU or PMP; one AHB bus | passes | none found | exceptions, misaligned accesses, bus errors |
| [Wally rv32imc](cores/cvw-rv32/README.md) | 4,200 | 5 stages, in order | RV32IMC, Zicsr, Zicntr, Zihpm | MU | no caches, MMU or PMP; local instruction and data memories, one AHB bus | passes | none found in this configuration; [one known problem](cores/cvw-rv32/formal/rv32imc/README.md#known-problem-of-the-rtl) with a parameter that it does not set ([2213](https://github.com/openhwfoundation/cvw/issues/2213)) | bus errors, debug, fetching stored code |
| [SERV](cores/serv/README.md) | 2,250 | bit-serial, one instruction at a time | RV32IMC, Zicsr, Zifencei | M | no caches, MMU or PMP; two Wishbone buses | **interim, not a finished proof**: all steps of one complete run from a clean copy passed, with ten known RTL errors left out of the statement; the proof was changed after it, so that result is out of date and the run has to be made again; reviewed by AI agents only, before the last of these changes | **[ten](cores/serv/README.md)**, mostly in traps, CSRs and FENCE; the statement leaves out what they touch. Reported: [186](https://github.com/olofk/serv/issues/186), [187](https://github.com/olofk/serv/issues/187), [188](https://github.com/olofk/serv/issues/188), [189](https://github.com/olofk/serv/issues/189), [190](https://github.com/olofk/serv/issues/190); [175](https://github.com/olofk/serv/issues/175), [179](https://github.com/olofk/serv/issues/179), [173](https://github.com/olofk/serv/issues/173) by others; two not reported | illegal instructions, WFI, most CSRs, bus errors |
| [CORE-V Wally rv64gc](cores/cvw-rv64gc-interim-2026-12-28/README.md) | 11,300 | 5 stages, in order | RV64GC, Zfh, Zfa, Zcb, B, Zicond, Zk*, Zicbom, Zicboz, Zicbop, Sstc, Svadu, Svinval, Svnapot, Svpbmt | MSU | caches, TLBs for Sv39 to Sv57, PMP; one AHB bus | **interim, not a finished proof**: all steps of one run passed, but it has known weak places | **[five](cores/cvw-rv64gc-interim-2026-12-28/README.md#known-errors-of-this-rtl)**; the statement leaves them out. All reported: [2213](https://github.com/openhwfoundation/cvw/issues/2213), [2231](https://github.com/openhwfoundation/cvw/issues/2231), [2235](https://github.com/openhwfoundation/cvw/issues/2235), [2253](https://github.com/openhwfoundation/cvw/issues/2253), [2254](https://github.com/openhwfoundation/cvw/issues/2254) | parts of divide, peripherals, bus errors, debug |

<sup>a</sup> Lines in the files that the proof reads, without comments and blank lines (`count-lines.py`). Code in these files that the proved configuration switches off is counted too.<br>
<sup>b</sup> Stages as the documentation of the core counts them.<br>
<sup>c</sup> What is switched on in the proved configuration. The list is that of the Sail configuration of the core (`sail.json`). The core may support more. Modes are M, MU, MSU, or MHSU with the hypervisor extension.<br>
<sup>d</sup> What is inside the core in the proved configuration. The memory outside may answer with any delay.<br>
<sup>e</sup> *Passes* means that one run of all parts of the proof ended without a failure, a timeout or an unknown answer. It does not mean that the core is free of errors: a statement leaves out what the known errors touch, and the column beside it names them.<br>
<sup>f</sup> Only the largest gaps. The README of the core has the full list.

**About the interim result for Wally rv64gc.** All steps of its run on 2026-12-28 passed, but we have since found places where that proof claims too little or where nobody checked that its parts fit.
Its page lists them first. Do not cite it as a verification of the core. A corrected proof will replace it.

**What the proofs cost**, to check and to write:

| Core | To check: CPU time <sup>g</sup> | To check: largest process | To write: time <sup>h</sup> | To write: tokens the AI wrote <sup>i</sup> | To write: tokens the AI read <sup>i</sup> |
|---|---|---|---|---|---|
| [CV32E40P](cores/cv32e40p-v1/README.md) | 1.8 core-hours | 10.0 GB | about 14 hours | 0.59 million | 3.1 million new, 137 million read again |
| [CV32E20](cores/cv32e20/README.md) | 1.4 core-hours | 7.8 GB | about 24 hours | 0.62 million | 13.1 million new, 131 million read again |
| [Wally rv32e](cores/cvw-rv32/README.md) | 0.84 core-hours | 4.2 GB | about 2 hours | 0.31 million | 1.8 million new, 46 million read again |
| [Wally rv32imc](cores/cvw-rv32/README.md) | 4.0 core-hours | 12.3 GB | about 13 hours | 1.1 million | 6.8 million new, 239 million read again |
| [CORE-V Wally rv64gc](cores/cvw-rv64gc-interim-2026-12-28/README.md), interim | not measured; 9 h 20 min of wall time with 4 jobs | not measured; plan 12 GB for each job | about 69 hours, by seven AI agents, up to six at a time | 6.0 million | 60 million new, 1,220 million read again |
| [SERV](cores/serv/README.md), interim | 4.2 core-hours, with planted errors | 11.9 GB | not measured | not measured | not measured |

<sup>g</sup> Of one complete run, with certificates and without planted bugs, except where the table says so. Those of Wally shared a busy server, which makes the CPU time somewhat higher: two runs of `rv32imc` took 4.0 and 4.6 core-hours.<br>
<sup>h</sup> From the first file to the complete run that passed, with the failed attempts and the waiting for solvers.<br>
<sup>i</sup> From the logs of the AI agents that wrote the proof, for CV32E40P in 585 calls of the AI model and for CV32E20 in 629. For Wally rv64gc, 5,553 calls of the seven agents whose files are in the run, until the files were frozen for it; trials of other methods for floating point are not counted. At each call the model reads its whole conversation again, which is the last number. Not counted: the later tests with bugs, the agent that gave out the work, and the Wally proofs whose scripts were the start. The rows of Wally rv32e and rv32imc are counted in the same way, from 225 and 1,048 calls, up to the first complete run of each on 2026-12-25 and 12-26. They include the agent that gave out the work, whose calls were divided by hand between the topics, and the [blind test](cores/cvw-rv32/formal/rv32e/README.md#blind-test-with-past-bugs) of `rv32e`. The later work on both together, such as the repairs of gaps and the move to this repository, is not in the rows. From 2026-12-29 to 2027-01-01, the agent that did it made 1,150 calls, wrote 1.4 million tokens and read 15.8 million new and 250 million again. The work of other agents for it, such as the scripts for the joints, is not counted.

[Cores in numbers](#cores-in-numbers) has the details of each core, with the exact versions of the RTL and of the Sail model.

### What a passing proof does not tell you

`ALL STEPS PASSED` means that each step holds. It does not mean that nothing was missed. **A proof here can pass although the core has a bug, if the bug is in one of these places:**

- **Where the parts join.** A proof is made of many separate steps, and some blocks of the core, such as a memory or a multiplier, are replaced by a simpler model that has its own proof. That the parts fit together is in some places checked by a solver, and in others only argued in the text. This has gone wrong: the proof of Wally `rv32imc` passed with a data memory that was one word too short, because nothing compared the size that was proved with the size that the core uses. A test with past bugs showed it, and it is repaired.
- **In what the claims leave out.** A solver proves the claims that were written, and does not notice one that is missing. This has gone wrong too: a part of the Wally proofs compared which instructions Sail decodes, but did not claim that Sail raises no exception there. And FENCE of Wally `rv32e` was compared with Sail only for one start value of three registers. And nothing claimed that loads, stores and fetches leave the other registers of Sail unchanged. All three are repaired.
- **Behind an assumption.** If an assumption excludes something that can happen, bugs that need it are invisible.
- **In the tools.** Yosys and the translation of Sail to SystemVerilog are trusted. The translation loses some exceptions of Sail, for example. The scripts of each core put them back, but those of Wally did not do so at first. A translation can also be kinder than the hardware, for example by giving a memory a row that the RTL does not have.
- **In Sail, or in a difference from Sail that is allowed.** Where Sail is wrong, the proof follows Sail. If the settings of Sail and of the core disagree, a step fails, except for the differences that the README of the core lists as legal choices, such as parts of the memory map. A person has to judge those.
- **In another version or configuration of the core**, or in synthesis and timing.

The README of each core has a table of its joints, which says for each whether a solver or only a reader checks it. Planted and past bugs test all this, but they cannot show that no gap is left.

### How a proof works

![The RTL and the official Sail model are each compared with a one-step description. Theorem 1 covers any program of any length, Theorem 2 covers each single step.](figures/two-theorems.svg)

The one-step description divides a hard problem into two easier ones, each with a theorem of its own:

- **Theorem 1, RTL vs. One-Step:** the core does the same as the one-step description, for any program of any length. It is about the pipeline.
- **Theorem 2, One-Step vs. Sail:** the description does the same as Sail, for every single step. It is about the meaning of each instruction.

The proof is the evidence that a theorem holds.

**You do not have to trust this description.** If it said something else than Sail, the proof of Theorem 2 would fail, and if the RTL did something else than it says, the proof of Theorem 1 would fail. This holds as far as the parts of the proofs fit together, see above.

The next figure shows the files and the tools. Large pages are source files, boxes are tools, and small pages are the files that a tool writes. File names can differ between cores.

![The source files, the tools that read them, and the files that each tool writes, down to the results PASS and CHECKED](figures/tool-flow.svg)

You do have to trust three things: `extract.py`, which cuts one part after the other out of the Sail model and replaces some pieces, such as the memory; the translation of Sail to SystemVerilog, with its repairs; and Yosys. For CV32E40P, CV32E20 and Wally `rv32e`, random programs that run on Sail's own simulator test the description, the cuts and that translation.

The dashed path is for a core that is not written in Verilog or SystemVerilog, but for example in Chisel, VHDL or Bluespec. The compiler of that language writes Verilog, and the proof is about this Verilog, not about the source. No core here needs this path yet.

Each theorem is divided into many claims. For each claim there is a question: is there a case in which it fails? Every question of both theorems is solved and then confirmed:

- **Solve.** An SMT solver such as Bitwuzla searches for a counterexample. If there is one, it shows it. If there is none, it only says so: we get no evidence from it that somebody could check.
- **Confirm.** So a second tool has to confirm every "there is no counterexample", in one of two ways:
  - *With a certificate*, wherever possible. CaDiCaL solves the question again and writes each step of its reasoning down. This is the certificate, and the verified program `cake_lpr` checks it. Then neither solver has to be trusted.
  - *With a second SMT solver* that has to give the same answer. This is for questions that CaDiCaL cannot solve in reasonable time, such as some about wide products. There is no certificate then, so one has to trust that two independent solvers do not make the same mistake. The README of each core lists these steps. The exception are four lemmas on division for Wally `rv32imc`, which rest on one solver.

The figure leaves out:

- the separate proofs of large units, such as a multiplier or a divider. The proof of Theorem 1 uses only the rule that they prove. Their steps are solved and confirmed in the same way
- the covers, which show that the assumptions leave something to prove. One solver finds an example for each
- the state after reset, which Sail's interpreter computes

### How the proof itself is tested

A proof that passes could still be too weak, for example because of an assumption that is too strong. So we also run it on RTL that is known to be wrong:

![The same check runs on the unchanged RTL, on RTL with a planted bug and on RTL with a past bug put back. If the check passes, this is right (PASS), or a bug was missed (MISSED). If it fails, there is a failing program from reset (RESET), or only a step of the proof fails (INDUCTION).](figures/testing-the-proof.svg)

- **Planted bugs** are errors that we make on purpose.
- **Past bugs** are real errors from the history of the core. We take their fix out again.
- **Blind** means that whoever writes the proof does not see the past bugs, nor the issues and the history of the core. The test with past bugs is meant to be blind.

The check has four possible results:

- **PASS**: the check passes, and it should. This has to be the result for the unchanged RTL. It is also right for a planted change that makes no program go wrong, such as one that only changes the timing.
- **RESET**: the solver shows a program that starts from reset and for which the RTL does not do what the model does. This is a reproducer. It normally shows a real error, but somebody has to read it, because a few claims also depend on the timing inside the core.
- **INDUCTION**: a step of the proof fails, but the search from reset found no failing program. The proof starts this step from any state that its invariants allow, and the solver shows one from which it goes wrong. Nobody knows yet whether a program can reach that state. There may be a real bug that needs a longer program than the search can cover, or the change may be harmless and only break an invariant. Simulation or a closer look can decide.
- **MISSED**: the check passes, but a program can go wrong. The proof is too weak and has to be repaired.

The check itself cannot tell PASS from MISSED. So for each planted change that passes, somebody has to show why it is harmless.

The README of each core sums up these tests, with the bugs that were missed.

### What a proof costs

**Writing it is the hard part. Checking it is not.** An AI or a person has to find the description and the invariants, by trying, reading counterexamples and trying again.
After that a check runs unattended, and gives the same answer each time. The next section has the numbers for each core.

**The proof of Theorem 1 is much faster to check than that of Theorem 2.** For CV32E40P it took 5 minutes, and that of Theorem 2 took 1 hour 37 minutes. There are three reasons:

- *The two sides of Theorem 1 are alike.* The description is written for this proof, and the invariants tell the solver how each pipeline stage relates to it. The solver only has to check one clock cycle. The multiplier and the divider are proved on their own.
- *The two sides of Theorem 2 are not.* Sail describes all of RISC-V in a general way, for example with loops over the bytes of an access. Its translation is large: the largest problem for Theorem 2 is a file of 71 MB, and that for Theorem 1 has 1.7 MB.
- *Theorem 2 has about 30 parts.* Each starts with its own translation of the Sail model, which is more than a third of the work, and most end with a certificate.

The effort to write the proofs was the other way round. Theorem 1 needed most of the invariants and the failed attempts, because it has to explain the pipeline.

**After a change of the RTL**, Theorem 1 always has to be proved again. The proof of Theorem 2 never reads the RTL, so it has to run again only if the one-step description changes.
(For Wally `rv32imc` it does read the decompressor, which the description uses too, and the configuration.)
The description says what each instruction does, and nothing about the pipeline. So it changes only if a program can see the difference, or if the core makes other bus transfers:

| Change | What to do |
|---|---|
| Nothing that an invariant mentions, such as a cleanup or some changes of timing | prove Theorem 1 again |
| The pipeline, such as a new stage, buffer or forwarding path | repair the invariants, then prove Theorem 1. The description stays the same |
| What a program can see, such as a new instruction or CSR | also change the description, and prove it against Sail again: the parts of Theorem 2 that it affects while working, and all of Theorem 2 for the final result |

We have measured one case, and that change was small. Wally went from commit a203939b to 9d7f7c91: 25 lines added and 12 removed in 10 RTL files.
A write to one half of a counter now replaces the increment, a new parameter turns off an input that stalls the core, and the time limit of WFI waits for one more condition.
Carrying `rv32e` and `rv32imc` over took 43 minutes of work by an AI, short trial runs included, and 49,000 tokens of output. The complete checks then ran 6.5 hours without attention, with all planted bugs.

Apart from the README files, 173 lines were added and 93 removed. No existing invariant of the pipeline had to be changed. We sorted the added lines by reading them:

| Added lines | Why |
|---|---|
| about 15 | the claims and the description follow the new rule for the counters. Without this, the proof of Theorem 1 cannot pass |
| 3 | planted bugs whose place in the RTL has changed |
| the rest | not needed to pass: a second, weaker proof for the core with that input turned on, and new planted bugs |

These numbers leave out a later repair of the proof itself, which had nothing to do with this change of the RTL.
This does not show what a new pipeline stage or a new instruction would cost.

**In continuous integration (CI)**, the proof of Theorem 1 for a small core is fast enough to run on each pull request that changes the RTL. Its largest part took 4 minutes for CV32E40P, and 3 for CV32E20, on a free GitHub runner.
Theorem 2 has to be proved again only when the description, the options of the core, Sail or a tool changes, so this can run at night or before a release.
But a red result does not always mean a bug: an invariant may only be out of date. Somebody has to be able to repair the proof, or the check should give a warning and not block the change.

### Running a check of a core

You need an x86-64 or ARM (aarch64) Linux machine with `bash`, `curl`, `git`, `make`, `patch`, `perl`, `python3` (3.9 or later) and a C++ compiler that knows C++20.
A Mac with Apple silicon works too. It needs the Xcode command line tools, [Homebrew](https://brew.sh), and `brew install bash coreutils findutils flock gmp gnu-sed grep opam pkgconf`.
`install-tools.sh` builds Sail there, which takes longer than a download.

No root access is needed. The tools take 2.6 GB of disk space, and the output of a complete check takes up to 4 GB.

For CV32E40P:

```bash
./install-tools.sh ~/riscv-sail-tools                 # once
export PATH=~/riscv-sail-tools/bin:$PATH
cd cores/cv32e40p-v1
./fetch-rtl.sh                                        # the unmodified RTL, from GitHub
./check.sh ~/riscv-sail-tools/sail-riscv ~/cv32e40p-out 2
```

The last line runs the complete check with 2 jobs. It takes hours and needs a process of 10 GB.
[cores/cv32e40p-v1/README.md](cores/cv32e40p-v1/README.md) has a short first try that takes minutes.

The complete check has passed on free GitHub runners with 16 GB, from a clean copy and with 1 job: in 1 h 44 min on ARM Linux, and in 2 h 27 min on x86-64 Linux. The times of CV32E40P are from the run on ARM Linux.
That of CV32E20 took 1 h 23 min on ARM Linux. On x86-64 Linux only its first try has run.
On macOS only the first try of each core has run, and it passes. The runners with a Mac have too little memory for the complete check.
The workflows [check-cv32e40p-v1](.github/workflows/check-cv32e40p-v1.yml) and [check-cv32e20](.github/workflows/check-cv32e20.yml) run the first try on all three kinds of machine, or the complete check on ARM Linux, when someone starts them by hand.

For Wally, with the same tools:

```bash
cd cores/cvw-rv32
./fetch-rtl.sh
bin/formal-wally rv32e rv32imc --tools ~/riscv-sail-tools -j 4
```

This runs the two complete checks with 4 jobs and takes hours. One step needs 12 GB of memory. [cores/cvw-rv32/README.md](cores/cvw-rv32/README.md) has a first try too.

The times of Wally are from a server with x86-64 Linux that did other work too.
The workflow [check-wally](.github/workflows/check-wally.yml) runs the first try or the complete check of Wally on x86-64 and ARM Linux, when someone starts it by hand. Its first try passes on both, in about 10 minutes with the installation of the tools. The complete check of Wally has run only on the server so far, and nothing of it has run on macOS.

`install-tools.sh` installs the tools for the proofs of cores, in fixed versions. Except for Verilator, they are the ones that the proofs used:

| Tool | Version | Used for |
|---|---|---|
| OSS CAD Suite | 2026-11-16 | Yosys with yosys-slang, yosys-smtbmc, SymbiYosys, slang, Bitwuzla, Yices, cvc5, Verilator. Its files for ARM Linux and macOS have a slightly newer Yosys than those for x86-64 Linux |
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
- `PASS` after a solver step means that one solver found no counterexample. It counts only once it is confirmed, by `CHECKED` or by a `PASS` of a second solver.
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
| Faults on the bus | has checks for them | covered for CV32E20, not for the others |

So riscv-formal is much easier to use on a new or changed core. A proof of a core here takes more work, and says more about one version of the RTL.

## Floating-point units (FPUs)

A proof in this section is about the RTL of one operation of an FPU, for all operands and all rounding modes. The FPU stands alone, outside of a core.

| FPU | Lines of RTL <sup>a</sup> | Operation | Formats | Reference | Result <sup>e</sup> | Not covered <sup>f</sup> |
|---|---|---|---|---|---|---|
| [CVFPU](fp/cvfpu/README.md) (FPnew) | 955 | add, subtract, multiply, fused multiply-add: 7 instructions | half, single, double | IEEE 754 rules in ACL2 | passes, no RTL error found | pipeline registers, square root |
| [CVFPU](fp/cvfpu/acl2/README.md) (FPnew) | 672 | compare, minimum, maximum, sign injection, classify: 9 instructions | half, single, double | IEEE 754 rules in ACL2 | passes, no RTL error found | pipeline registers, moves, Zfa |
| [CVFPU](fp/cvfpu/acl2/conversions.md) (FPnew) | 1080 | conversions between formats and with integers: 30 instructions | half, single, double, 32-bit and 64-bit integers | IEEE 754 rules in ACL2 | passes, no RTL error found | pipeline registers, Zfa |
| [CVFPU](fp/cvfpu/acl2/divide.md) (FPnew), unit of T-Head's OpenC910 | 6560 | divide: 3 instructions | half, single, double | IEEE 754 rules in ACL2 | passes, no RTL error found | square root, a second operation after the first, stall and flush, pipeline registers, the unit without half precision |
| [HardFloat](fp/hardfloat/README.md) Release 1 | 830 | fused multiply-add, 4 instructions | half, single, double | IEEE 754 rules in ACL2 | passes, no RTL error found | operands that are not NaN-boxed, add, subtract and multiply, all other operations; the version in Chisel |

The letters refer to the notes at the table of cores.

**What the proofs cost**, to check and to write:

| FPU | To check: CPU time <sup>g</sup> | To check: largest process | To write: time <sup>h</sup> | To write: tokens the AI wrote <sup>j</sup> | To write: tokens the AI read <sup>j</sup> |
|---|---|---|---|---|---|
| [CVFPU](fp/cvfpu/README.md), add, multiply and fused multiply-add | 3.7 core-hours | 4.2 GB | fused multiply-add: about 18 h for both FPUs; add and multiply: with the conversions | 0.42 million for both FPUs | 1.8 million new, 51 million read again, for both FPUs |
| [HardFloat](fp/hardfloat/README.md) Release 1 | 3.5 core-hours | 4.2 GB | as above | as above | as above |
| [CVFPU](fp/cvfpu/acl2/README.md), simple operations | 0.1 core-hours | 3.4 GB | about 25 min | 0.04 million | 0.1 million new, 4 million read again |
| [CVFPU](fp/cvfpu/acl2/conversions.md), conversions | 0.2 core-hours | 3.4 GB | about 9 h, with add and multiply | 0.09 million, with add and multiply | 0.3 million new, 20 million read again, with add and multiply |
| [CVFPU](fp/cvfpu/acl2/divide.md), divide | 0.6 core-hours | 5.7 GB | about 5 h, of which 3 h are the run with the planted bugs | 0.37 million | 1.5 million new, 59 million read again |
| [Link to IEEE 754](fp/acl2), once for all FPUs | 0.9 core-hours | 17.7 GB | not measured | not measured | not measured |

<sup>j</sup> From the logs: 243 calls of the AI model for the fused multiply-add, and 80 for add, multiply and the conversions, among which there is some other small work. For the division there were 251, with the end of the work on the conversions and the independent review. Not counted: the specification, most of the lemmas and the link to IEEE 754, which come from the proof of the FPU of Wally.

![Four proofs: the core against Sail, the FPU in the pipeline against the FPU alone, the FPU against an integer specification, and that specification against IEEE 754](figures/floating-point.svg)

**This section is about the two boxes at the right.** The box at the left is what the section on cores is about, but no finished proof of a core here includes an FPU yet. The second box is missing for these two FPUs: that the
pipeline of a core gives the FPU the right operands and puts its result in the right place. So these proofs do not say yet that a core executes a floating-point instruction correctly.
The [interim result for Wally rv64gc](cores/cvw-rv64gc-interim-2026-12-28/README.md) has all four boxes for Wally's own FPU, with the weak places that its page lists.
[fp/README.md](fp/README.md) lists what the proof of a core has to add.

- *FPU = specification* is done again for each FPU. The solvers of the core proofs do it, in the same two ways: solve, then confirm.
- *Specification = IEEE* is done once. The integer specification is short, and ACL2 proves that it gives the exact result, rounded once, with the right flags.
- For operations without a multiplication, such as the comparisons and conversions of CVFPU, ACL2 reads the RTL itself and does both steps at once.

You do not have to trust the integer specification, because it is in the middle of two proofs, like the one-step description of a core. You do have to trust the rules in ACL2.
The rounding is from a library that has been in use for a long time, but the RISC-V rules for NaNs and flags were written for this proof ([fp/acl2/rvfp.lisp](fp/acl2/rvfp.lisp)).

## Peripherals

Sail has no peripherals, so the rules for them are our own reading of a manual. If we misread a sentence, the RTL and the rules can agree and both be wrong.
[Wally's peripherals compared with third-party designs](cores/cvw-peripherals/README.md) checks the same rules on designs that other people built for the same manual.

| Peripheral | Manual | Other design | The rules on the other design | The rules on CORE-V Wally |
|---|---|---|---|---|
| SPI, settings written at rest | SiFive FU540-C000 | SiFive | proved, except five rules from which it departs | proved |
| SPI, settings written during a frame | SiFive FU540-C000 | SiFive | simulated, passes | simulated, **fails**: known error ([issue](https://github.com/openhwfoundation/cvw/issues/2271), [proposed fix](https://github.com/openhwfoundation/cvw/pull/2272)) |
| GPIO | SiFive FU540-C000 | SiFive | proved | proved |
| PWM | SiFive FU540-C000 | SiFive | proved, except two rules from which it departs | proved |
| PLIC, 14 sources | RISC-V PLIC 1.0.0 | Rocket Chip | proved | proved |
| UART, registers | PC16550D data sheet | OpenCores uart16550 | proved, under many conditions | not in this repository yet |
| UART, transmitter | PC16550D data sheet | OpenCores uart16550 | proved | proved |
| UART, receiver | PC16550D data sheet | OpenCores uart16550 | proved, for a line within limits | not in this repository yet |

*Proved* means for runs of any length from reset, under the conditions that the page lists, with checked certificates. We found no rule that misreads its manual.
A complete run takes 0.7 core-hours and at most 4.3 GB for one process.
This is not a proof against Sail, and it does not say that a core drives its peripherals correctly. A sentence that all designs and we read wrongly in the same way would not be found.

## Cores in numbers

The small numbers refer to these definitions:

1. Lines in the files that the proof reads, without comments and blank lines (`count-lines.py`).
2. All lines of the proof files and scripts in `proof/`, with comments. Planted bugs, the Sail configuration `sail.json` and the text of the README do not count.
3. Bits in registers of the design that the solver reads: the core, the description beside it, and what the claims have to remember.
4. From the first file to the end of the complete run that passed. Failed attempts are included, later tests with bugs are not. Tokens are those that the AI wrote, not those that it read.
5. Wall time of one complete run, with certificates and without planted bugs. The times for CV32E40P and CV32E20 are from a free GitHub runner with ARM Linux. *CPU time* is the sum over all processors.
6. The most memory that a single process used. Several can run at the same time.
7. A step is one line `PASS` of the run. A step with a certificate also has a line `CHECKED`.
8. Caught means that a run from reset fails, or that the proof no longer goes through, while the unchanged RTL passes the same check.

### CV32E40P v1

| | |
|---|---|
| RTL | [openhwfoundation/cv32e40p](https://github.com/openhwfoundation/cv32e40p), branch `master`, tag `cv32e40p_v1.0.0`, commit `120ac3ee79ef`, 2020-12-08 |
| Sail model | [riscv/sail-riscv](https://github.com/riscv/sail-riscv), branch `master`, tag `0.17.1`, commit `23337e32c831`, 2026-12-08 |
| Core | 32-bit, 4-stage in-order pipeline, single issue, separate OBI buses for instructions and data |
| Proved configuration | RV32IMC, Zicsr, Zifencei, Zicntr, Zihpm, machine mode, interrupts, misaligned accesses in hardware; no FPU, no PULP extensions |
| Size of the RTL <sup>1</sup> | 10,300 lines in 28 files, without comments and blank lines; this includes PULP and FPU code that is switched off |
| Size of the proof <sup>2</sup> | 6,550 lines, of which the one-step description has 340 and the claims and invariants of Theorem 1 have 680 |
| State in Theorem 1 <sup>3</sup> | 4,600 bits, core and description together |
| Time to write <sup>4</sup> | about 14 hours with AI, starting from scripts of the Wally proofs; 0.59 million tokens of AI output in 585 calls of the model |
| Time to check <sup>5</sup> | 1 h 44 min with 1 job, 1 h 48 min of CPU time |
| – Theorem 1 | 5 min: core 215 s, multiplier and divider 98 s, clock gate below 1 s |
| – Theorem 2 | 1 h 37 min: integer and system instructions, traps, memory 4,366 s; compressed instructions, multiply and divide 1,451 s |
| – tests and audits | 2 min |
| Largest process <sup>6</sup> | 10.0 GB; 4.2 GB for the core in Theorem 1 |
| Disk | 3.5 GB of output |
| Steps <sup>7</sup> | 273 passed, 46 of them also with a certificate |
| Planted bugs in the RTL <sup>8</sup> | 63 of 64 caught; the other one changes only the timing, which the proof allows, so it passes |
| Past bugs put back into the RTL | 47, and the proof fails for all: 35 with a run that shows the error, 9 by the induction, 3 for another reason ([details](cores/cv32e40p-v1/README.md#past-bugs)) |
| Errors found in the RTL | none |

Notable:

- The proof covers every bus timing, and it shows that the core does not hang: fewer than 220 cycles pass between two steps, not counting those in which it waits for the bus or an interrupt.
- The planted bug that was not caught is in effect a harmless change of timing. The proof of Theorem 1 passed with it without an edit.
- The translation from Sail had errors that hid some exceptions. The first results for Theorem 2 were void because of that, and were run again after a repair.

### CV32E20

| | |
|---|---|
| RTL | [openhwfoundation/cve2](https://github.com/openhwfoundation/cve2), branch `main`, no tag, commit `48e6c2788682`, 2026-12-07 |
| Sail model | [riscv/sail-riscv](https://github.com/riscv/sail-riscv), branch `master`, tag `0.17.1`, commit `23337e32c831`, 2026-12-08 |
| Core | 32-bit, 2-stage in-order pipeline, single issue, separate OBI buses for instructions and data |
| Proved configuration | RV32IMC, Zicsr, Zifencei, Zicntr, Zihpm, machine mode, interrupts, bus errors, misaligned accesses in hardware; no PMP, no B extension |
| Size of the RTL <sup>1</sup> | 7,700 lines in 22 files, without comments and blank lines |
| Size of the proof <sup>2</sup> | 7,270 lines, of which the one-step description has 350 and the claims and invariants of Theorem 1 have 590 |
| State in Theorem 1 <sup>3</sup> | 4,200 bits, core and description together |
| Time to write <sup>4</sup> | about 24 hours with AI, starting from scripts of the Wally proofs and after a study of the proof of Ibex; 0.62 million tokens of AI output in 629 calls of the model |
| Time to check <sup>5</sup> | 1 h 23 min with 1 job, 1 h 26 min of CPU time |
| – Theorem 1 | 4 min: core 201 s, multiplier, divider and clock gate 46 s |
| – Theorem 2 | 1 h 17 min: integer and system instructions, traps, memory 3,293 s; compressed instructions, multiply and divide 1,347 s |
| – tests and audits | 2 min |
| Largest process <sup>6</sup> | 7.8 GB |
| Disk | 3.5 GB of output |
| Steps <sup>7</sup> | 272 passed, 37 of them also with a certificate |
| Planted bugs in the RTL <sup>8</sup> | 66 of 66 caught, all with a run from reset |
| Past bugs put back into the RTL | 18 of 19 caught, all with a run from reset; the other one is outside the statement ([details](cores/cv32e20/README.md#past-bugs)) |
| Errors found in the RTL | none |

### CORE-V Wally rv32e

| | |
|---|---|
| RTL | [openhwfoundation/cvw](https://github.com/openhwfoundation/cvw), branch `dh/sail-platform`, no tag, commit `9d081ced22f9`, 2026-12-31: `main` and [four commits that change no RTL](cores/cvw-rv32/README.md#the-commit-of-wally) |
| Sail model | [riscv/sail-riscv](https://github.com/riscv/sail-riscv), branch `master`, tag `0.17.1`, commit `23337e32c831`, 2026-12-08 |
| Core | 32-bit, 5-stage in-order pipeline, single issue, one AHB bus for instructions and data |
| Proved configuration | `config/rv32e`: RV32E, no traps, no privileged modes, no CSRs |
| Size of the RTL <sup>1</sup> | 2,200 lines in 29 files, without comments and blank lines |
| Size of the proof <sup>2</sup> | 1,770 lines in `formal/rv32e`, and 2,050 in `formal/common`, which `rv32imc` uses too. The one-step description has 150 of them, and the file with the claims and invariants of Theorem 1 has 390 |
| State in Theorem 1 <sup>3</sup> | 1,900 bits, core and description together |
| Time to write <sup>4</sup> | about 2 hours with AI, 0.31 million tokens of AI output in 225 calls of the model, for the first complete run. Later repairs are counted with those of `rv32imc` |
| Time to check <sup>5</sup> | 21 min with 4 jobs, 50 min of CPU time, on a busy server |
| Largest process <sup>6</sup> | 4.2 GB |
| Disk | 1.5 GB of output |
| Steps <sup>7</sup> | 81 in all: 47 `PASS` and 34 `CHECKED` |
| Planted bugs in the RTL <sup>8</sup> | 14 of 14 caught, 10 with a run from reset |
| Past bugs put back into the RTL | 2 concern this core: one makes an invariant fail, and one is not caught, because it is harmless here ([details](cores/cvw-rv32/README.md#past-bugs)). In a separate [blind test](cores/cvw-rv32/formal/rv32e/README.md#blind-test-with-past-bugs) of an early version, the proof failed for the 7 bugs of 12 that can change a program |
| Errors found in the RTL | none |

### CORE-V Wally rv32imc

| | |
|---|---|
| RTL and Sail model | the same commits as for `rv32e` |
| Core | 32-bit, 5-stage in-order pipeline, single issue, local instruction and data memories, one AHB bus |
| Proved configuration | `config/rv32imc`: RV32IMC, Zicsr, Zicntr, Zihpm, machine and user mode, interrupts; no caches, virtual memory or PMP |
| Size of the RTL <sup>1</sup> | 4,200 lines in 57 files, without comments and blank lines |
| Size of the proof <sup>2</sup> | 5,910 lines in `formal/rv32imc`, and the shared 2,050 in `formal/common`. The one-step description has 360 of them, and the file with the claims and invariants of Theorem 1 has 680 |
| State in Theorem 1 <sup>3</sup> | 5,100 bits, core and description together |
| Time to write <sup>4</sup> | about 13 hours with AI, 1.1 million tokens of AI output in 1,048 calls of the model, for the first complete run. Later repairs took more, see <sup>i</sup> [above](#cores-rtl) |
| Time to check <sup>5</sup> | 2 h 3 min with 4 jobs, 4.0 h of CPU time, on a busy server |
| – Theorem 1 | 27 min, with the covers, the models of the blocks and the weaker statement |
| – multiplier, divider and decompressor | 28 min |
| – Theorem 2 | 69 min |
| Largest process <sup>6</sup> | 12.3 GB |
| Disk | 3.7 GB of output |
| Steps <sup>7</sup> | 409 in all: 346 `PASS` and 63 `CHECKED` |
| Planted bugs in the RTL <sup>8</sup> | 54 in the core: 39 caught with a run from reset, 2 by the induction only, 11 in the proof of a block, 1 by the check of the assumptions; the core proof misses the other one, and the proof of the decompressor catches it. 20 in the multiplier, divider and decompressor: all caught. Another 42 in the description, the claims and the Sail export: all caught ([details](cores/cvw-rv32/README.md#planted-bugs)) |
| Past bugs put back into the RTL | 8 concern this core: 4 caught with a run from reset, 1 makes an invariant fail, 3 were not caught. Two of these are harmless here; the third showed a gap in the proof, which is closed ([details](cores/cvw-rv32/README.md#past-bugs)) |
| Errors found in the RTL | none in this configuration. With `EXTERNAL_STALL_SUPPORTED` = 1, which it does not set, there is [one known problem](cores/cvw-rv32/formal/rv32imc/README.md#known-problem-of-the-rtl); no fix was merged on 2027-01-01 |

### SERV, interim

**This is not a finished proof, and the core has ten known errors.** All steps of one complete run from a clean copy passed on 2027-01-01, with these errors left out of the statement. [Its page](cores/serv/README.md) lists them, and what the statement leaves out because of them. Two reviews by AI agents came before that run, and a third look after it found the statement justified. After that the proof was changed, so the result is out of date and the complete check has to run again. A fourth look at these changes found the statement justified too. Nobody has reviewed what was changed after that, which is checks, tests and texts, but not the statement.

| | |
|---|---|
| RTL | [olofk/serv](https://github.com/olofk/serv), commit `f200eb2ed7b6`, 2026-08-25; [zeeshanrafique23/mdu](https://github.com/zeeshanrafique23/mdu), commit `8016099f2442`, 2024-11-21 |
| Sail model | [riscv/sail-riscv](https://github.com/riscv/sail-riscv), tag `0.17.1`, commit `23337e32c831`, 2026-12-08 |
| Core | 32-bit, bit-serial, one instruction at a time, separate Wishbone buses for instructions and data |
| Proved configuration | RV32IMC, Zicsr, Zifencei, machine mode |
| Size of the RTL <sup>1</sup> | 2,250 lines in 17 files |
| Size of the proof <sup>2</sup> | 4,420 lines, of which the one-step description has 300 and the claims and invariants of Theorem 1 have 700; 7 more files are links to those of CV32E40P |
| Time to check <sup>5</sup> | 1 h 58 min with 2 jobs, 4.2 h of CPU time, on a busy Mac on 2027-01-01. Unlike for the other cores this includes the planted errors |
| – Theorem 1 | 13 min: core 607 s, tests that the exclusions are needed 146 s, multiplier and divider 51 s |
| – Theorem 2 | 1 h 23 min: integer and system instructions, traps, memory 4,075 s, with the planted errors in the specification; compressed instructions, multiply and divide 905 s |
| – planted errors in the RTL and the statement, audits | 21 min |
| Largest process <sup>6</sup> | 11.9 GB |
| Steps <sup>7</sup> | 283 passed, and 35 certificates |
| Planted bugs <sup>8</sup> | In the last complete run 87 of 87 caught: 34 in the RTL of SERV, 10 in the statement, 33 in the specification, and 10 in the multiplier, the divider and the comparison of the units with Sail. Added after it: 14 in the RTL and 9 wrong connections of the multiplier and divider, all caught; and 100 at places in the RTL that a program chose, of which 92 were caught and 8 change nothing that the statement is about |
| Past bugs put back into the RTL | 39: 1 missed, which does harm: the statement ends at an instruction for `misa`; 34 caught with a run from reset; 4 by the induction only ([details](cores/serv/README.md#past-bugs)) |
| Time to write, tokens | not measured |
| Errors in this RTL that the statement leaves out | 10: 5 reported by us, 3 by others, 2 not reported |

### CORE-V Wally rv64gc, interim

**This is not a finished proof.** [Its page](cores/cvw-rv64gc-interim-2026-12-28/README.md) lists the known weak places first.

| | |
|---|---|
| RTL | [openhwfoundation/cvw](https://github.com/openhwfoundation/cvw), branch `main`, commit `a203939bdd90`, 2026-12-25, configuration `config/rv64gc` |
| Sail model | [riscv/sail-riscv](https://github.com/riscv/sail-riscv), tag `0.17.1`, commit `23337e32c831`, 2026-12-08 |
| Size of the RTL <sup>1</sup> | 11,300 lines in 194 files, without the peripherals |
| Size of the proof | 30,300 lines in `formal/rv64gc` and `formal/fp`, with comments and the lists of planted bugs |
| Time to check <sup>5</sup> | 9 h 20 min of wall time with 4 jobs, on a busy machine on 2026-12-28. CPU time and the largest process were not measured |
| – pipeline | 2 h 12 min, and 1 h 24 min for the conditions on programs |
| – one-step description against Sail | 2 h 13 min |
| – integer units and decompressor | 1 h 17 min |
| – floating point | 48 min in ACL2, and 15 min for its connection to the pipeline |
| – caches, TLBs, page-table walker, PMP | 35 min |
| – comparison of the parts | 36 min |
| Time to write <sup>4</sup> | about 69 hours by seven AI agents, up to six at a time, starting from scripts of the rv32e and rv32imc proofs; 6.0 million tokens of AI output in 5,553 calls of the model |
| Steps <sup>7</sup> | 1,072 passed, 546 of them also with a certificate |
| Planted bugs in the pipeline <sup>8</sup> | 88 of 90 caught with a run that shows the error or by the PMP proof; for 2 only the induction fails. These tests were separate runs |
| Errors in this RTL that the statement leaves out | 5, [with their issues and fixes](cores/cvw-rv64gc-interim-2026-12-28/README.md#known-errors-of-this-rtl); no fix is merged yet |

## FPUs in numbers

The definitions above also hold here, with these differences. <sup>2</sup> The proof files and scripts of an FPU, and the lemmas that both FPUs share. The link to IEEE 754 is separate.
<sup>7</sup> A step is one line `PASS` or `CHECKED`. `CHECKED` has a certificate, and with `PASS` two solvers gave the same answer.

| | CVFPU, `fpnew_fma` | HardFloat Release 1 |
|---|---|---|
| RTL | [openhwgroup/cvfpu](https://github.com/openhwgroup/cvfpu), branch `master`, no tag, commit `355c388ed089`, 2026-07-24; common_cells `v1.21.0`, commit `6aeee85d0a34`, 2021-01-28 | [HardFloat-1.zip](https://www.jhauser.us/arithmetic/HardFloat-1.zip), Release 1, 2019-07-29, no commit |
| Proved configuration | `NumPipeRegs` = 0; half, single and double | RISC-V variant, tininess after rounding; half, single and double |
| Size of the RTL <sup>1</sup> | 955 lines | 830 lines |
| Size of the proof <sup>2</sup> | 443 lines for this FPU, 1,302 lines shared by both; the link to IEEE 754 has 3,454 | 535 lines for this FPU, 1,302 lines shared by both; the link to IEEE 754 has 3,454 |
| Time to check <sup>5</sup> | 1 h 04 min with 4 jobs, 3.7 h of CPU time, on a busy machine | 1 h 14 min with 4 jobs, 3.5 h of CPU time, on a busy machine |
| Largest process <sup>6</sup> | 4.2 GB | 4.2 GB |
| Steps <sup>7</sup> | 1,176 passed, 1,161 of them with a certificate | 1,097 passed, 1,046 of them with a certificate |
| Planted bugs <sup>8</sup> | 20 of 20 caught, 5 of them in the specification | 19 of 19 caught, 5 of them in the specification |
| Errors found in the RTL | none | none |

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

- If an invariant or the one-step description is wrong, the proof fails. The exception is a mistake at a joint that only a reader checks, or in something that no claim mentions.
- The solvers cannot tell whether the claims are the right ones, whether an assumption is too strong, or whether the repairs of the translation from Sail are correct.
  The AI wrote these too. Planted bugs and random tests give some evidence, but a person should read them.

**Compared with earlier work.** The methods are not new:

- [Burch and Dill](https://doi.org/10.1007/3-540-58179-0_44) compared a pipeline with a one-step specification automatically in 1994.
- [Kami](https://adam.chlipala.net/papers/KamiICFP17/) proved RISC-V processors in the Coq proof assistant (2017). They were written in its own language for that purpose.
- [ISA-Formal](https://alastairreid.github.io/papers/CAV_16) at Arm translated the official Arm specification to Verilog, and checked eight processors with commercial model checkers (2016).
- The [proof of CHERIoT-Ibex](https://arxiv.org/abs/2502.04738) translated a Sail model to SystemVerilog, and proved the core for runs of any length with a commercial tool (2025).
  It is the closest to the proofs here. [Ibex](https://github.com/lowRISC/ibex/tree/master/dv/formal) has a similar proof.
- [ACL2](https://www.cs.utexas.edu/~moore/acl2/) is a theorem prover, not an AI. It has long been used for floating-point hardware, where solvers alone often get stuck.
  The [interim result for the Wally rv64gc core](cores/cvw-rv64gc-interim-2026-12-28/README.md) uses it for the FPU. Of the finished proofs here, only the [proofs of FPUs](#floating-point-units-fpus) use it.

What changes is who does the slow part. The authors of the CHERIoT-Ibex proof write that their invariants "are almost entirely discovered iteratively and manually by observing counterexample traces".
The AI does the same loop, only faster: CV32E40P took about 14 hours from the first file to the complete run that passed, with about 40 failed inductions on the way for the core alone.
This is one small core, and not a controlled comparison. Those experts also had to develop the methods that are used here.

## Origins and licences

The files are under the Solderpad Hardware License 2.1, or at your option the Apache License 2.0 (`Apache-2.0 WITH SHL-2.1`, see [LICENSE](LICENSE)), if they do not say otherwise.

- `install-tools.sh` and many scripts, and some of the specification and helper files, contain code adapted from the formal proofs of CORE-V Wally, which are in [cores/cvw-rv32](cores/cvw-rv32/README.md). The files say so. The proof of CV32E40P does not rest on the proofs of Wally. `cores/cvw-rv64gc-interim-2026-12-28` has an interim version of the proof for rv64gc. The specification, the lemmas and the ACL2 books in `fp/` started as part of the proof of the FPU of Wally ([cvw#2260](https://github.com/openhwfoundation/cvw/pull/2260)).
- The files in `cores/cvw-rv32` belong to the [CORE-V Wally](https://github.com/openhwfoundation/cvw) project and keep its notices. The RTL itself is not in this repository.
- `cores/cv32e40p-v1/proof/sail/sail.json` and `cores/cv32e20/proof/sail/sail.json` are the Sail configurations for these cores from the [RISC-V Architectural Certification Tests](https://github.com/riscv/riscv-arch-test), Copyright (c) 2026 Eclipse Foundation, under Apache-2.0 ([LICENSES/Apache-2.0.txt](LICENSES/Apache-2.0.txt)).
- Some scripts hold short pieces of the text of [sail-riscv](https://github.com/riscv/sail-riscv), which is under a BSD two-clause licence. Its notice is in [LICENSES/sail-riscv.txt](LICENSES/sail-riscv.txt).
- The patches, the lists of mutants and the models of the multiplier and the divider hold short pieces of the RTL of [CV32E40P](https://github.com/openhwfoundation/cv32e40p), which is under the Solderpad Hardware License 0.51 ([LICENSES/cv32e40p.txt](LICENSES/cv32e40p.txt)). The RTL itself is not in this repository.
- The same kinds of files in `cores/cv32e20/` hold short pieces of the RTL of [CV32E20](https://github.com/openhwfoundation/cve2), which is under Apache-2.0 ([LICENSES/Apache-2.0.txt](LICENSES/Apache-2.0.txt)). That core comes from [Ibex](https://github.com/lowRISC/ibex), whose notice is in [LICENSES/ibex-NOTICE.txt](LICENSES/ibex-NOTICE.txt).
- The patches and the lists of planted bugs in `cores/serv/` hold short pieces of the RTL of [SERV](https://github.com/olofk/serv), which is under the ISC licence ([LICENSES/serv.txt](LICENSES/serv.txt)), and of its [MDU](https://github.com/zeeshanrafique23/mdu), which is under Apache-2.0 ([LICENSES/Apache-2.0.txt](LICENSES/Apache-2.0.txt)).
- The lists of planted bugs and the build files in `fp/` hold single lines of the RTL of [CVFPU](https://github.com/openhwgroup/cvfpu), under the Solderpad Hardware License 0.51 ([LICENSES/cvfpu.txt](LICENSES/cvfpu.txt)),
  and of [Berkeley HardFloat](https://www.jhauser.us/arithmetic/HardFloat.html), under a BSD three-clause licence ([LICENSES/hardfloat.txt](LICENSES/hardfloat.txt)).
