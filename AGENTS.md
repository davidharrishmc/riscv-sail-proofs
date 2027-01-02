# Rules for agents that work in this repository

Read [CONTRIBUTING.md](CONTRIBUTING.md) first. If your change is not of the kind that it asks for, do not open a pull request or an issue. Tell your user why.

## Versions

- Every proof names the repository, branch, tag, commit and date of both sides of the comparison, and the version of every tool. This is in its README and in the first lines of each run.
- A run fails if one side is another commit or was changed. `identify.sh` does this, and `cores/cv32e40p-v1/identify.sh` is an example.
- A source without a repository is named by its address, its checksum and its date.

## What a proof has to meet

- **Statement.** It says which state is compared and when, for which parameters, from reset, and for programs of any length. A bounded check is a test, and is named so.
- **Reference.** This is the official Sail RISC-V model. Where Sail has no definition of its own, as for floating-point arithmetic, the README names what takes its place. Every difference from Sail is listed with its reason.
- **RTL.** It is unmodified. A unit that is replaced by a model has its own proof that the model is right.
- **Assumptions.** All are listed with a reason, and the run compares the list with the design that the solver reads. The run also shows that no register of Sail is fixed to its initial value by accident; `cores/cv32e40p-v1/proof/common/free_registers.py` does this. An assumption about a unit that a model replaces is made on the outputs of that unit, best inside the model. If RTL lies between the unit and the place of the assumption, that RTL is not proved.
- **Nothing left out.** The run shows that the claims about a step fix every register of Sail after it. Each exception is listed with its reason. `cores/cv32e40p-v1/proof/common/determined.py` does this.
- **Joints.** The README has a table 'Joints between the parts': every place where two parts have to fit together, what links the two sides, and whether a solver, a script or only a reader checks it. Each row with 'reader only' says what a mistake there would hide. A size or parameter is never written by hand in only one of the two parts.
- **Inputs and outputs.** One list names every output of the core with the claims about it, another every input with the claim or assumption that reads it. A port without one is named as a gap. The run compares both lists with the ports of the RTL. `cores/cv32e20/proof/common/outputs.py` does this for outputs.
- **Values from the RTL.** Each value that the specification takes from the RTL, instead of computing it, is listed with what would show that it is wrong.
- **Not empty.** Cover properties show from reset that the interesting cases happen, such as traps, interrupts and stalls.
- **Solvers.** Each step has a certificate that a verified checker accepted, or the same answer from two independent solvers. A timeout is a failure.
- **Planted bugs.** Errors put into the RTL and the specification are caught, and the same search passes on the unchanged RTL. Each one that is missed is explained. They include a wrong connection at each boundary of a unit that a model replaces, and bugs at places that a program chose, because authors plant bugs where they already looked.
- **Caught by the induction only.** If a planted or past bug makes only a step of the induction fail, and no run from reset fails, that does not show a wrong program. For each such bug a simulation shows the harm, or a proof shows that it is harmless. Until then the scoreboard says "part" for these bugs.
- **Past bugs.** Real bugs from the history of the core are put back into the RTL, where there are any. The author of the proof does not look at them, nor at the issues and the history of the core. The README sums up the result: how many bugs there were, how many were left out and why, how many were caught and how, each miss with its reason, and what the author may have seen before.
- **Known errors.** Every result names the known errors of the RTL: how many there are, what each one does, what the statement leaves out because of it, and a link to its issue or pull request, or "not reported". This holds for the output of the run, the README of the proof, the table in the main README and every report to the maintainer. Never say only that a proof passes if errors are known. The author of the proof does not search the tracker for the links: another agent does, and passes on only those.
- **Run.** One script runs everything from a clean copy without AI, and ends with `ALL STEPS PASSED` only if every step passed.
- **README.** It says what is not covered, what has to be trusted, what is weak, and who reviewed the proof, people or AIs. Each sentence that says that something is proved names the claim.

If a proof does not meet a point, its README says so.

## Honesty about a proof

- Never weaken a statement, add an assumption or drop a step to make a run pass without saying so in the README and to the maintainer.
- Never report a step as passed that you did not see pass. Say what was not run.
- A failure is an error of the RTL only after a simulation of the unmodified RTL shows it. Until then, call it a failed proof step.
- After a change of a file that a solver reads, the reported result is out of date until the complete run has passed again. Say so in the README.
- When you write or change a check, show that it can fail: give it a wrong input once.
- Somebody other than the author of a proof, or another agent, reviews it before it is listed as complete. The reviewer plants bugs of their own.

## Work with other projects

- Do not file an issue, open a pull request or post a comment in another project unless the maintainer approved the exact text. Follow the rules of that project about AI, and disclose AI.
- A workaround for an error of a tool has a comment next to it with a link to the issue and its state, or it says that there is no issue and names a reproducer in `bugs/`. When the version of the tool changes, check each one again and remove those that are no longer needed.
- Search for known issues first, and test the newest version of the tool or core. Ask for a private report if an error looks like a security problem.

## Files

- One directory in `cores/` for each core or set of peripherals, named after the core and its version. Paths in lines `Origin` start there. Shared parts are at the top: `install-tools.sh`, `identify.sh`, `figures/`.
- Do not copy RTL or other foreign code. Fetch it at a fixed commit. If a short piece is needed, keep its notice and put its licence in `LICENSES/`.
- New files start with the copyright of their author and `SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1`. Never remove a notice.
- Tools have fixed versions and checksums, and work on x86-64 Linux, ARM Linux and Macs with Apple silicon. Make a large tool that only one proof needs optional.
- Do not commit logs, certificates or outputs. Nothing private: no paths of your machine, no names of internal sessions.
- Write for a reader who knows RISC-V but not formal methods: short sentences, plain words, and each term explained where it is first used.

## Git

- Pull before you push, and never force a push to `main`. Sign commits, and name the AI as co-author.
- Keep `main` runnable. A change from outside comes as a pull request, and the maintainer decides what is merged.
- Run `shellcheck` on changed scripts, and the first try of the proof that you changed.
- Each push of a new or changed proof of a core also updates the main README, in the same push: the table of cores, and the numbers under "Cores in numbers". This holds for an interim result too. Its row says "interim, not a finished proof", and its page lists the known weak places first. Give measured numbers only. Count lines of RTL with `count-lines.py`, for the files that the proof reads.
- Each push that changes the proof of a core, or something that it depends on, also updates the [scoreboard](README.md#scoreboard) in the main README, in the same push. A proof depends on the commit of the RTL, the Sail model and compiler, the tools, the shared scripts, the rules in this file, and the list of known errors.
  - A step is "done" only if the page of the core or a log shows it. A test on older files, or one that left something out, is "part".
  - After a change of a proof file or of a dependency, the complete run (*Run*) is open again until the run has passed with the new files. Other steps that the change touches go back to "part".
  - A new rule in this file sets its step back for every core that does not meet it yet.
  - *Done* says "yes" only when every step in its row is done.
  - The table has to fit the width of a GitHub page: only symbols and counts in its cells, and the reasons in the list below it.
  - A known error that is found, reported or fixed changes the number and its note, with the links.
- Workflows start by hand only, because a complete run takes hours.
