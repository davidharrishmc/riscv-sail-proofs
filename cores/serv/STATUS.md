# Status of the SERV proof

Interim. All steps of one complete run from a clean copy passed on 2027-01-01, with ten known errors of the RTL left out of the statement. [README.md](README.md) has the statement, the numbers of the run, the two reviews by AI agents that came before it, and the third look after it, which found the statement justified. After that run the proof was changed, so **its result is out of date, and the complete check has to run again**. [Below](#changes-after-run-5) is what changed, and what was run since. [bugs/README.md](bugs/README.md) has the errors. Last change: 2027-01-01.

## The complete runs

All on the same Mac on 2027-01-01, with `MUTANTS=1` and 2 jobs. Runs 1, 2 and 4 failed because of errors in our own scripts, and not because of the RTL.

| Run | Start (UTC) | Result | Wall time |
|---|---|---|---|
| 1 | 09:50 | Failed: 4 steps of `sail map`. `same.py`, which compares two exports of Sail, had an error. It was corrected. | 8,690 s |
| 2 | 12:19 | Failed: 1 step, the list of constants for the planted error `mul_op`. The planted error itself was caught, but it tied an input to a constant that `ties.txt` does not list. It now inverts a bit, and ties nothing. | 10,141 s |
| 3 | 15:09 | `ALL STEPS PASSED`, with the nine errors known then: 268 `PASS`, 35 `CHECKED`, 57 `CAUGHT`. The first review looked at these files, and they were changed after it. | 9,410 s |
| 4 | 19:16 | Failed: the part `sail`, although no step printed `FAIL` (283 `PASS`, 35 `CHECKED`, 82 `CAUGHT`). `proof/sail/check.sh` had lost the exit status of one of its parallel jobs, and counted that as a failure. Now each part writes its name to a file when it passes, and a part that is not there has failed. This was tested with a part that fails and one that is killed. The files were those between the two reviews. | 8,047 s |
| 5 | 21:30 | **`ALL STEPS PASSED`**, with the ten known errors: 283 `PASS`, 35 `CHECKED`, 87 `CAUGHT`, no `FAIL` | 7,052 s |

Run 5 is the result. Runs 4 and 5 were made from a clean copy: a new clone, with the files of the proof copied to it, because they were not committed then, and the RTL fetched again. The inputs of run 5 have the sha256 `b3eef76935b96da32596e9cf7b07491e3efd87b17174a2ee1c2c79c082f5d168`. [README.md](README.md) has the times of the parts.

## Changes after run 5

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

### What was run since

Each of these alone, on the same busy Mac on 2027-01-01, with the files as they are now:

| Check | Result |
|---|---|
| `proof/core/check.sh` with `CERTIFY=0` | all steps pass: build, list of constraints, ports, values from the RTL, first cycle, induction, 42 of 42 covers. 559 s |
| `proof/units/check.sh` with `MUTANTS=1` | all steps pass, with certificates or two solvers. 6 of 6 planted errors caught |
| `joint.py`, `lists_test.py`, `solver_files.py` | pass. 12 of 12 wrong lists refused |
| `proof/core/needed.py` | 16 of 16 |
| `proof/sail/check.sh` with `ONLY="enabled chain"` | both parts pass, each with a certificate |
| `planted-bugs/run.py` | 42 of 42 in the RTL and 19 of 19 in the statement caught, and the control passes. 1,702 s |
| `planted-bugs/chosen.py` | 92 of 100 caught, 8 harmless, control passes. The 92 were run before the script could show that the others are harmless; the 8, the control and error 7 were run with the script as it is now |

Not run since these changes: the other parts of `proof/sail` and its planted errors, `proof/units/sail.sh`, the certificates of Theorem 1, `check.sh` as a whole, and `bugs/rtl/run.sh`. None of the files of the first two was changed after the correction of `proof/sail/check.sh`.

## State of each part in run 5

| Part | State |
|---|---|
| Theorem 1, core (`proof/core`) | Passes; the first cycle and the induction step each have a certificate. |
| Covers from reset | 42 of 42. |
| Exclusions and assumptions are needed (`core/needed.py`) | 16 of 16 tests pass. |
| Multiplier and divider (`proof/units`) | Every step passes, with a certificate or two solvers. `joint.py` passes. 6 of 6 planted errors caught. |
| Theorem 2, Sail (`proof/sail`) | Every part passes, with the claim for every register of Sail. 11 have a certificate. `reset` is a run of Sail itself, and `map` compares exports. |
| Expansion of compressed instructions and M results against Sail (`proof/units/sail.sh`) | 20 of 20 classes pass: 18 with a certificate, `mul` and `div` with two solvers. 4 of 4 planted errors caught. |
| Planted errors in the specification (`proof/sail/mutants.sh`) | 33 of 33 caught. |
| Planted errors in the RTL (`planted-bugs/run.py`) | 34 of 34: a claim fails in simulation, and the induction fails. The control passes both. |
| Changes of the statement (`planted-bugs/run.py`) | 10 of 10 caught. |
| Known errors of the RTL (`../../known-errors.py`) | Ten, and one observation, printed at the end of the run. The script refuses a list that is missing, empty, malformed, or other than `bugs/README.md`. |

Two tests are not part of the run. `bugs/rtl/run.sh` showed all 37 cases as `bugs/README.md` says, after the first review and again in the second. And if bit 31 of the results of the MDU is always 0 in the statement, `cov_res1` cannot be reached.

## Open

- The complete run from a commit, with the files as they are now.
- A review of the changes after run 5.
- The answers to the reported errors. Of the ten, 5 are reported by us (2, 3, 7, 9 and, since 2027-01-01, [10](https://github.com/olofk/serv/issues/190)), 3 by others (1, 4, 5), and 2 are not reported (6, 8).
- A run on Linux.
- Past bugs: put old errors of SERV back. The author of the proof must not prepare this.
- A sample test of the exported Sail against the stock simulator, with this `sail.json`.
- Time to write and tokens are not measured. The author cannot see the number of tokens.

## What the author saw before

After the errors in `bugs/README.md` were found, the author read the SERV configuration of ACT at the request of the maintainer.
It names known errors of this version: `mepc` bit 0, FENCE.I, missing CSRs, `mie` and MPIE. Issues, pull requests, changelog and history of SERV were not read.
Another agent compared the errors with the tracker of SERV, before some of them were reported. It told the author that 1, 4 and 5 are already reported, and that 2, 3, 7 and 9 were not, and that the tracker already has a point about the documentation.
Later the author got the numbers and titles of the issues and proposed fixes for 1, 4 and 5, and the short description in `bugs/README.md`.
