# Add, multiply and fused multiply-add of CVFPU give the IEEE 754 results

**Result.** Proved for all operands and all five rounding modes, in half, single and double precision. No error was found in the RTL. All 16 planted bugs were caught.

- **RTL.** `fpnew_fma` of [CVFPU](https://github.com/openhwgroup/cvfpu) (also called FPnew), unchanged, with its own multiplier.
- **Configuration.** `NumPipeRegs = 0`, `FpFormat` = half, single and double.
- **Other operations.** Compare, minimum, maximum, sign injection and classify have [a proof of their own](acl2/README.md).
- **Limits.** Only the operations of `fpnew_fma`, in the unit alone and without pipeline registers. "What is not covered" has the list.
- **Author.** An AI (Claude) wrote this proof under the direction of a human. No outside expert has reviewed it yet.

## What was compared

| | RTL | A library that it uses | IEEE 754 rules |
|---|---|---|---|
| Repository | [openhwgroup/cvfpu](https://github.com/openhwgroup/cvfpu) | [pulp-platform/common_cells](https://github.com/pulp-platform/common_cells) | [acl2/acl2](https://github.com/acl2/acl2), `books/rtl/rel11`, with `fp/acl2/rvfp.lisp` of this repository |
| Branch | `master` | `master` | `master` |
| Tag | none | `v1.21.0` | `8.7` |
| Commit | `355c388ed0899643d41194aed22d3bd2c09e84b3` | `6aeee85d0a34fedc06c14f04fd6363c9f7b4eeea` | `bc6f4f49e81a0711214a8d91f0d06e0e084d2204` |
| Date of the commit | 2026-07-24 | 2021-01-28 | 2026-03-23 |
| Used | `fpnew_pkg`, `fpnew_classifier`, `fpnew_rounding`, `fpnew_fma` | `lzc`, `cf_math_pkg`, `registers.svh`: the version that CVFPU names as its submodule | the library, unchanged |

The tools, from the log of the run:

| Tool | Version |
|---|---|
| `yosys` | Yosys 0.71+34 (git sha1 e419c4eef, Release, Clang /usr/bin/clang++ 21.1.8); sv-elab revision fc131711d4e88035f5af0a28fa25b6c7fae2380e; slang revision 12.1.0+42710c788 |
| `yosys-smtbmc` | part of Yosys |
| `bitwuzla` | 0.9.1 |
| `yices-smt2` | Yices 2.7.0 |
| `z3` | Z3 version 4.13.0 - 64 bit - build hashcode 3049f578a8f98a0b0992eca193afe57a73b30ca3 |
| `cvc5` | This is cvc5 version 1.0.1-dev.2.77d0bec48 [git 77d0bec48 on branch main with local modifications] |
| `cadical` | 2.1.3 |
| `cake_lpr` | commit 2f20b1486c7c22d9e78417c6e956004b3f0bf1f2, 2026-12-15 |
| `python3` | Python 3.9.25 |
| ACL2 | ACL2 Version 8.7, on SBCL 2.5.11.roswell-glibc2.31 |

## The statement

For all 64-bit values `A`, `B`, `C`, each of the formats half, single and double, each rounding mode RNE, RTZ, RDN, RUP and RMM, and each of these operations:

> `result_o` and `status_o` of `fpnew_fma` are the result and the five flags that `../acl2/rvfp.lisp` defines, which is the exact value, rounded once.

| Instruction | `op_i` | Value | Definition |
|---|---|---|---|
| `fmadd`, `fmsub`, `fnmsub`, `fnmadd` | `FMADD` or `FNMSUB` | ±A×B±C | `rv-fma` |
| `fadd`, `fsub` | `ADD` | B±C. CVFPU adds its operands 1 and 2, and A can be anything | `rv-add` |
| `fmul` | `MUL` | A×B, and C can be anything | `rv-mul` |

- `is_boxed_i` says for each operand whether its upper bits are all ones. An operand that is not boxed counts as the canonical NaN, as RISC-V asks for.
- `op_mod_i` negates the addend. It is 0 for `MUL`, for which CVFPU does not define it.
- Underflow is detected after rounding. NaN results are the canonical NaN. Infinity times zero raises the invalid flag also if the addend is a quiet NaN.

### Add and multiply

CVFPU calculates B±C as 1×B±C, and A×B as A×B−0, or A×B+0 if the mode rounds down. So there is no second proof for them, but two small additions to the first one:

1. `cvfpu_top.sv` gives the specification the constant 1 or 0 in place of the operand that is not used. The step `q_op` proves that the RTL then works on the same operands.
2. `../acl2/addmul.lisp` proves that `rv-add` and `rv-mul` are `rv-fma` with these constants, with the right sign of a zero result and the right flags. `add-link-d`, `mul-link-d` and those of the other formats put the two together.

## Assumptions

There is one: `top_mode`, that the rounding mode is one of the five. The others are reserved, and `frm` or the instruction then traps before the FPU is used.
`check.sh` prints the list from the design that the solvers read (`ASSUME`). Without pipeline registers no output depends on the clock, reset or handshake inputs, which are tied to constants.

## What is not covered

- `ADDS`, another operation code of CVFPU, which the unit treats like `ADD`.
- The pipeline registers (`NumPipeRegs` above 0), the handshake, `flush_i`, tags, and `fpnew_top` with its arbitration. A core that contains CVFPU usually has pipeline registers.
- `fpnew_fma_multi`, which is another module, and vectors.
- The other operations: conversions, division, square root. Those of `fpnew_noncomp` are in [acl2/README.md](acl2/README.md).
- The formats of `fpnew_pkg` that RISC-V does not have, or that are alternative ones.
- The "round to odd" mode of CVFPU, which RISC-V does not have.
- Synthesis and timing.

## The run

One complete run with 4 jobs at low priority, on a busy server with x86-64 Linux, started on 2026-12-31:

| Format | Zone | Steps proved | Steps taken from another part | Time | CPU time | Largest process |
|---|---|---|---|---|---|---|
| half | 0 | 220 | 0 | 721 s | 2,049 s | 4.2 GB |
| half | 1 | 94 | 125 | 154 s | 399 s | 2.0 GB |
| half | 2 | 85 | 125 | 104 s | 264 s | 1.1 GB |
| single | 0 | 176 | 70 | 576 s | 1,608 s | 4.2 GB |
| single | 1 | 94 | 151 | 177 s | 463 s | 3.1 GB |
| single | 2 | 85 | 151 | 137 s | 354 s | 2.7 GB |
| double | 0 | 234 | 70 | 1,693 s | 4,820 s | 4.2 GB |
| double | 1 | 94 | 209 | 262 s | 706 s | 4.2 GB |
| double | 2 | 85 | 209 | 187 s | 496 s | 4.2 GB |
| all | | 1,167 | | 1 h 07 min | 3.1 h | 4.2 GB |

- **1,152 steps have a certificate**: CaDiCaL solved them, and the verified checker `cake_lpr` accepted its proof.
- **15 steps have none.** Two different solvers gave the same answer. The 5 claims are facts about products in [../lemmas/products.sv](../lemmas/products.sv).
- A lemma that is the same in two parts is proved once.
- After this run an independent review by another AI agent led to a stricter audit in `prove.py`. All parts were then checked again with it and passed: the results of the shared lemmas were taken from this run, and the other steps were solved again. The times are those of the first run, and the planted bugs were not repeated.
- The link of the specification to IEEE 754 is a separate run: 1 h 35 min, 56 min of CPU time, largest process 17.5 GB.

## Planted bugs

Errors were put into the RTL and the specification on purpose, one at a time, in half precision. A bug counts as caught only if a solver gives a counterexample.
The control is the same search with the unchanged files, which passes. [planted-bugs.txt](planted-bugs.txt) lists them.
The counterexample can be to a claim in the middle of the proof, and need not be to the theorem. There is no test with past bugs from the history of the FPU, and none for the link in ACL2.
The search covers zones 0 and 1. Zone 2, a product far below an addend of zero, has no planted bug.

**All 16 were caught**: 11 in the RTL, one of them in the multiplier, and 5 in the specification. They took 1 h 27 min of the run. Bugs from the history of the FPU were not tried.
