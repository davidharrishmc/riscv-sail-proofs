# The square root of CVFPU

**Result.** Proved for all operands and all five rounding modes, in half, single and double precision: the root, the five flags, and that the result appears within 6 to 19 cycles. No error was found in the RTL in this configuration. All 14 planted bugs were caught.

- **RTL.** The same unit as for the [division](divide.md), `fpnew_divsqrt_th_64_multi` with `ct_vfdsu` of T-Head's OpenC910, from the same commit, in the same configuration, with the same wrapper `div_top.sv`. That page also describes [a known error](divide.md#a-known-error-in-a-configuration-that-is-not-covered) of a configuration that is not covered.
- **Author.** An AI (Claude) wrote this proof under the direction of a human. No outside expert has reviewed it yet.

## The statement

The unit is reset, and is given an operand, a format and a rounding mode for one cycle. In all later cycles these inputs have an unknown value. Then

> there is one cycle in which the first result appears, 6 to 19 cycles after the operand, and its 64-bit value and five flags are those of `rv-sqrt`: the exact root, rounded once.

There is one theorem for each format, at the end of [sqrt.lisp](sqrt/sqrt.lisp): `cvfpu-fsqrt-h`, `cvfpu-fsqrt-s` and `cvfpu-fsqrt-d`. `rv-sqrt` in [rvdiv.lisp](div/rvdiv.lisp) is the definition from the proof of the divider of CORE-V Wally.

- A root is usually irrational. `rv-sqrt` therefore rounds `qsqrt`, a function of Russinoff's library in ACL2, calculated with 2*p* bits for a format of *p* bits. Rounding it gives the same as rounding the root, for which *p* + 2 bits are enough (`rnd-qsqrt-equal` in that library).
- The root of −0 is −0. The root of any other negative number is the canonical NaN with the flag NV.
- A result takes at most 9 cycles in half, 12 in single and 19 in double precision. The theorems give this latest cycle, not the exact one. The lemmas say more: it takes 6 cycles if the operand is zero, infinite, negative or a NaN (`sqspecial.lisp`), and it comes earlier if the remainder becomes zero.
- An operand in half or single precision that is not NaN-boxed counts as the canonical NaN. The result is NaN-boxed.
- The second operand of the unit can have any value.

## How it works

The unit calculates four bits of the root in each round, with the registers and adders of the division and, from round 2 on, with its digit table, which has one more row for a root of exactly 2. The root so far takes the place of the divisor, so the table row changes from round to round. Round 0 and round 1 have tables of their own, because the root so far is still too short.

1. **The rule**, [sq16.lisp](sqrt/sq16.lisp): a rule connects the operand, the root so far *S* and the remainder *R*. Whatever digit a round appends, the rule holds after it. This is calculation with integers.
2. **The bound.** The root is always within 0.6 of the last digit's unit from *S*. For rounds 0 to 2, a SAT solver proves that the tables keep this bound ([sqmodel16.lisp](sqrt/sqmodel16.lisp)). From round 3 on, one proof in ACL2 covers every round ([sqdigit16.lisp](sqrt/sqdigit16.lisp), [sqlater16.lisp](sqrt/sqlater16.lisp)): it checks that each of the 585 entries of the table leaves enough room.
3. **The RTL of a round**, [sqrounds-a.lisp](sqrt/sqrounds-a.lisp) and [sqrounds-b.lisp](sqrt/sqrounds-b.lisp): each of the 14 rounds in the run of the unit does what the model of step 2 does, for any contents of the registers that have the right form. A SAT solver proves this, and its proofs are checked.
4. **The start**, [sqstart.lisp](sqrt/sqstart.lisp): the prepared operand fits the rule, also if it is subnormal or its exponent is odd.
5. **The end**, [sqpost-h.lisp](sqrt/sqpost-h.lisp) and the other three: for each round that can be the last, the unit rounds the registers as the specification says. A SAT solver proves this too.
6. **The mathematics of the root**, [sqquot16.lisp](sqrt/sqquot16.lisp) and [sqend16.lisp](sqrt/sqend16.lisp): the digits give the root, cut off, and rounding that is rounding the root.
7. **The chain**, [sqchain.lisp](sqrt/sqchain.lisp) and [sqrt.lisp](sqrt/sqrt.lisp): these steps, one after the other, are the whole square root.

## What the unit relies on

Somebody who uses the tables or the rounding logic for something else has to check these points again.

- **The table of round 2 is not enough on its own.** For three values of the root so far (65, 66 and 67 units of 2<sup>−6</sup>), and a remainder that the bound alone would allow, it gives the digit −8 where −9 is needed. Rounds 0 and 1 never leave such a remainder. The proof carries this as an additional fact from round 1 to round 2 (`sq-near` in [sqmodel16.lisp](sqrt/sqmodel16.lisp)).
- **The root is less than 2 − 2<sup>−p</sup>** for *p* bits and an operand between 1 and 4, because the largest operand is 4 − 4 · 2<sup>−p</sup>. So the root register is never exactly 2 with a negative remainder after the last round. In that case the unit would give a wrong exponent, in every rounding mode. The bound in the proof is stricter than the unit needs. Theorem `root-top` in [sqquot16.lisp](sqrt/sqquot16.lisp).
- **An exact root has at most *p* bits**, so a root is never halfway between two numbers. Theorem `root-exact`.

## Joints between the parts

| Joint | What links the two sides | Checked by |
|---|---|---|
| The rounds, cut apart, and the whole run | the same registers at the end of one round and the start of the next; the final theorems are about the run without cuts | ACL2 |
| The RTL of a round and its model | `sqrt-round-0` to `sqrt-round-13` | SAT solver, with a checked proof |
| The model of a round and the calculation with integers | `does-0` to `does-13` in `sqend16.lisp` | ACL2, with a SAT solver for rounds 0 to 2 and for reading the registers as numbers in the later rounds; its proofs are checked |
| The last registers and the root | `sq-regs-end` and `close-root` | ACL2 |
| How many rounds a format has, in the proof (`last-of`) and in the RTL | `sqrt-round-*`: round `last-of` is the last one | SAT solver, with a checked proof |
| The number 5 for `SQRT` and 1 for double precision, in the proof and in `fpnew_pkg` | the unit calculates a root for every operation number except that of the division, and takes an unknown format for double. So the theorems would not notice a wrong number here | reader only |
| The other numbers for the format and the rounding mode; the wrapper `div_top.sv`; the list of source files | as for the [division](divide.md#joints-between-the-parts) | as there |

## Assumptions and what is not covered

The [assumptions](divide.md#assumptions) are those of the division, and [the same things are not covered](divide.md#what-is-not-covered): among them a second operation after the first one, stall and flush, pipeline registers and other formats. So the proofs do not say that a square root right after a division is correct.

[sqrt-example.lisp](sqrt/sqrt-example.lisp) shows that the assumptions can be met. It proves that the root of 2 meets them in each of the three formats, and what the result is.

## Running it

The tools are installed as for the [simple operations](README.md#running-it).

```bash
acl2/check-fpu.py cvfpu sqrt ~/riscv-sail-tools ~/sqrt-try 4        # 15 min, 33 min of CPU time, largest process 8.0 GB
BUGS=1 acl2/check-fpu.py cvfpu sqrt ~/riscv-sail-tools ~/sqrt-out 4 # with the planted bugs: 3 h, 5.3 h of CPU time, largest process 8.1 GB
```

## Planted bugs

14 errors were put into the RTL, one at a time; [sqrt-bugs.txt](sqrt/sqrt-bugs.txt) lists them. What counts as caught is described for the [division](divide.md#planted-bugs). Each change was also simulated, and each gave wrong results at the outputs, from 19 to 29,453 of 60,000 square roots. Two other changes gave none and were replaced. The control is a copy without a change, which has to pass.

**All 14 were caught.** After the run with the planted bugs, a comment in `sqpost-base.lisp` was corrected. All books were then built again with the final files and passed; the planted bugs were not repeated.

## What you have to trust

It is the same as for the [division](divide.md#what-you-have-to-trust).

## Review

Another AI agent, which had not seen the work on this proof, reviewed the first version on 2027-01-01. It found no theorem that is false or empty. It found two wrong statements on this page, about roots near 2 and about the numbers for the operation and the format, and several that were unclear. All of this is corrected.
It also simulated the unit and compared it with a model of its own: 21.1 million square roots, each after a reset, all operands of half precision in all five rounding modes, and 14 million more without a reset in between, without a difference. It simulated the 14 planted bugs too, and each gave wrong results. That simulation is not part of this repository.
