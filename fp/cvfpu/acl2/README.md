# Compare, minimum, maximum, sign injection and classify of CVFPU

**Result.** Proved for all operands, in half, single and double precision. No error was found in the RTL. All 17 planted bugs were caught.

- **RTL.** `fpnew_noncomp` of [CVFPU](https://github.com/openhwgroup/cvfpu) with its `fpnew_classifier`, unchanged, from the same commit as [the fused multiply-add](../README.md#what-was-compared), which also lists ACL2.
- **Configuration.** `NumPipeRegs = 0`, `FpFormat` = half, single and double.
- **Instructions.** For each format: `feq`, `flt`, `fle`, `fmin`, `fmax`, `fsgnj`, `fsgnjn`, `fsgnjx` and `fclass`.
- **Author.** An AI (Claude) wrote this proof under the direction of a human. No outside expert has reviewed it yet.

## The statement

For all contents `a` and `b` of two 64-bit floating-point registers, and each of these instructions:

> The 64-bit result and the five flags are those that `rvfp.lisp` defines: `rv-feq`, `rv-flt`, `rv-minmax`, `rv-sgnj` and `rv-class`.

- There is one theorem for each instruction and format, 27 in all, in [noncomp.lisp](noncomp.lisp).
- An operand in half or single precision that is not NaN-boxed counts as the canonical NaN. A floating-point result is NaN-boxed, and an integer result has zeros above it.
- The order of numbers is the order of the fractions that they stand for. `order.lisp` proves that comparing the bits gives the same.

## How it works

This proof is simpler than that of the fused multiply-add. There is no multiplication, so **ACL2 does all of it**: it reads the unmodified RTL with its own reader for SystemVerilog, and proves that it gives what the rules say.
There is no integer specification, no list of steps, and no second tool whose result has to be joined by hand. A SAT solver helps, and ACL2 checks its proof.

[noncomp_top.sv](noncomp_top.sv) is the only RTL that was written for the proof. It makes `is_boxed_i` from the upper bits of the operands and extends the result to 64 bits, as `fpnew_top` and `fpnew_opgroup_fmt_slice` do. The theorems include this file, so please read it.

## Assumptions

None about the operands. The operation and the `rm` field are those of the instruction: CVFPU uses the same numbers as RISC-V for `rm`, and `op_mod_i` is 0.

One check that is only for simulation (`$fatal` in `fpnew_pkg.sv`) is left out, [as for the conversions](conversions.md#assumptions).

## What is not covered

- `fmv` between the registers, for which CVFPU also uses the sign injection, and the inverted comparisons (`op_mod_i` = 1), which RISC-V does not have.
- The instructions of Zfa, such as `fminm` and `fleq`. This module does not have them.
- The pipeline registers (`NumPipeRegs` above 0), the handshake, `flush_i`, tags, vectors, and `fpnew_top` itself.
- That a core gives the unit the right operands.

## Running it

```bash
export PATH=~/riscv-sail-tools/bin:$PATH
cd fp
./fetch-rtl.sh cvfpu
acl2/install.sh ~/riscv-sail-tools 4                                      # once, if the link to IEEE 754 was not checked before
acl2/check-fpu.py cvfpu noncomp ~/riscv-sail-tools ~/noncomp-try 4        # 4 min
BUGS=1 acl2/check-fpu.py cvfpu noncomp ~/riscv-sail-tools ~/noncomp-out 4 # with the planted bugs: 29 min, 48 min of CPU time, largest process 3.4 GB
```

## Planted bugs

Errors were put into the RTL (14) and into the rules in `rvfp.lisp` (3), one at a time; [noncomp-bugs.txt](noncomp-bugs.txt) lists them.
A bug counts as caught only if ACL2 finds operands for which a theorem is false, and confirms them by running the changed RTL.
The control is a copy without a change, which passes the same way.

**All 17 were caught.** One of them, `only_double`, is an error in double precision alone: the theorems for half and single precision pass with it, and one for double fails.
No past bug of CVFPU was tried.

What you have to trust is in [fp/README.md](../../README.md#what-you-have-to-trust). For this proof it is less: the rules in `rvfp.lisp`, ACL2 with its reader of SystemVerilog, the trust tags of its books, `noncomp_top.sv`, and `check-fpu.py`, which empties a region of `fpnew_pkg.sv` that is not for synthesis.

Another AI agent, which had not seen the work on this proof, reviewed it on 2027-01-01 and found nothing wrong in it.
