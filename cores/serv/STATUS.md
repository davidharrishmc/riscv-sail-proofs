# Status of the SERV proof

Interim. All steps of one complete run from a clean copy passed on 2027-01-01, with ten known errors of the RTL left out of the statement. [README.md](README.md) has the statement, the numbers of the run, the two reviews by AI agents that came before it, and the third look after it, which found the statement justified. After the run a script was corrected, so **the complete check has to run again, from a commit**. [bugs/README.md](bugs/README.md) has the errors. Last change: 2027-01-01.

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

After run 5 only one of the files that it read was changed: `proof/sail/check.sh`, which starts the parts of the comparison with Sail and decides whether they passed. So run 5 does not have the checksum of the files as they are now. The corrections are:

- The script fails if it cannot empty the file in which the parts that passed write their names. An old file could hide a failure. `check.sh` deletes the output before a run, so run 5 had no old file.
- A part that ends with an error status counts as failed, also if it did not report a failure itself.
- `ONLY` with an unknown name, or with names that select nothing, is an error. Run 5 did not use `ONLY`.
- A part is no longer printed as failed because an earlier one failed.

They were tested with stand-ins for the parts, and not with the real ones.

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

- The complete run from a commit, with the corrected `proof/sail/check.sh`.
- Error 10 has not been reported to the authors of SERV.
- A run on Linux.
- Past bugs: put old errors of SERV back. The author of the proof must not prepare this.
- A sample test of the exported Sail against the stock simulator, with this `sail.json`.
- Time to write and tokens are not measured. The author cannot see the number of tokens.

## What the author saw before

After the errors in `bugs/README.md` were found, the author read the SERV configuration of ACT at the request of the maintainer.
It names known errors of this version: `mepc` bit 0, FENCE.I, missing CSRs, `mie` and MPIE. Issues, pull requests, changelog and history of SERV were not read.
Another agent compared the errors with the tracker of SERV, before some of them were reported. It told the author that 1, 4 and 5 are already reported, and that 2, 3, 7 and 9 were not, and that the tracker already has a point about the documentation.
Later the author got the numbers and titles of the issues and proposed fixes for 1, 4 and 5, and the short description in `bugs/README.md`.
