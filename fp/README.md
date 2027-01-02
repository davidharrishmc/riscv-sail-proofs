# Floating-point units give the IEEE 754 results

The proofs here are about the RTL of floating-point units (FPUs). Each one says: for all operands and all five rounding modes, an operation of this FPU gives the result and
the exception flags that IEEE 754 and the RISC-V manual ask for.

| FPU | Operations | Formats | Result | Used in <sup>1</sup> |
|---|---|---|---|---|
| [CVFPU](cvfpu/README.md), `fpnew_fma` | add, subtract, multiply, fused multiply-add | half, single, double | passes, no RTL error found | [CVA6](https://github.com/openhwgroup/cva6), with exactly this commit; [CV32E40P](https://github.com/openhwgroup/cv32e40p) with FPU and [Snitch](https://github.com/pulp-platform/snitch_cluster), with other versions |
| [CVFPU](cvfpu/acl2/README.md), `fpnew_noncomp` | compare, minimum, maximum, sign injection, classify | half, single, double | passes, no RTL error found | as above |
| [CVFPU](cvfpu/acl2/conversions.md), `fpnew_cast_multi` | 30 conversions between formats and with integers | half, single, double, 32-bit and 64-bit integers | passes, no RTL error found | as above |
| [CVFPU](cvfpu/acl2/divide.md), `fpnew_divsqrt_th_64_multi` | divide | half, single, double | passes, no RTL error found | CVA6, if it has double precision, with two pipeline registers and without half precision, a configuration that the proof does not cover |
| [CVFPU](cvfpu/acl2/sqrt.md), the same unit | square root | half, single, double | passes, no RTL error found | as for divide |
| [HardFloat](hardfloat/README.md) Release 1, `mulAddRecFN` | fused multiply-add | half, single, double | passes, no RTL error found | [BlackParrot](https://github.com/black-parrot/black-parrot), a modified copy. Not in Rocket or BOOM, which use the [Chisel version](https://github.com/ucb-bar/berkeley-hardfloat), another source |
| [SoftFloat](https://www.jhauser.us/arithmetic/SoftFloat.html) Release 3e, a C library and not an FPU | | | no proof yet, planned | the [Sail model](https://github.com/riscv/sail-riscv) calls this release for its floating-point arithmetic; [Spike](https://github.com/riscv-software-src/riscv-isa-sim) has its own copy of SoftFloat |

<sup>1</sup> Looked up in the repositories of these projects on 2026-12-31; the list is not complete. A proof here is only about the version that it names and the unit alone. It says nothing about a modified copy or another version,
and CVA6 uses CVFPU with pipeline registers, which the proof does not cover.

**Author.** An AI (Claude) wrote these proofs under the direction of a human. No outside expert has reviewed them yet.

## Why the reference is not Sail

The Sail RISC-V model has no definition of floating-point arithmetic. It says how an instruction reads its operands and writes its result, and leaves the arithmetic to a C library,
Berkeley SoftFloat. In sail-riscv 0.17.1:

- `fmadd.s` calls the function `riscv_f32MulAdd`, which is declared as external. `f16` and `f64` are the same.
- In the export to Lean this function is an `axiom`, which means that nothing is known about it, or a "TODO" that stops the program. In the export to Lem it is `fail`.

So there is nothing in Sail to compare an FPU with. The reference here is a definition in the theorem prover [ACL2](https://www.cs.utexas.edu/~moore/acl2/): `rv-fma` in
[acl2/rvfp.lisp](acl2/rvfp.lisp). It calculates the exact result as a fraction and rounds it once. Rounding comes from the floating-point library of David Russinoff, which is part of ACL2 and has been used to
verify commercial processors.

**That library does not have the RISC-V rules for NaNs, NaN boxing and flags.** They are written in `rvfp.lisp`, by the same AI as the proof, so read this file. It is short.

## How a proof works

This section is about the fused multiply-add. [Simpler operations](cvfpu/acl2/README.md) need only the program ACL2, which reads the RTL itself.

![Four proofs: the core against Sail, the FPU in the pipeline against the FPU alone, the FPU against an integer specification, and that specification against IEEE 754](../figures/floating-point.svg)

This directory has the two boxes at the right. The other two belong to a proof of a core that contains the FPU, and no finished proof of this kind is here yet.
The [interim result for Wally rv64gc](../cores/cvw-rv64gc-interim-2026-12-28/README.md) has all four for Wally's own FPU. Its `formal/fp` is where the specification, the lemmas and the ACL2 books here started.

1. **FPU = specification** (`check.sh`). [spec/fma_spec.sv](spec/fma_spec.sv) describes the operation with whole numbers only, in about 150 lines of SystemVerilog. Solvers prove that the FPU gives the same bits.
2. **Specification = IEEE** (`acl2/check.sh`). ACL2 proves that this file gives what `rv-fma` gives: the theorems `fma-link-h`, `fma-link-s` and `fma-link-d`. `add-link-h`, `mul-link-h` and so on say the same of add and multiply, which are fused multiply-adds with a constant. This is needed once, and not again for another FPU.

You do not have to trust `fma_spec.sv`: if it were wrong, one of the two proofs would fail. It is the only file that both sides read.

Solvers are bad at multiplication. So the proof is about a copy of the RTL in which one line is changed: the product of the significands is an input. The core file (`cvfpu/cvfpu_core.sv`) proves the
operation for every product that has a few properties of real products. The top file (`cvfpu/cvfpu_top.sv`) contains the unmodified RTL with its own multiplier, and proves that it has these
properties, and that the original and the copy give the same result. So **the theorem is about the unmodified RTL**, and nobody has to trust the changed line.

The operands are split into zones, such as "the product is far below the addend". Each zone is one part of the run, and the step `core zones` proves that together they are all operands.

## Why believe a pass

From the strongest reason to the weakest:

1. **It is about all operands.** The solvers look for any input at which the RTL and the specification differ in any bit, and show that there is none. Simulation cannot do that.
2. **The theorem is short.** The top file of each FPU has about 40 lines: the unmodified RTL, the claims `thm_result` and `thm_flags`, and what is assumed. Read it, and you know what was proved.
3. **Nearly every step has a certificate**, which a verified program checks. The solvers do not have to be right.
4. **An audit checks that the steps add up to the theorem**: that no step is missing or rests on itself, that the cases are all cases, that a lemma is proved for the parameters with which it is used,
   and that the theorem assumes only what `design.py` lists. `test-audit.py` breaks the proof in each of these ways, and the audit has to object.
5. **Planted bugs** only show that the proof is connected to the RTL and the specification. They are samples, and cannot show that it covers everything.

None of this finds a mistake in the definition `rv-fma` itself. For that, read it, or compare the FPU with an independent reference, for example by simulation with Berkeley TestFloat. Such a comparison is not part of this repository.

## Files

| | |
|---|---|
| `check.sh`, `prove.py` | the complete check of an FPU, and one part of it |
| `spec/fma_spec.sv` | the integer specification |
| `lemmas/` | facts about shifts, sums, rounding and products, with the list of steps that prove them. They do not depend on an FPU |
| `cvfpu/`, `hardfloat/` | for each FPU: README, the core and top files, the list of steps, the list of planted bugs |
| `acl2/` | the IEEE 754 rules and the link of the specification to them |
| `acl2/check-fpu.py`, `cvfpu/acl2/` | the operations that ACL2 proves directly from the RTL |
| `planted-bugs.py` | puts errors into the RTL and the specification, and sees whether the proof notices |
| `test-audit.py` | breaks the proof itself, for example with a step that rests on itself, and sees whether the audit in `prove.py` notices |

## Running it

`../install-tools.sh` installs the solvers, as for the proofs of cores.

```bash
export PATH=~/riscv-sail-tools/bin:$PATH
cd fp
./fetch-rtl.sh cvfpu                              # the unmodified RTL
FORMATS=h ./check.sh cvfpu ~/cvfpu-try 2          # a first try, in half precision: 51 min of CPU time
BUGS=1 ./check.sh cvfpu ~/cvfpu-out 4             # everything: 2 h 45 min, of which the planted bugs 1 h 42 min
```

The link to IEEE 754 needs ACL2, which only this step uses:

```bash
acl2/install.sh ~/riscv-sail-tools 4              # once, 1 h 21 min; 2.1 GB of disk
acl2/check.sh ~/riscv-sail-tools ~/link-out 4     # 52 min, and a process of 17.7 GB
```

Both scripts end with `ALL STEPS PASSED` only if every step passed. The complete result needs both, for the same specification: compare the SHA-256 of `fma_spec.sv` that both print. The main README explains `PASS`, `CHECKED` and `SOURCE`.
Here `EMPTY` can also appear: no operands of this zone reach the claim of a step, so the step says nothing there. The check accepts this only in the core file, and only if zone 0 reaches the claim.
A step can hold several claims whose names start alike, and it is enough that one of them is reached.

## Using it in the proof of a core

The theorem is about the FPU alone. To use it for a core, its proof has to show for the RTL of that core:

1. The FPU is the same source at the same commit, with the parameters that the README of the FPU lists.
2. The operands, the operation and the rounding mode reach the FPU as the instruction says. A dynamic rounding mode is read from `frm`, and a reserved one traps.
3. The pipeline registers inside the FPU, stalls, flushes and other instructions do not change a result, and it goes back to the right instruction.
4. The result is written, NaN-boxed, and the flags are added to `fflags`.

Then the FPU can be replaced by any value in that proof, with this theorem saying which value it is.

## Another FPU

The lemmas, the specification and the link stay. New are a core file with the claims that relate the signals of the FPU to the specification, a top file, a `design.py` and a list of steps.
The two proofs here are examples of a design that works on IEEE numbers (CVFPU) and of one that converts them to another format first (HardFloat).

## What you have to trust

- **The definition** in `acl2/rvfp.lisp`, and Russinoff's library.
- **The join of the two proofs.** The theorems in ACL2 take the product of the significands as an input `p`, with the condition that it is the product, and a rounding mode of at most 4. The top file of each FPU
  gives the specification that product, and for add and multiply of CVFPU also the constants 1, +0 and -0, which `acl2/addmul.lisp` states again. No tool sees both halves at once.
- **Two readers of SystemVerilog.** Yosys with yosys-slang reads the RTL and the specification for the solvers. ACL2 has its own reader (VL and SV) and reads only the specification. A different meaning of the
  specification in the two would go unnoticed.
- **Yosys** for the translation to the solvers, and `prove.py` for the last step to the format of the SAT solver. A certificate is only about the result of that. Neither is verified.
- **The checkers.** `cake_lpr` is verified. ACL2 checks the proofs of its SAT solver itself. Some of ACL2's own books that are used here rest on trust tags, as is usual for its hardware library.
- **`prove.py`**, which decides which claim may use which other claim, and its audit.
- **Some facts about products** have no certificate: 5 claims for CVFPU and 13 for HardFloat, in each format. Two different solvers have to agree on each.
