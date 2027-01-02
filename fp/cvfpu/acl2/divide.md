# The division of CVFPU

**Result.** Proved for all operands and all five rounding modes, in half, single and double precision: the quotient, the five flags, and that the result appears within 6 to 19 cycles. No error was found in the RTL in this configuration. CVFPU without double precision has [a known error](#a-known-error-in-a-configuration-that-is-not-covered) in this version. All 15 planted bugs were caught.

- **RTL.** `fpnew_divsqrt_th_64_multi` of [CVFPU](https://github.com/openhwgroup/cvfpu) and the 12 modules below it. They are the divide and square root unit `ct_vfdsu` of T-Head's OpenC910, which CVFPU brings along. All are from the same commit as [the fused multiply-add](../README.md#what-was-compared), which also lists ACL2. Nothing that is synthesized was changed: as for the [conversions](conversions.md#assumptions), `check-fpu.py` empties one region of `fpnew_pkg.sv` that is marked as not for synthesis.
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

- The theorems give the latest cycle, not the exact one. The lemmas say more: a division ends earlier if the remainder becomes zero, and it takes 6 cycles if an operand is zero, infinite or a NaN (`special.lisp`), or if the quotient is far too large or too small for the format (`def-finish` in `div.lisp`).
- An operand in half or single precision that is not NaN-boxed counts as the canonical NaN. The result is NaN-boxed.

## How it works

The unit calculates four bits of the quotient in each round. It picks a digit from −9 to 9 out of a table, and keeps two versions of the quotient, one of them a unit smaller, so that it can append a negative digit without a long subtraction. If the last remainder is negative, the quotient is one unit too large, and the rounding takes that into account.

1. **The table**, [table16.lisp](div/table16.lisp) and [digit16.lisp](div/digit16.lisp): whatever the divisor and the remainder are, the digit keeps the remainder within 0.6 of the divisor.
2. **One round**, [r16.lisp](div/r16.lisp): a rule connects the operands, the quotient so far and the remainder. If it holds before a round, it holds after it. This is calculation with integers.
3. **The RTL of a round**, [round-rtl.lisp](div/round-rtl.lisp) and [rounds-a.lisp](div/rounds-a.lisp): each of the 14 rounds in the run of the unit does step 2, for any contents of the registers that fit the rule. A SAT solver proves this, and its proofs are checked.
4. **The start**, [start.lisp](div/start.lisp): the prepared operands fit the rule, also if they are subnormal.
5. **The end**, [post-h.lisp](div/post-h.lisp) and the other three: for each round that can be the last, the unit rounds the registers as the specification says. A SAT solver proves this too.
6. **The mathematics of the quotient**, [quot16.lisp](div/quot16.lisp) and [join16.lisp](div/join16.lisp): see below.
7. **The chain**, [chain.lisp](div/chain.lisp) and [div.lisp](div/div.lisp): these steps, one after the other, are the whole division.

No SAT problem contains more than one round, and none contains a multiplication of two operands. That is why double precision is possible.

## What the rounding relies on

The rounding logic is not right for every value of its registers. It is right because the quotient of two significands of *p* bits, scaled to between 1 and 2, has three properties, which step 6 proves:

- It is at most 2 − 2<sup>1−p</sup>, so rounding up never reaches 2.
- If it is not exactly 1, it differs from 1 by more than 2<sup>−p</sup>.
- If it is exact, it has at most *p* bits. So a normal result is never halfway between two numbers.

Somebody who uses this rounding logic for something else, or changes the number of rounds, has to check them again.

`ct_vfdsu_round.v` has a line that looks like a slip: `ex3_half_eq`, which finds the halfway case of half precision, uses the lowest bits of single precision (`ex3_qt_sing_lo4_not0` and `ex3_qt_sing_lo3_not0`). The results are right all the same: the theorem for half precision is about the source with this line.

## Joints between the parts

| Joint | What links the two sides | Checked by |
|---|---|---|
| The rounds, cut apart, and the whole run | the same registers at the end of one round and the start of the next; the final theorems are about the run without cuts | ACL2 |
| The RTL of a round and the calculation with integers | `div-round-0` to `div-round-13` | SAT solver, with a checked proof |
| The last registers and the quotient | `regs-end` and `close-normal` | ACL2 |
| How many rounds a format has, in the proof (`last-of`) and in the RTL | `div-round-*`: round `last-of` is the last one | SAT solver, with a checked proof |
| The numbers for the operation, the format and the rounding mode, in the proof and in `fpnew_pkg` | `div_top.sv` passes the numbers to the RTL; with a wrong number for the operation, half or single precision, the theorems would be false | ACL2. The number 1 for double precision: reader only, because the unit takes an unknown format for double. That `rv-mode` gives each number the meaning that RISC-V gives it: reader only. A mistake there could hide an error of the RTL in the same two modes |
| The unit and its surroundings in `fpnew_top` | `div_top.sv` connects the ports by hand | reader only. A mistake there would hide that `fpnew_top` uses the unit in another way |
| The list of source files and the unit | `div-rtl.lisp`; a missing module stops the run | ACL2 |

## Assumptions

- This is the first operation after a reset. The reset is low for half a clock cycle, and the operands come after exactly one idle cycle.
- The operands, the format and the rounding mode are given for one cycle, and `rm` is one of the five modes of RISC-V.
- `in_valid_i` is 1 only in the cycle with the operands. `out_ready_i` is 1, and `flush_i`, `reg_ena_i` and the inputs for synchronizing vector lanes are 0, all the time.
- The clock gates of the unit are always on. CVFPU replaces the cell `gated_clk_cell` with one that passes the clock on.

[div-example.lisp](div/div-example.lisp) shows that the assumptions can be met. It proves that 1/3 meets them in each of the three formats, and what the result is.

## What is not covered

- The square root, which uses the same unit. It has [a proof of its own](sqrt.md).
- A second operation after the first one, an operation that waits while the unit is busy, a stall with `out_ready_i` = 0, and `flush_i`. The outputs `in_ready_o` and `busy_o`.
- Other values of `FpFmtConfig`, and pipeline registers. CVA6 uses this unit with single and double precision only, and with two pipeline registers.
- The two other dividers of CVFPU, for `DivSqrtSel = PULP` and `TH32`.
- `FP16ALT`, formats of 8 bits, vectors, tags, and `fpnew_top` itself.
- That a core gives the unit the right operands.

## A known error in a configuration that is not covered

Without double precision in `FpFmtConfig`, the unit takes every operand for a NaN that is not boxed, and nearly all quotients are wrong: the wrapper fills the upper bits of the operands with zeros. This was reported in [issue 184](https://github.com/openhwfoundation/cvfpu/issues/184) on 2026-09-10,
and [the correction](https://github.com/openhwfoundation/cvfpu/pull/185) is two commits after the version of this proof. It is in CVFPU 1.0.0.

## Running it

The tools are installed as for the [simple operations](README.md#running-it).

```bash
acl2/check-fpu.py cvfpu div ~/riscv-sail-tools ~/div-try 4        # 17 min
BUGS=1 acl2/check-fpu.py cvfpu div ~/riscv-sail-tools ~/div-out 4 # with the planted bugs: 3 h, 5.3 h of CPU time, largest process 5.7 GB
```

## Planted bugs

15 errors were put into the RTL, one at a time; [div-bugs.txt](div/div-bugs.txt) lists them. A bug counts as caught only if ACL2 finds values for which a theorem is false, and confirms them by running the changed RTL. They can be contents of the registers in the middle of a division, which a division may never reach. So each of the 15 changes was also simulated, and each gave wrong results at the outputs. The control is a copy without a change, which has to pass.

**All 15 were caught.** The theorem that fails first is always about one step of the division, because the last theorems are put together from these steps.

## What you have to trust

It is the same as for the [conversions](conversions.md#review), with `rvdiv.lisp` and `div_top.sv` in addition: the rules in these two files, ACL2 with its reader of SystemVerilog, the trust tags of its books, and `check-fpu.py`.

## Review

Another AI agent, which had not seen the work on this proof, reviewed the first version on 2027-01-01. It found no theorem that is false or empty. It found that `check-fpu.py` could not pass, because it did not build the example, that two of the planted bugs had no effect, and several statements on this page that said too much. All of this is corrected.
It also simulated the unit and compared it with a model of its own, for half, single and double precision: 900,000 divisions, each after a reset, and 500,000 more with idle cycles or directly after one another, without a difference. That simulation is not part of this repository.
