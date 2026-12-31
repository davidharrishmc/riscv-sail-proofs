# Proofs against the Sail RISC-V model

This repository holds finished formal proofs against the official [Sail RISC-V model](https://github.com/riscv/sail-riscv), with everything needed to run them again.
Each proof has its own directory. Its README states exactly what is proved, what is left out, and what you have to trust.

**Who made this.** The proofs, the scripts and the texts were written by an AI (Claude, from Anthropic) under the direction of a human.
No outside expert has reviewed them yet. Please read them with that in mind.
The solvers check the logic, but only a reader can check that the right thing was proved. Every README lists where to look.

## Cores (RTL)

A proof in this section is about the RTL of one exact version of one core, in one configuration.
It says: for programs of any length, the core does what the Sail model says, under the assumptions and within the limits that the README of the core lists.
It says nothing about other versions or configurations, synthesis or physical timing.

| Core | Version | Configuration | Result | Not covered, among others |
|---|---|---|---|---|
| [CV32E40P](cv32e40p-v1/README.md) | `cv32e40p_v1.0.0`, commit 120ac3ee | RV32IMC, machine mode, no FPU, no PULP extensions | Every step passes. No error of the RTL was found. | debug, bus errors, FPU, PULP, platform interrupts 16-31 against Sail |

### How a proof works

```mermaid
%%{init: {"flowchart": {"wrappingWidth": 420}, "themeVariables": {"clusterBkg": "#f6f8fa", "clusterBorder": "#d0d7de"}}}%%
flowchart TB
  rtl@{ shape: docs, label: "<b>RTL of the core</b><br/>Verilog or SystemVerilog<br/>unmodified, with its pipeline" }
  spec@{ shape: docs, label: "<b>One-step description</b><br/>SystemVerilog, written for the proof<br/>one instruction at a time" }
  sail@{ shape: docs, label: "<b>Official RISC-V model</b><br/>Sail<br/>one instruction at a time" }
  p1["<b>Proof 1: over time</b><br/>The pipeline gives the same results,<br/>for any program of any length"]
  p2["<b>Proof 2: one step</b><br/>Each instruction, trap and interrupt<br/>changes the state in the same way"]
  res(["<b>The RTL does what the Sail model says</b>"])
  rtl --> p1
  spec --> p1
  spec --> p2
  sail --> p2
  p1 --> res
  p2 --> res
  classDef src fill:#fff8c5,stroke:#9a6700,color:#111
  classDef tool fill:#dbeafe,stroke:#2563eb,color:#111
  classDef out fill:#dcfce7,stroke:#16a34a,color:#111
  class rtl,spec,sail src
  class p1,p2 tool
  class res out
```

The one-step description divides a hard problem into two easier ones. Proof 1 is about the pipeline, and proof 2 is about the meaning of each instruction.
**You do not have to trust this description.** If it said something else than Sail, proof 2 would fail, and if the RTL did something else than it says, proof 1 would fail.

The next figure shows the files and the tools. Pages are source files, boxes are tools, and the labels on the arrows are the formats of the files that a tool writes.

```mermaid
%%{init: {"flowchart": {"wrappingWidth": 420}, "themeVariables": {"clusterBkg": "#f6f8fa", "clusterBorder": "#d0d7de"}}}%%
flowchart TB
  rtl@{ shape: docs, label: "<b>RTL of the core</b><br/>Verilog or SystemVerilog<br/>unmodified" }
  ref@{ shape: docs, label: "<b>Claims of proof 1</b><br/>SystemVerilog assertions<br/>what must agree in every cycle" }
  spec@{ shape: docs, label: "<b>One-step description</b><br/>SystemVerilog<br/>written for the proof" }
  eq@{ shape: docs, label: "<b>Claims of proof 2</b><br/>SystemVerilog assertions<br/>what must agree after a step" }
  model@{ shape: docs, label: "<b>Official RISC-V model</b><br/>Sail<br/>sail-riscv" }
  json@{ shape: doc, label: "<b>Options of the core</b><br/>JSON<br/>extensions, memory map" }
  sail["<b>Sail</b><br/>translates the model"]
  wrap["<b>Python scripts</b><br/>repair known errors of the translation"]
  y1["<b>Yosys with yosys-slang</b><br/>Proof 1: over time"]
  y2["<b>Yosys with yosys-slang</b><br/>Proof 2: one step, for each part of the ISA"]
  bit["<b>yosys-smtbmc with an SMT solver</b><br/>searches for a counterexample"]
  aig["<b>Yosys and a Python script</b><br/>write the same question as a SAT problem"]
  cad["<b>CaDiCaL</b><br/>solves it again and writes a proof"]
  cake["<b>cake_lpr</b><br/>verified checker of that proof"]
  pass(["<b>PASS</b><br/>there is no counterexample"])
  chk(["<b>CHECKED</b><br/>the solver need not be trusted"])
  model --> sail
  json --> sail
  sail -->|"SystemVerilog (.sv)"| wrap
  rtl --> y1
  ref --> y1
  spec --> y1
  spec --> y2
  eq --> y2
  wrap -->|"SystemVerilog (.sv)"| y2
  y1 -->|"RTLIL (.il)"| aig
  y1 -->|"SMT-LIB (.smt2)"| bit
  y2 -->|"RTLIL (.il)"| aig
  y2 -->|"SMT-LIB (.smt2)"| bit
  bit --> pass
  aig -->|"DIMACS (.cnf)"| cad
  cad -->|"DIMACS (.cnf) and LRAT (.lrat)"| cake
  cake --> chk
  classDef src fill:#fff8c5,stroke:#9a6700,color:#111
  classDef tool fill:#dbeafe,stroke:#2563eb,color:#111
  classDef out fill:#dcfce7,stroke:#16a34a,color:#111
  class rtl,ref,spec,eq,model,json src
  class sail,wrap,y1,y2,bit,aig,cad,cake tool
  class pass,chk out
```

You do have to trust the translation of Sail to SystemVerilog with its repairs, and Yosys. Random programs that run on Sail's own simulator test the description and that translation.
The figure leaves out the separate proofs of large units, such as a multiplier or a divider. Some steps have no certificate, and then two different solvers have to agree. The README of each core says which.

### Running a check of a core

You need an x86-64 or ARM (aarch64) Linux machine with `bash`, `curl`, `git`, `make`, `patch`, `perl`, `python3` (3.9 or later) and a C++ compiler that knows C++20.
No root access is needed. The tools take 2.6 GB of disk space, and the output of the complete check of CV32E40P takes 3.5 GB.

```bash
./install-tools.sh ~/riscv-sail-tools                 # once
export PATH=~/riscv-sail-tools/bin:$PATH
cd cv32e40p-v1
./fetch-rtl.sh                                        # the unmodified RTL, from GitHub
./check.sh ~/riscv-sail-tools/sail-riscv ~/cv32e40p-out 2
```

The last line runs the complete check with 2 jobs. It takes hours and needs a process of 10 GB.
[cv32e40p-v1/README.md](cv32e40p-v1/README.md) has a short first try that takes minutes.

The reported results come from x86-64. ARM is new, and the complete check has not finished on it yet.
The workflow [check-cv32e40p-v1](.github/workflows/check-cv32e40p-v1.yml) runs the first try or the complete check on both kinds of machine, when someone starts it by hand.

`install-tools.sh` installs the tools for the proofs of cores, in fixed versions. Except for Verilator, they are the ones that the proof used:

| Tool | Version | Used for |
|---|---|---|
| OSS CAD Suite | 2026-11-16 | Yosys with yosys-slang, yosys-smtbmc, Bitwuzla, Yices, cvc5, Verilator |
| Sail | 0.20.3, with its z3 4.13.0 | the export of the Sail model to SystemVerilog |
| sail-riscv | 0.17.1, source and released simulator | the model itself |
| CaDiCaL | 2.1.3 | a second solution of a step, with a proof |
| `cake_lpr` | commit 2f20b14 | the verified checker for those proofs |

Verilator was 5.054 in the run that the README of the core reports, and the suite has a development version after 5.054.
Only the tests by simulation use it, not the proof.

### Reading the result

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
| Faults on the bus | has checks for them | not covered for CV32E40P |

So riscv-formal is much easier to use on a new or changed core. A proof of a core here takes more work, and says more about one version of the RTL.

## Origins and licences

The files are under the Solderpad Hardware License 2.1, or at your option the Apache License 2.0 (`Apache-2.0 WITH SHL-2.1`, see [LICENSE](LICENSE)), if they do not say otherwise.

- `install-tools.sh` and many scripts, and some of the specification and helper files, contain code adapted from the formal proofs of [CORE-V Wally](https://github.com/openhwfoundation/cvw/pull/2234). The files say so. The proofs of Wally themselves are not used here.
- `cv32e40p-v1/proof/sail/sail.json` is the Sail configuration for this core from the [RISC-V Architectural Certification Tests](https://github.com/riscv/riscv-arch-test), Copyright (c) 2026 Eclipse Foundation, under Apache-2.0.
- Some scripts hold short pieces of the text of [sail-riscv](https://github.com/riscv/sail-riscv), which is under a BSD two-clause licence. Its notice is in [LICENSES/sail-riscv.txt](LICENSES/sail-riscv.txt).
- The patches, the lists of mutants and the models of the multiplier and the divider hold short pieces of the RTL of [CV32E40P](https://github.com/openhwfoundation/cv32e40p), which is under the Solderpad Hardware License 0.51 ([LICENSES/cv32e40p.txt](LICENSES/cv32e40p.txt)). The RTL itself is not in this repository.
