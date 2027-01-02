# Status of the SERV proof

Interim. All steps of one complete run from a clean copy passed on 2027-01-02, with ten known errors of the RTL left out of the statement. It was made with the files of commit `5799fe0`, and only texts were changed since. [README.md](README.md) has the statement, the numbers of the run, the two reviews and four later looks by AI agents, of which all but the first found the statement justified, and the [weak places](README.md#weaknesses). [bugs/README.md](bugs/README.md) has the errors. Last change: 2027-01-02.

## The complete runs

All on the same Mac with `MUTANTS=1`. Runs 1 to 5 were made on 2027-01-01 with 2 jobs, and runs 6 and 7 on 2027-01-02 with 1 job. Runs 1, 2 and 4 failed because of errors in our own scripts, and not because of the RTL.

| Run | Start (UTC) | Result | Wall time |
|---|---|---|---|
| 1 | 09:50 | Failed: 4 steps of `sail map`. `same.py`, which compares two exports of Sail, had an error. It was corrected. | 8,690 s |
| 2 | 12:19 | Failed: 1 step, the list of constants for the planted error `mul_op`. The planted error itself was caught, but it tied an input to a constant that `ties.txt` does not list. It now inverts a bit, and ties nothing. | 10,141 s |
| 3 | 15:09 | `ALL STEPS PASSED`, with the nine errors known then: 268 `PASS`, 35 `CHECKED`, 57 `CAUGHT`. The first review looked at these files, and they were changed after it. | 9,410 s |
| 4 | 19:16 | Failed: the part `sail`, although no step printed `FAIL` (283 `PASS`, 35 `CHECKED`, 82 `CAUGHT`). `proof/sail/check.sh` had lost the exit status of one of its parallel jobs, and counted that as a failure. Now each part writes its name to a file when it passes, and a part that is not there has failed. This was tested with a part that fails and one that is killed. The files were those between the two reviews. | 8,047 s |
| 5 | 21:30 | **`ALL STEPS PASSED`**, with the ten known errors: 283 `PASS`, 35 `CHECKED`, 87 `CAUGHT`, no `FAIL` | 7,052 s |
| 6 | 05:05 | **`ALL STEPS PASSED`** for commit `6f14e6d`, with the ten known errors: 291 `PASS`, 35 `CHECKED`, 220 `CAUGHT`, no `FAIL`. 8 of the chosen errors are `HARMLESS` | 10,465 s |
| 7 | 13:15 | **`ALL STEPS PASSED`** for commit `5799fe0`, with the ten known errors: 295 `PASS`, 35 `CHECKED`, 241 `CAUGHT`, no `FAIL`. 8 of the chosen errors are `HARMLESS` | 13,594 s, beside other heavy jobs |

Run 7 is the result. It was made from a new clone at commit `5799fe0`, and its inputs have the sha256 `ad2ccbd0e4a191004087cd4476dca095b987946d9f3dbb6e579756e85117d90f`. [README.md](README.md#running-it) has the times of the parts. Run 6 was made from a new clone at commit `6f14e6d`, with the RTL fetched again, and its inputs have the sha256 `8c65d1df8f48eedd349819f72a0913f9c8c84a6ae6ef6a5a309f15ef2ae2a30c`. Runs 4 and 5 were made from a new clone with the files of the proof copied to it, because they were not committed then. The inputs of run 5 have the sha256 `b3eef76935b96da32596e9cf7b07491e3efd87b17174a2ee1c2c79c082f5d168`.

## Changes after run 6

Run 7 has all of these. After it and the [sixth look](README.md#sixth-look) only texts were changed.

**The statement is wider. Nothing that it said before was taken away.**

- It goes on after an instruction for a CSR that SERV does not have, such as `misa`. `serv_priv.sv` says which CSRs of SERV it reads and writes, and Theorem 1 proves that. Theorem 2 leaves these steps out, because Sail does something else there ([README](README.md#csrs-that-serv-does-not-have)).
- An interrupt on such an instruction is now covered, and compared with Sail, unless SERV takes the CSR for `mstatus`, `mie`, `mepc` or `mtval` (errors 2, 3 and 10).
- That it is only wider was shown once with the SAT solver of Yosys, for the old and the new `serv_priv.sv` and `serv_rows.sv`: every step that was covered still is, with the same next state, and each new one is an instruction for such a CSR, interrupted or not. That test is not in the repository.
- The assumption `covered` of `step_equiv.sv` says `Covered & ~Alias`, for the same steps as before and the newly covered interrupts. No other assumption was changed.

**Scripts and tests.**

- `from_rtl.py` keeps the condition of a block with a local declaration. This was a gap that the fifth look found. `ports.py` also follows single bits through sums and through choices of more than two. `lists_test.py` has a case for each, 21 in all. The old scripts miss these three cases.
- `planted-bugs/run.py`: the random programs have every instruction of RV32IMC, instructions for CSRs that SERV does not have, all registers in two of the runs, and a store and a load at every offset. 15 more planted errors in the RTL need these, and 2 more in the statement.
- `planted-bugs/chosen.py` also runs the random programs. For each of the 92 harmful errors a claim fails from reset.
- **Two things that this showed.** Error 52 is no longer harmless, because the wider statement covers it. And error 78, which was among the 92 that the induction refuses, is harmless: the theorem is proved with other texts of eight helper invariants.
- No program had shown errors 64 and 83. They need SB at an address of 1 modulo 4, and the programs had no such store with a value that shows them.
- `past-bugs/only_induction.py` proves that the past bug R26 is harmless, with the case that was only argued. For R30 it simulates the harm from an unusual state at power-up, and proves that the bug is harmless otherwise.
- `core/needed.py`: 3 more cases, for an interrupt on a CSR that SERV takes for `mie`, `mepc` or `mtval`.
- 7 more covers in `proof/core` and 1 in the part `step`, and one more planted error in the specification.

No new error of the RTL was found.

These checks were run on 2027-01-02 before run 7, each alone and with one solver at a time, on the same Mac:

| Check | Result |
|---|---|
| `proof/core/check.sh` with `CERTIFY=1` | all steps pass: build, list of constraints, ports, values from the RTL, first cycle, induction, 49 of 49 covers. The first cycle and the induction have a certificate each |
| `proof/core/needed.py` | 19 of 19 |
| `proof/units/check.sh`, without planted errors, and `joint.py` | pass |
| `proof/common/lists_test.py` | 21 of 21 wrong lists and sources refused, and the 3 unchanged lists pass |
| `proof/sail/check.sh` for `step` and `chain` | both pass, with covers, completeness and a certificate each. Their 16 planted errors are caught |
| `planted-bugs/run.py` | 63 of 63 in the RTL and 21 of 21 in the statement caught, and the control passes |
| `planted-bugs/chosen.py` | 92 of 100 make a claim fail from reset, 8 are harmless, and the controls pass |
| `past-bugs/run.sh`, all 39 bugs | 35 caught by a random program, 2 by the program for the bug, 2 by the induction only (R26 and R30), none missed. The unchanged RTL passes |
| `past-bugs/only_induction.py` | all 11 cases as expected |

Run 7 then ran everything from the commit, except for the last two rows, which are not part of `check.sh`.

## Changes after run 5

Run 6 has all of these, except for the texts after the fifth look.

The files were moved to `cores/serv`, and the files that SERV takes from `cv32e40p-v1` were only moved too, without a change. The RTL is the same.

**The script `proof/sail/check.sh`**, which starts the parts of the comparison with Sail and decides whether they passed. The corrections are:

- The script fails if it cannot empty the file in which the parts that passed write their names. An old file could hide a failure. `check.sh` deletes the output before a run, so run 5 had no old file.
- A part that ends with an error status counts as failed, also if it did not report a failure itself.
- `ONLY` with an unknown name, or with names that select nothing, is an error. Run 5 did not use `ONLY`.
- A part is no longer printed as failed because an earlier one failed.

They were tested with stand-ins for the parts, and with two real parts, `enabled` and `chain`.

**The statement and its assumptions.**

- Two claims more: a request to the instruction memory (`thm_ihold`) or to the data memory (`thm_dhold`) stays as it is until its answer or a reset.
- `env_mdu` now stands on the outputs of the model of the MDU, and no longer on the wires to which the core is connected. It assumes the same as before, and a wrong connection between the two can no longer be hidden by it.
- No other assumption and no exclusion was changed.

**Checks.**

- `proof/ports.txt` and `proof/from_rtl.txt`, with `ports.py` and `from_rtl.py`, which compare them with the RTL and the source, and `lists_test.py`, which shows that both can fail.
- `joint.py` also compares the 8 ports of the MDU with the core, and tries each connection wrong.
- 8 more planted errors in the RTL: 6 at the boundary of the MDU, and 2 that take back a request. 9 wrong connections of the model of the MDU and of its rule. In the simulations the MDU now returns a value that is not 0.
- 100 errors at places that a program chose (`planted-bugs/chosen.py`).

**After the fourth look**, at commit `c4609dc`. The statement, its assumptions and the invariants are the same as in that commit.

- `ports.py` follows single bits, and `from_rtl.py` also reads the files that `serv_refine.sv` includes. `lists_test.py` has 18 wrong lists and sources, 6 more than before.
- For the chosen errors 18, 34, 43 and 52 a SAT proof replaces the simulation: nothing changes unless the instruction is one of some words, and none of these is covered. The explanation of 18 was wrong and is corrected.
- The random programs also use x1, C.ADDI16SP, C.BNEZ and C.BEQZ with any offset, resets of 1 to 4 cycles, two runs with a reset about every 64 cycles, an interrupt line that changes in any cycle, and several results of the MDU, among them 0x80000000. 6 more planted errors in the RTL need these.
- The result of the past-bugs test at `c4609dc` was added: 34 of 39 caught from reset, 4 by the induction only, 1 harmful one missed ([past-bugs](past-bugs/README.md)). The two runs with many resets came from it.
- `bugs/rtl/run.sh` shows which CSR of SERV an instruction reaches for 19 CSRs that it does not have (observation B).
- More rows in the table of joints, and more about the parameters, the fetch of an interrupted instruction and the two requests in the README.

**After the fifth look**, at commit `6f14e6d`, only texts were changed before the [changes after run 6](#changes-after-run-6): what the last two looks found and ran, the weak places, and what was shown since about the past bugs R26 and R30.

### Single checks before run 6

Each of these alone, on the same busy Mac on 2027-01-01, with the files that run 6 used later:

| Check | Result |
|---|---|
| `proof/core/check.sh` with `CERTIFY=0` | all steps pass: build, list of constraints, ports, values from the RTL, first cycle, induction, 42 of 42 covers. 515 s |
| `proof/units/check.sh` with `MUTANTS=1` | all steps pass, with certificates or two solvers. 6 of 6 planted errors caught |
| `joint.py`, `lists_test.py`, `solver_files.py` | pass. 18 of 18 wrong lists and sources refused |
| `proof/core/needed.py` | 16 of 16 |
| `proof/sail/check.sh` with `ONLY="enabled chain"` | both parts pass, each with a certificate |
| `planted-bugs/run.py` | 48 of 48 in the RTL and 19 of 19 in the statement caught, and the control passes. 1,223 s. Twenty more random programs on the unmodified RTL, outside of this script, showed no failure either |
| `planted-bugs/chosen.py` | 92 of 100 refused by the induction, 8 harmless, control passes. No simulation shows the harm of the 92 yet. The 92 were run before the script could show that the others are harmless; the 8, the control and error 7 were run with the script as it is now |
| `past-bugs/run.sh` for 5 of the 39 bugs and the unchanged RTL | R01 and R07 are caught as in the test, R13 and R15 now by a random program, R39 is missed again, and the unchanged RTL passes |
| `bugs/rtl/run.sh` | all 83 cases as `bugs/README.md` says |

Run 6 then ran everything from the commit, except for the last two rows, which are not part of `check.sh`.

## State of each part in run 7

| Part | State |
|---|---|
| Theorem 1, core (`proof/core`) | Passes; the first cycle and the induction step each have a certificate. |
| Covers from reset | 49 of 49. |
| Exclusions and assumptions are needed (`core/needed.py`) | 19 of 19 tests pass. |
| Multiplier and divider (`proof/units`) | Every step passes, with a certificate or two solvers. `joint.py` passes. 6 of 6 planted errors caught. |
| Theorem 2, Sail (`proof/sail`) | Every part passes, with the claim for every register of Sail. 11 have a certificate. `reset` is a run of Sail itself, and `map` compares exports. |
| Expansion of compressed instructions and M results against Sail (`proof/units/sail.sh`) | 20 of 20 classes pass: 18 with a certificate, `mul` and `div` with two solvers. 4 of 4 planted errors caught. |
| Planted errors in the specification (`proof/sail/mutants.sh`) | 34 of 34 caught. |
| Planted errors in the RTL (`planted-bugs/run.py`) | 63 of 63: a claim fails in simulation, and the induction fails. The control passes both. |
| Changes of the statement (`planted-bugs/run.py`) | 21 of 21 caught. |
| Errors at places that a program chose (`planted-bugs/chosen.py`) | 92 of 100 make a claim fail from reset, and 8 are harmless. |
| Lists of ports and of values from the RTL (`lists_test.py`) | 21 of 21 wrong lists and sources refused. |
| Known errors of the RTL (`../../known-errors.py`) | Ten, and two observations, printed at the end of the run. The script refuses a list that is missing, empty, malformed, or other than `bugs/README.md`. |

Two tests are not part of the run. `bugs/rtl/run.sh` showed all of its 83 cases as `bugs/README.md` says, before run 6. And if bit 31 of the results of the MDU is always 0 in the statement, `cov_res1` cannot be reached.

## Open

- The answers to the reported errors. Of the ten, 5 are reported by us (2, 3, 7, 9 and, since 2027-01-01, [10](https://github.com/olofk/serv/issues/190)), 3 by others (1, 4, 5), and 2 are not reported (6, 8).
- A run on Linux.
- A sample test of the exported Sail against the stock simulator, with this `sail.json`.
- Time to write and tokens are not measured. The author cannot see the number of tokens.

## What the author saw before

After the errors in `bugs/README.md` were found, the author read the SERV configuration of ACT at the request of the maintainer.
It names known errors of this version: `mepc` bit 0, FENCE.I, missing CSRs, `mie` and MPIE. Issues, pull requests, changelog and history of SERV were not read.
Another agent compared the errors with the tracker of SERV, before some of them were reported. It told the author that 1, 4 and 5 are already reported, and that 2, 3, 7 and 9 were not, and that the tracker already has a point about the documentation.
Later the author got the numbers and titles of the issues and proposed fixes for 1, 4 and 5, and the short description in `bugs/README.md`.
After the past-bugs test was final, the author of the proof read its result.
