# The fused multiply-add of HardFloat gives the IEEE 754 result

**Result.** Proved for all operands and all five rounding modes, in half, single and double precision. No error was found in the RTL. All 19 planted bugs were caught.

- **RTL.** `mulAddRecFN` of [Berkeley HardFloat](https://www.jhauser.us/arithmetic/HardFloat.html) Release 1, the Verilog version, unchanged, with its own multiplier, and with its converters `fNToRecFN` before and `recFNToFN` after it.
- **Configuration.** The RISC-V variant of `HardFloat_specialize`, `control` = 1 (tininess after rounding), and the widths of half, single and double.
- **Limits.** Only the four fused operations. "What is not covered" has the list.
- **Author.** An AI (Claude) wrote this proof under the direction of a human. No outside expert has reviewed it yet.

## What was compared

| | RTL | IEEE 754 rules |
|---|---|---|
| Source | [HardFloat-1.zip](https://www.jhauser.us/arithmetic/HardFloat-1.zip), Release 1 | [acl2/acl2](https://github.com/acl2/acl2), `books/rtl/rel11`, with `fp/acl2/rvfp.lisp` of this repository |
| Branch, tag | none: it is published as an archive | `master`, `8.7` |
| Commit | none; SHA-256 of the archive `6b3757c9fbfa2230c6a2b84605e39372cb589dd7500e979c4f0b8ecc8a03b14b` | `bc6f4f49e81a0711214a8d91f0d06e0e084d2204` |
| Date | 2019-07-29, the newest file in the archive | 2026-03-23 |

The HardFloat that Rocket and BOOM use is written in Chisel. It is another source, and this proof says nothing about it.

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

For all operands `A`, `B`, `C` that are boxed correctly (see "Assumptions"), each of the formats half, single and double, each rounding mode RNE, RTZ, RDN, RUP and RMM, and each of `fmadd`, `fmsub`, `fnmsub` and `fnmadd`:

> The operands, converted by `fNToRecFN`, go through `mulAddRecFN`, and `recFNToFN` converts the result back. This and `exceptionFlags` are the result and the five flags that `rv-fma` in
> `../acl2/rvfp.lisp` defines, which is the exact ±A×B±C, rounded once.

- Underflow is detected after rounding. NaN results are the canonical NaN. Infinity times zero raises the invalid flag also if the addend is a quiet NaN.
- The result between two units can stay in the recoded format of HardFloat. This proof is only about the way from the standard format and back.

## Assumptions

- `top_mode`: the rounding mode is one of the five. The others are reserved, and `frm` or the instruction then traps before the FPU is used.
- `top_box`, for half and single: the upper bits of the operands are all ones. HardFloat knows nothing of NaN boxing, so the design around it has to replace an operand that is not boxed by a NaN.

`check.sh` prints the list from the design that the solvers read (`ASSUME`).

## What is not covered

- `addRecFN` and `mulRecFN`, which are other modules, and division, square root, comparisons and conversions.
- Operands in the recoded format that do not come from `fNToRecFN`.
- `round_odd`, tininess before rounding, and the variants for other architectures.
- Pipeline registers. The module has none.
- Synthesis and timing.

## The run

One complete run with 4 jobs at low priority, on a busy server with x86-64 Linux, started on 2026-12-31:

| Format | Zone | Steps proved | Steps taken from another part | Time | CPU time | Largest process |
|---|---|---|---|---|---|---|
| half | 0 | 260 | 0 | 897 s | 2,536 s | 4.2 GB |
| half | 1 | 98 | 153 | 204 s | 550 s | 3.2 GB |
| single | 0 | 229 | 70 | 740 s | 2,086 s | 4.2 GB |
| single | 1 | 98 | 192 | 210 s | 558 s | 3.8 GB |
| double | 0 | 315 | 70 | 2,083 s | 5,986 s | 4.2 GB |
| double | 1 | 97 | 279 | 327 s | 878 s | 4.2 GB |
| all | | 1,097 | | 1 h 14 min | 3.5 h | 4.2 GB |

- **1,046 steps have a certificate**: CaDiCaL solved them, and the verified checker `cake_lpr` accepted its proof.
- **51 steps have none.** Two different solvers gave the same answer. The 13 claims are facts about products and about the width and the normalization of HardFloat's multiplier, in [../lemmas/products.sv](../lemmas/products.sv) and [hardfloat_top.sv](hardfloat_top.sv).
- A lemma that is the same in two parts is proved once.
- After this run an independent review by another AI agent led to a stricter audit in `prove.py`. All parts were then checked again with it and passed: the results of the shared lemmas were taken from this run, and the other steps were solved again. The times are those of the first run, and the planted bugs were not repeated.
- The link of the specification to IEEE 754 is a separate run: 1 h 35 min, 56 min of CPU time, largest process 17.5 GB.

## Planted bugs

Errors were put into the RTL and the specification on purpose, one at a time, in half precision. A bug counts as caught only if a solver gives a counterexample.
The control is the same search with the unchanged files, which passes. [planted-bugs.txt](planted-bugs.txt) lists them.
The counterexample can be to a claim in the middle of the proof, and need not be to the theorem. There is no test with past bugs from the history of the FPU, and none for the link in ACL2.

**All 19 were caught**: 14 in the RTL, one of them in the multiplier, and 5 in the specification. They took 2 h 36 min of the run. Bugs from the history of the FPU were not tried.
