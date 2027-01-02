<!-- Copyright (C) 2026 David_Harris@hmc.edu -->
<!-- SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1 -->
# Two proofs against Sail: Ibex and CV32E20

lowRISC proved Ibex, and we proved [CV32E20](README.md), a fork of Ibex from March 2022. Both compare RTL with the Sail RISC-V model, for programs of any length.
The author of our proof, an AI, had studied lowRISC's proof and borrowed a few invariants. No outside expert has reviewed our proof or this page.
This page was written on 2027-01-01 from the files of Ibex at commit [`e9f55342edbd`](https://github.com/lowRISC/ibex/tree/e9f55342edbd27e9e17a0e41b1c95a81abb5eac8/dv/formal) (2026-09-14) and of our proof at commit `16ad370`. We read lowRISC's proof and did not run it.

| | Ibex | CV32E20 |
|---|---|---|
| Claim | [README](https://github.com/lowRISC/ibex/blob/e9f55342edbd27e9e17a0e41b1c95a81abb5eac8/dv/formal/README.md#L96): the same memory operations in the same order as Sail. Each instruction starts from the state that the last one left, and changes it as Sail does | Registers, PC, CSRs and data accesses are those of Sail after each instruction |
| Configuration | RV32IMC, **machine and user mode, 4 PMP regions with Smepmp**, 3 stages ([top.sv](https://github.com/lowRISC/ibex/blob/e9f55342edbd27e9e17a0e41b1c95a81abb5eac8/dv/formal/check/top.sv#L171)) | RV32IMC, machine mode, no PMP, 2 stages |
| Memory | No bus errors. Open-source flow: no waits. Jasper flow: waits up to 5 cycles ([mem.sv](https://github.com/lowRISC/ibex/blob/e9f55342edbd27e9e17a0e41b1c95a81abb5eac8/dv/formal/check/protocol/mem.sv#L14); the [README](https://github.com/lowRISC/ibex/blob/e9f55342edbd27e9e17a0e41b1c95a81abb5eac8/dv/formal/README.md#L204) says 10, and that the last step was tried only with 1) | Any wait, bus errors too |
| Interrupts | A request stays until a data access is granted ([irqs.sv](https://github.com/lowRISC/ibex/blob/e9f55342edbd27e9e17a0e41b1c95a81abb5eac8/dv/formal/check/protocol/irqs.sv#L17)). [Not checked](https://github.com/lowRISC/ibex/blob/e9f55342edbd27e9e17a0e41b1c95a81abb5eac8/dv/formal/README.md#L183) that one is ever taken | Free in every cycle; taken before the next instruction |
| Progress | [README](https://github.com/lowRISC/ibex/blob/e9f55342edbd27e9e17a0e41b1c95a81abb5eac8/dv/formal/README.md#L147): a step at least every 212 cycles, if memory and wake-up are fast. [Commented out](https://github.com/lowRISC/ibex/blob/e9f55342edbd27e9e17a0e41b1c95a81abb5eac8/dv/formal/thm/riscv.proof#L135) by default | At most 52 cycles per step, not counting waits for the environment |
| Reset; fetch from the right PC | [Both open](https://github.com/lowRISC/ibex/blob/e9f55342edbd27e9e17a0e41b1c95a81abb5eac8/dv/formal/README.md#L97) | Both proved; the first PC, `mtvec` and `mcountinhibit` are not compared with Sail |
| Multiply, divide | Results [assumed](https://github.com/lowRISC/ibex/blob/e9f55342edbd27e9e17a0e41b1c95a81abb5eac8/dv/formal/thm/riscv.proof#L57) | Proved |
| CSRs not compared | Accesses to `mie`, `mcycle`, `minstret`, `mcountinhibit` and event counters, among [others](https://github.com/lowRISC/ibex/blob/e9f55342edbd27e9e17a0e41b1c95a81abb5eac8/dv/formal/check/top.sv#L471) | Values of event counters; trigger CSRs and `secureseed` |
| Not covered | Debug, non-maskable and fast interrupts, B extension | Debug, non-maskable interrupt, B extension; fast interrupts against Sail |
| Sail | Changed forks of the [model](https://github.com/lowRISC/sail-riscv/tree/81a266b6f65365b34180af7b91708265da653878) (2024) and the [compiler](https://github.com/lowRISC/sail/tree/99513016db9bf5287650f01885d56957ae104c97); a [script](https://github.com/lowRISC/ibex/blob/e9f55342edbd27e9e17a0e41b1c95a81abb5eac8/dv/formal/spec/fix_bugs.py) edits the output | Official model 0.17.1 and compiler 0.20.3; scripts replace parts of the text and repair the output |
| RTL | Unchanged. The [README](https://github.com/lowRISC/ibex/blob/e9f55342edbd27e9e17a0e41b1c95a81abb5eac8/dv/formal/README.md#L51) still mentions a patch, which was [deleted](https://github.com/lowRISC/ibex/commit/50e7331f42) in April 2025 | Unchanged |
| Tools | Jasper (commercial), or Yosys and rIC3, which is not asked for [certificates](https://github.com/lowRISC/ibex/blob/e9f55342edbd27e9e17a0e41b1c95a81abb5eac8/dv/formal/conductor.py#L415) | Yosys, Bitwuzla and others; a second solver or a checked certificate for each proof step |
| Run time | 2 h 18 min to 2 h 28 min in six [CI runs](https://github.com/lowRISC/ibex/actions/workflows/ci-formal.yml) of later versions, 2026-12-30 to 2027-01-01, with a [limit of 60 GB](https://github.com/lowRISC/ibex/blob/e9f55342edbd27e9e17a0e41b1c95a81abb5eac8/.github/workflows/ci-formal.yml#L24) | 1 h 23 min on a free runner with 16 GB |
| Known bugs put in | We found no such test | Caught: 111 of 111 planted, 18 of 19 past |

**Helper properties.** Both proofs need many facts about the inside of the core, found mostly by reading failed attempts.
lowRISC proves them in 23 stages, and the solver looks back as many cycles as it needs, mostly 1 or 2 ([stored results](https://github.com/lowRISC/ibex/tree/e9f55342edbd27e9e17a0e41b1c95a81abb5eac8/dv/formal/strategies)).
In CV32E20 all helpers of the core must hold together after a single cycle.

**Where the proof of Ibex does more.** PMP, user mode and the third stage make its problem harder. It compares RTL and Sail directly, while ours goes through our own one-step description, with some joints checked only by reading. It runs on pull requests. And the work found real bugs: the [paper](https://arxiv.org/abs/2502.04738) names two in Ibex, one in PMP and one with RV32E, which match issues [2193](https://github.com/lowRISC/ibex/issues/2193) and [2178](https://github.com/lowRISC/ibex/issues/2178). Ours found none. That paper is mostly about another core, CHERIoT-Ibex. Its roughly 30 bugs and its separate proof of the fetch buffer belong to that core.

**What this teaches.** Anyone can repeat our proof and the open-source flow of Ibex without a licence. The times do not rank the methods, because cores, Sail versions and machines differ.
"Proved against Sail" can mean quite different things; read the assumptions first. Free bus timing, reset, fetch and divide were affordable on the simpler core, but neither proof shows that with PMP and a third stage.
A third proof is worth the work if it does: Ibex with PMP, user mode, bus errors, any bus delay, progress, multiply and divide, against an unchanged Sail model.
