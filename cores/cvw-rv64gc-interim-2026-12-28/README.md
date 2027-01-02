# Interim result: CORE-V Wally rv64gc against the Sail RISC-V model, 2026-12-28

**This is not a finished proof, and it must not be cited as a verification of the core.**
Every step of one complete run passed. Since then we have found places where the proof claims less than it seems to, or where nobody checked that its parts fit together.
A corrected proof of a newer version is in work. It will replace this directory.

We publish this run because it shows what was covered on that date, and what such a proof can miss although all of its steps pass.

- **Author.** An AI (Claude) wrote the proof, the scripts and this text under the direction of a human. No outside expert has reviewed them.
- **No error of the RTL is known to be hidden by the weak places below.** Most of the comparisons have been run again with corrections, and none has shown a new error of the RTL. That work is not complete, so this is no evidence that there is none.
- **Known errors of the RTL** do exist in this version. The statement leaves them out: see [Known errors of this RTL](#known-errors-of-this-rtl).

## What is wrong or weak in this proof

### 1. The comparison with Sail can overlook an exception

The Sail compiler 0.20.3 translates the Sail model to SystemVerilog, and loses some results on the way ([sail issue 1913](https://github.com/rems-project/sail/issues/1913)).
In some functions, an exception that Sail raises never reaches the output. A claim that "Sail raises no exception here" can then pass although Sail does raise one.
Only a part of this proof repaired that. **These comparisons ran without the repair:**

| Part | Comparisons |
|---|---|
| `mmu` | the PMP check, the PMA check, and the page-table walk with the address translation |
| `units` | 40 classes of integer instructions, 27 of compressed instructions, multiply, divide and remainder |
| `sail` | the 40 classes of integer instructions in the one-step description |
| `fpu` | FCVTMOD.W.D |

They do compare the results. But they do not show that Sail accepts the instruction and raises nothing.
The comparison of the PMA check even assumed that Sail raises nothing, and that of the PMP check claimed nothing about it.

### 2. Some results of Sail are compared with nothing

A solver proves the claims that were written. It does not notice one that is missing. A check that we wrote later asks whether the claims fix every result of Sail. In the newer version of the same comparisons it found results that no claim reads:

- 47 registers of Sail in the comparison of a whole step, `sail/step_equiv.sv`
- parts of the answers in the comparisons of fetch, PMP, PMA, the page-table walk, and the cache-block instructions

If Sail changed one of these and the core did not, this run would still pass.

### 3. For floating point, one error of the translation hides a part of the question

Sail's translation gives some slices of a vector the wrong length. In the comparison `sail fp`, every half- and single-precision operand therefore became the canonical NaN, whether it was boxed correctly or not.
So this comparison does not show, for these two formats, that the result depends only on the registers that the instruction names.
The theorems in ACL2 about the values do not use this translation.

### 4. Integer divide and remainder are not fully proved

The divider is part of the FPU. Two facts about it, one about each digit stage and one about the alignment of the operands, were proved for a single stage or block alone.
The proof of the whole divider then assumes them. No step of this run shows that they hold for the four stages inside the real FPU in every cycle, also while it computes square roots.
Ten steps that we wrote later prove this, and they pass. They are not in this directory.

### 5. Nothing checks some of the joints

The proof has many parts. In the proof of the pipeline, simpler models stand for the caches, the TLBs, the FPU, the multiplier, the register files and the PMP checkers. Each model is compared with its RTL in a separate proof.
That the separate proof fits the place where the model is used was mostly checked by scripts and by reading, not by a solver:

- **Sizes.** The memories of the caches were proved for the size that a script names. Nothing compares this with the size in the core. They are equal in this version, but the run would also pass if the RTL had one row less.
- **The list of assumptions.** `formal/rv64gc/join/ledger.txt` says for each assumption who proves it. About 30 entries rest on a comparison of two texts by reading.
- **The PMP model** is right only for register values that the CSRs can hold, and it is compared with the RTL only in cycles without reset. For the caches, TLBs, multiplier and FPU, a step shows that their outputs during reset do not matter. For the PMP checkers, nothing shows it.

### 6. Sail was not set up exactly like Wally

`sail.json` and `config.vh` of this version differ in some points: the size of the CLINT, an interrupt generator that only Sail has, the permissions of the boot ROM, and the upper bits of `mhpmevent`. The proof makes exceptions for them.
Nothing is shown about Sail's answer for an access to these addresses. Later versions of Wally may change `sail.json`; see [cvw pull request 2270](https://github.com/openhwfoundation/cvw/pull/2270).

### 7. Arguments on paper, and trust

- Seven links are arguments in words. The log prints them as `PAPER`. The largest says that the separate theorems about TLBs, walker and memory together give the translation that Sail computes.
- Six steps, lemmas on division, rest on one solver without a certificate. The log prints them as `ONE SOLVER`.
- Yosys, yosys-slang and Sail's translation are trusted. So are ACL2 and its reader for SystemVerilog, for floating point.

### 8. Two planted bugs were not caught from reset

These tests were separate runs, not a part of the run reported here. Of 90 planted changes in the pipeline proof, 86 were caught by a program from reset and 2 by the separate PMP proof.
For the other 2, `sret_spp` and `counteren`, the induction fails, but the search for a program from reset was cut off after three hours. An induction can fail for other reasons too, so these two are weak evidence.
This README gives no result for past bugs of Wally.

## What is not covered at all

- **Everything outside of the core**: peripherals, interrupt controllers, RAM and the bus fabric. The core ignores bus errors.
- **Debug, clock gating, synthesis and physical timing**, and every other version or configuration of Wally.
- **Progress of some kinds**: that a pending interrupt is taken within some time, that a waiting WFI ends, that a loop of LR and SC succeeds.
- What the event counters count, and how `time` advances.
- **Errors of the Sail model.** Where it is wrong, the proof follows it.

**Programs.** The statement ends at the first of some events, and says nothing from there to the next reset. A program never meets one if it keeps these five conditions:

1. The input `ExternalStall` stays low.
2. No SINVAL.VMA with an ASID (rs2 other than x0) in supervisor mode with translation on.
3. No WFI waits for its limit of 65,536 cycles with translation on, in user mode or with mstatus.TW = 1.
4. No page-table entry that a walk reads, also one on a wrong path, has a memory type (PBMT) other than 0.
5. Only one of Sv39, Sv48 and Sv57 is used between two SFENCE.VMA with rs2 = x0.

## Known errors of this RTL

The proof leaves these out. Conditions 1, 2 and 5 above avoid them. No fix was merged on 2027-01-01.

| Error | Issue | Fix in cvw |
|---|---|---|
| During `ExternalStall`, an interrupt that goes away can make the core lose an instruction | [cvw 2213](https://github.com/openhwfoundation/cvw/issues/2213) | [pull request 2214](https://github.com/openhwfoundation/cvw/pull/2214) (Hold off interrupts during ExternalStall) |
| During `ExternalStall`, a store that crosses a cache line and traps can overwrite another line | [cvw 2235](https://github.com/openhwfoundation/cvw/issues/2235), item 1 | [pull request 2251](https://github.com/openhwfoundation/cvw/pull/2251) (Hold off exceptions during ExternalStall), on top of 2214 |
| During `ExternalStall`, a page fault of a load or store can be lost, and its walk repeats | [cvw 2254](https://github.com/openhwfoundation/cvw/issues/2254) | [pull request 2251](https://github.com/openhwfoundation/cvw/pull/2251) too |
| After SINVAL.VMA with an ASID, a fetch can go on during its own page-table walk | [cvw 2253](https://github.com/openhwfoundation/cvw/issues/2253) | [pull request 2255](https://github.com/openhwfoundation/cvw/pull/2255) (Flush the fetches behind sinval.vma) |
| A TLB entry of one paging mode can translate another address in another mode | [cvw 2231](https://github.com/openhwfoundation/cvw/issues/2231) | [pull request 2273](https://github.com/openhwfoundation/cvw/pull/2273) (Compare the whole VPN in the TLB in every satp mode) |

## What the run does show

Within these limits, and if the parts fit together as described: the pipeline retires or traps instructions one at a time, in the order of the program. After each one, the registers, the PC, the privilege mode, the CSRs that are compared, and the memory are what the one-step description gives,
for programs of any length, with any bus timing, with caches, TLBs, PMP, interrupts and floating point, but for the gap of integer divide. Each comparison of this description with Sail holds as far as its claims go.

[formal/rv64gc/README.md](formal/rv64gc/README.md) has the statement that we wanted to prove, in full. **It was written before the weak places above were found, and it says more than this run shows.**

## What was compared

| | |
|---|---|
| RTL | [openhwfoundation/cvw](https://github.com/openhwfoundation/cvw), branch `main`, commit `a203939bdd9027d4501cb48d33afd204185179c9`, 2026-12-25, configuration `config/rv64gc`, unchanged |
| Sail model | [riscv/sail-riscv](https://github.com/riscv/sail-riscv), tag `0.17.1`, commit `23337e32c831e3cb569f5c3ffd7e3bfea1c62524`, 2026-12-08 |
| Floating point | IEEE 754 rules written in ACL2 (`formal/fp`), because Sail calls a library for the values |
| Tools | OSS CAD Suite 2026-11-16 (Yosys, Bitwuzla, Yices, cvc5), Sail 0.20.3 with z3, CaDiCaL 2.1.3, `cake_lpr` 2f20b14, ACL2 8.7 |
| Run | 2026-12-28, 9 hours 20 minutes with 4 jobs on a shared x86-64 server |
| Result | 1,618 steps: 1,072 `PASS` and 546 `CHECKED` (a certificate that the verified checker `cake_lpr` accepted); no failure |

The files in `formal` are those of the run, except for texts: notes of the work are left out, and some README files have a new first paragraph. [SHA256SUMS](SHA256SUMS) has the checksums of the RTL and of all files that the run read.
`formal/rv32e` and `formal/rv32imc` are here only because the scripts of `rv64gc` use files from them. They are not results.

## Running it

```bash
./fetch-rtl.sh                                                    # the unmodified RTL, and a comparison with SHA256SUMS
./formal/install-tools.sh ~/wally-tools                           # all tools but ACL2; x86-64 Linux
export PATH=~/wally-tools/bin:$PATH ACL2_DIR=<directory of ACL2>  # it has sbcl and bld/acl2-8.7
./formal/rv64gc/check.sh ~/wally-tools/sail-riscv ~/rv64gc-out 4  # everything; the last line has to be ALL STEPS PASSED
```

Plan for 10 hours on a free machine and much longer on a busy one, for 12 GB of memory for each job, and for 120 GB of disk. `check.sh --steps` lists the steps.
There is no script here that installs ACL2 8.7 with its books. `ALL STEPS PASSED` means that the steps passed, and nothing about the weak places above.

## Licence

As in the main README: `Apache-2.0 WITH SHL-2.1`. Some scripts and models hold short pieces of the text of sail-riscv ([licence](../../LICENSES/sail-riscv.txt)) and of the RTL of CORE-V Wally, which has the same licence as these files.
