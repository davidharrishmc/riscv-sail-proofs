# Planted bugs

These 14 errors were made on purpose in the RTL, to test the proof. They were chosen apart from the lists in `proof/core/mutants.txt` and `proof/units/mutants.txt`.
Claude chose them, as it wrote the proof, so this is not an outside test.
The proof noticed all 14, and the unchanged RTL passed the same check each time. The names that begin with `a_` were the first round, those with `b_` the second.

- **From reset:** a claim about the core fails in a run that begins with reset. This normally shows a real error.
- **Induction:** only a step of the proof fails. This does not show a wrong program, so these were also simulated: the bench compares every store of 40 runs, with 8 seeds and 5 bus latencies.
  The unchanged core makes the right stores in all of its 40 runs.

| Patch | What it does | Noticed | What fails | In simulation |
|---|---|---|---|---|
| `a_carry` | the 64-bit counters lose the carry into their high half | induction | `thm_instret` | wrong in 40 of 40 runs |
| `a_divneg` | DIV compares wrongly if the divisor is negative | from reset | `step5_thm` | not run |
| `a_flushcnt` | after a branch, one fetch too many is thrown away if the response of the only open fetch comes in the same cycle | from reset | `thm_instr` | not run |
| `a_instret` | `minstret` counts ECALL | induction | `thm_instret` | wrong in 40 of 40 runs |
| `a_intprio` | the timer interrupt comes before the software interrupt | induction | `thm_ack`, `thm_trap` | wrong in 40 of 40 runs |
| `a_jalrld` | JALR does not wait for a load of its address that is still in EX | induction | `inv_pcF` | wrong in 40 of 40 runs |
| `a_ldover` | a load or store goes on while an earlier one still waits for its response | from reset | `thm_wbres` | not run |
| `a_linger` | the write enable of a finished load stays set until the next instruction | induction | `inv_loadw` | right in 40 of 40 runs, but wrong with the program below |
| `a_miebyp` | an interrupt can still be taken with the old value of `mie` while a CSR instruction changes it | induction | `thm_nowint` | wrong in 40 of 40 runs |
| `a_nowake` | the clock no longer starts directly from the wake-up signal | induction | `inv_rank` | right in 40 of 40 runs, but hangs with the interrupt below |
| `a_shamt` | SLLI with bit 25 set is not illegal | from reset | `thm_instr`, `thm_pc` | not run |
| `a_vector` | interrupts are vectored also if `mtvec` has mode 0 | induction | `inv_pcF` | wrong in 40 of 40 runs |
| `b_misalign` | a load that begins at byte 1 of a word and crosses into the next takes wrong bytes of the first word | from reset | `thm_wbres` | wrong in 40 of 40 runs |
| `b_wakemie` | WFI ends only if `mstatus.MIE` is set too | induction | `inv_rank` | hangs in 40 of 40 runs |

`thm_` and `step5_thm` are claims about the core, `inv_` are helper invariants of the proof.

**Correction.** Until 2027-01-01 this page said that `a_linger` and `a_nowake` are harmless. Both are real errors, which the 40 runs did not show:

- `a_linger` gives a wrong register. After `lb a3, 0x403(x0)` and `lw a4, 0x406(x0)`, `a3` can hold the whole word at 0x400 instead of its sign-extended top byte.
  This happens if the byte arrives in a cycle in which the bus does not grant the second access, and this access crosses into the next word. Then the unit for loads and stores keeps the word as the first half of that access,
  and the write enable, which is still set, writes it to `a3`. In simulation a program that repeats these two loads ten times was wrong in 14 of 40 runs, and the unchanged core was right in all 40.
- `a_nowake` wakes the core one cycle later. An interrupt that stays pending still ends WFI. One that is pending for a single cycle does not:
  in a simulation with such an interrupt in every second cycle the core never woke, and the unchanged core did. By reading, the statement does not allow that, although the proof fails only at `inv_rank`: it limits the cycles in which an interrupt is pending and the core does not go on.

These simulations are not part of `sim/run.sh`.

## Second run

The table has the results of the run on Linux. All 14 ran again on macOS with Apple silicon on 2027-01-01, with the files of commit `ebc27d7`. The proof noticed all 14 again, 8 from reset and 6 by the induction, and every control passed.
Each search from reset stops after a time limit, so its result depends on the speed of the machine. These results differ:

| Patch | On Linux | On macOS |
|---|---|---|
| `a_instret` | induction, `thm_instret` | from reset, `thm_instret` at step 10 |
| `a_jalrld` | induction, `inv_pcF` | from reset, `thm_instr` and `thm_pc` at step 9 |
| `a_linger` | induction, `inv_loadw` | from reset, `thm_reg` at step 9 |
| `a_miebyp` | induction, `thm_nowint` | induction, `thm_ack` and `thm_trap` |
| `a_shamt` | from reset, `thm_instr` and `thm_pc` | from reset, `thm_pc` |
| `b_wakemie` | induction, `inv_rank` | induction, `thm_wfi` |

## Running them

Install the tools and fetch the RTL first, as [the README of the proof](../README.md) says.

```bash
./run.sh ~/planted 1 a_shamt        # one bug: does the proof notice it?
./run.sh ~/planted 2                # all 14, 2 at a time
sim/run.sh ~/planted-sim            # the simulations
```

`run.sh` gives each patch in `patches` to `../proof/patch.sh`, which also runs the control.
One bug took between 100 s and 2 h 50 min on a busy machine, and all 14 together 12 h 11 min of CPU time. The largest process used 4.2 GB.

`sim/run.sh` runs the program `sim/directed.S` on 10 of the bugs: the 9 that only the induction shows, and `b_misalign`.
All its runs took 10 minutes on a busy machine.
It also runs `sim/wfi_div.S` on three changes from `../proof`: `sleep_busy` and `div_zerosign`, which are real errors, and `wb_stall`, which changes only the timing (40 of 40 runs right).
