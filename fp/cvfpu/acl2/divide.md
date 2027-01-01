# The division of CVFPU

**Result.** Proved for all operands and all five rounding modes, in half, single and double precision: the quotient, the five flags, and when the result appears. No error was found in the RTL.

- **RTL.** `fpnew_divsqrt_th_64_multi` of [CVFPU](https://github.com/openhwgroup/cvfpu) and the 12 modules below it. They are the divide and square root unit `ct_vfdsu` of T-Head's OpenC910, which CVFPU brings along. All are from the same commit as [the fused multiply-add](../README.md#what-was-compared), which also lists ACL2. Nothing was changed.
- **Configuration.** `NumPipeRegs = 0`, and `FpFmtConfig` = half, single and double. This is the unit for `DivSqrtSel = THMULTI`.
- **Author.** An AI (Claude) wrote this proof under the direction of a human. No outside expert has reviewed it yet.

## The statement

The unit is reset, and is given two operands, a format and a rounding mode for one cycle. In all later cycles these inputs have an unknown value. Then

> there is one cycle in which the first result appears, 6 to 19 cycles after the operands, and its 64-bit value and five flags are those of `rv-div`: the exact quotient, rounded once.

There is one theorem for each format, at the end of [div.lisp](div/div.lisp). `rv-div` in [rvdiv.lisp](div/rvdiv.lisp) is the definition from the proof of the divider of CORE-V Wally, and it uses the rounding of `rvfp.lisp`.

| Format | Digits are calculated in at most | Result after at most |
|---|---|---|
| half | 4 rounds | 9 cycles |
| single | 7 rounds | 12 cycles |
| double | 14 rounds | 19 cycles |

- A division ends earlier if the remainder becomes zero. It takes 6 cycles if an operand is zero, infinite or a NaN, or if the quotient is far too large or too small for the format.
- An operand in half or single precision that is not NaN-boxed counts as the canonical NaN. The result is NaN-boxed.

## How it works

The unit calculates four bits of the quotient in each round. It picks a digit from −9 to 9 out of a table, and keeps two versions of the quotient, so that it can take back one unit at the end.

1. **The table**, [table16.lisp](div/table16.lisp) and [digit16.lisp](div/digit16.lisp): whatever the divisor and the remainder are, the digit keeps the remainder within 0.6 of the divisor.
2. **One round**, [r16.lisp](div/r16.lisp): a rule connects the operands, the quotient so far and the remainder. If it holds before a round, it holds after it. This is calculation with integers.
3. **The RTL of a round**, [round-rtl.lisp](div/round-rtl.lisp) and [rounds-a.lisp](div/rounds-a.lisp): each of the 14 rounds in the run of the unit does step 2, for any contents of the registers that fit the rule. A SAT solver proves this, and its proofs are checked.
4. **The start**, [start.lisp](div/start.lisp): the prepared operands fit the rule, also if they are subnormal.
5. **The end**, [post-h.lisp](div/post-h.lisp) and the other three: for each round that can be the last, the unit rounds the registers as the specification says. A SAT solver proves this too.
6. **The mathematics of the quotient**, [quot16.lisp](div/quot16.lisp) and [join16.lisp](div/join16.lisp): see below.
7. **The chain**, [chain.lisp](div/chain.lisp) and [div.lisp](div/div.lisp): these steps, one after the other, are the whole division.

No SAT problem contains more than one round, and none contains a multiplication of two operands. That is why double precision is possible.

## What the rounding relies on

The rounding logic is not right for every value of its registers. It is right because a quotient of two numbers of *p* bits has three properties, which step 6 proves:

- It is at most 2 − 2<sup>1−p</sup>, so rounding up never reaches 2.
- If it is not exactly 1, it differs from 1 by more than 2<sup>−p</sup>.
- If it is exact, it has at most *p* bits. So a normal result is never halfway between two numbers.

Somebody who uses this rounding logic for something else, or changes the number of rounds, has to check them again.

`ct_vfdsu_round.v` has one line that looks like a slip: `ex3_half_eq`, which finds the halfway case of half precision, uses the lowest bits of single precision (`ex3_qt_sing_lo4_not0` and `ex3_qt_sing_lo3_not0`). The results are right all the same: the theorem for half precision is about the source with this line.

## Assumptions

- The unit has been reset, and this is its first operation.
- The operands, the format and the rounding mode are given for one cycle, and `rm` is one of the five modes of RISC-V.
- `out_ready_i` is 1 and `flush_i` is 0 all the time.
- The clock gates of the unit are always on. CVFPU replaces the cell `gated_clk_cell` with one that passes the clock on.

[div-example.lisp](div/div-example.lisp) shows that the assumptions can be met. It proves that 1/3 in double precision meets them, and what the result is.

## What is not covered

- **The square root.** It uses the same unit, and its proof is not done yet.
- A second operation after the first one, a stall with `out_ready_i` = 0, and `flush_i`.
- Other values of `FpFmtConfig`. CVA6 uses this unit without half precision.
- The two other dividers of CVFPU, for `DivSqrtSel = PULP` and `TH32`.
- `FP16ALT`, formats of 8 bits, vectors, pipeline registers, tags, and `fpnew_top` itself.
- That a core gives the unit the right operands.

## Running it

The tools are installed as for the [simple operations](README.md#running-it).

```bash
acl2/check-fpu.py cvfpu div ~/riscv-sail-tools ~/div-try 4        # time not measured yet
BUGS=1 acl2/check-fpu.py cvfpu div ~/riscv-sail-tools ~/div-out 4 # with the planted bugs: time not measured yet
```

## Planted bugs

15 errors were put into the RTL, one at a time; [div-bugs.txt](div/div-bugs.txt) lists them. One of them, `box_top`, is in `div_top.sv`, which was written for the proof and gives the unit its inputs.
A bug counts as caught only if ACL2 finds values for which a theorem is false, and confirms them by running the changed RTL. They can be contents of the registers in the middle of a division. The control is a copy without a change, which passes the same way.

The complete run with the planted bugs is not finished yet.

## What you have to trust

It is the same as for the [conversions](conversions.md#review), with `rvdiv.lisp` and `div_top.sv` in addition: the rules in these two files, ACL2 with its reader of SystemVerilog, the trust tags of its books, and `check-fpu.py`.
