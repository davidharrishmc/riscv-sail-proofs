# The conversions of CVFPU

**Result.** Proved for all operands and all five rounding modes, in half, single and double precision, with 32-bit and 64-bit integers. No error was found in the RTL. All 21 planted bugs were caught.

- **RTL.** `fpnew_cast_multi` of [CVFPU](https://github.com/openhwgroup/cvfpu) with its `fpnew_classifier`, `fpnew_rounding` and `lzc`, from the same commit as [the fused multiply-add](../README.md#what-was-compared), which also lists ACL2. Nothing that is synthesized was changed; see [Assumptions](#assumptions).
- **Configuration.** `NumPipeRegs = 0`, `IntFmtConfig` = 32 and 64 bits, and `FpFmtConfig` either half, single and double, or only single and double, as in CVA6.
- **Author.** An AI (Claude) wrote this proof under the direction of a human. No outside expert has reviewed it yet.

## The statement

For all contents `a` of a 64-bit register and each of these 30 instructions:

> The 64-bit result and the five flags are those that `rvfp.lisp` defines: the exact value, rounded once.

| Instructions | Number | Definition |
|---|---|---|
| `fcvt.s.h`, `fcvt.d.h`, `fcvt.d.s`, `fcvt.h.s`, `fcvt.h.d`, `fcvt.s.d` | 6 | `rv-cvt-ff` |
| `fcvt.{h,s,d}.{w,wu,l,lu}`, from an integer | 12 | `rv-cvt-if` |
| `fcvt.{w,wu,l,lu}.{h,s,d}`, to an integer | 12 | `rv-cvt-fi` |

- There is one theorem for each instruction, in [conv.lisp](conv.lisp), for the unit with half precision. [conv-more.lisp](conv-more.lisp) has 72 more: the 18 instructions without half precision in the smaller unit, and the other values of an unused input, see below.
- Each instruction leaves one format input of the unit without a use, for example the floating-point source format of `fcvt.d.w`. In the larger unit the theorems cover every value of it that the configuration has: three formats, or two sizes of an integer.
- An operand in half or single precision that is not NaN-boxed counts as the canonical NaN. A floating-point result is NaN-boxed. A 32-bit integer result is sign-extended, also that of `fcvt.wu`.
- A NaN, an infinity or a number outside the range of the integer gives the largest or smallest integer and the invalid flag, as RISC-V asks. For an unsigned integer the smallest is 0.

## How it works

ACL2 does all of it, as for the [simple operations](README.md#how-it-works). The rules speak of exact fractions, which a SAT solver cannot use.
So `arith.lisp` and `karith.lisp` first prove once, for all operands, that integer calculations give the same result and flags. Then ACL2 compares the RTL with these integer calculations.

The operation and the formats are constants when ACL2 makes a function out of the RTL, so there is one function for each instruction. With the format as an input signal, `2**exp_bits(dst_fmt)` in the RTL became too large, and the first theorem ran out of memory for its stack after almost two hours. With constants it takes seconds.

[conv_top.sv](conv_top.sv) is the only RTL that was written for the proof. It makes `is_boxed_i` from the upper bits of the operand, as `fpnew_top` does, and fills the upper bits of a narrow result with `extension_bit_o`, as `fpnew_opgroup_multifmt_slice` does. The theorems include this file, so please read it.

## Assumptions

- None about the operands. `rm` is one of the five modes of RISC-V, and `op_mod_i` is 1 for an unsigned integer.
- The reader of ACL2 does not know `$fatal`. In the files that this proof reads it is only between the comments `pragma translate_off` and `pragma translate_on`, which tell a synthesis tool to skip the text. `check-fpu.py` empties these regions in its own copy, and prints the files: `fpnew_pkg.sv`, `cf_math_pkg.sv` and `lzc.sv`, with one region each.

## What is not covered

- Other values of `FpFmtConfig` and `IntFmtConfig`, such as a unit with single precision only, whose signals are narrower.
- In the smaller unit, an unused format input that differs from the one in use.
- Formats of 8 bits and `FP16ALT`, integers of 8 and 16 bits, and the vector conversions.
- `fcvtmod.w.d`, `fround` and `froundnx` of Zfa. This module does not have them.
- The pipeline registers (`NumPipeRegs` above 0), the handshake, `flush_i`, tags, and `fpnew_top` itself.
- That a core gives the unit the right operands.

## Running it

The tools are installed as for the [simple operations](README.md#running-it).

```bash
acl2/check-fpu.py cvfpu conv ~/riscv-sail-tools ~/conv-try 4        # 10 min
BUGS=1 acl2/check-fpu.py cvfpu conv ~/riscv-sail-tools ~/conv-out 4 # with the planted bugs: 35 min, 50 min of CPU time, largest process 3.4 GB
```

## Planted bugs

21 errors were put into the RTL, one at a time; [conv-bugs.txt](conv-bugs.txt) lists them. One of them, `box_top`, is in `conv_top.sv`. They are tried with the 30 theorems of `conv.lisp`.
A bug counts as caught only if ACL2 finds operands for which a theorem is false, and confirms them by running the changed RTL. The control is a copy without a change, which passes the same way.

**All 21 were caught.** One of them, `one_integer`, is wrong only if the leading one of the operand is in the last place.

In a first try, three other changes were not caught, and the theorems passed with them. None of the three has an effect, so they were replaced:

- Two removed a test for NaN boxing that is there twice: the classifier already makes an operand that is not boxed a NaN.
- One removed the lowest sticky bit. The operand is at least 65 places above it, and a conversion to floating point shifts by at most 54.

No past bug of CVFPU was tried. An error in the rules for conversions in `rvfp.lisp` was not planted either.

## Review

Another AI agent, which had not seen the work on this proof, reviewed the first version on 2027-01-01. It found no theorem that is false or empty. It found three gaps in what was claimed, and this version closes them: the input formats that an instruction does not use,
the unit without half precision, and `extension_bit_o`. It also compared CVFPU without its divider in simulation with Berkeley SoftFloat 3e, and with a model of its own for minimum, maximum, sign injection and classify, on 600 million sets of operands, without a difference. That simulation is not part of this repository.

What you have to trust is in [fp/README.md](../../README.md#what-you-have-to-trust). For this proof it is the rules in `rvfp.lisp`, ACL2 with its reader of SystemVerilog, the trust tags of its books, `conv_top.sv`, and `check-fpu.py`, which empties the regions named above.
