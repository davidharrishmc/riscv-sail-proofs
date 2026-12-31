# Rules for agents that work in this repository

Read [CONTRIBUTING.md](CONTRIBUTING.md) first. If your change is not of the kind that it asks for, do not open a pull request or an issue. Tell your user why.

## Versions

- Every proof names the repository, branch, tag, commit and date of both sides of the comparison, and the version of every tool. This is in its README and in the first lines of each run.
- A run fails if one side is another commit or was changed. `identify.sh` does this, and `cv32e40p-v1/identify.sh` is an example.
- A source without a repository is named by its address, its checksum and its date.

## Honesty about a proof

- Never weaken a statement, add an assumption or drop a step to make a run pass without saying so in the README and to the maintainer.
- Never report a step as passed that you did not see pass. Say what was not run.
- A failure is an error of the RTL only after a simulation of the unmodified RTL shows it. Until then, call it a failed proof step.
- After a change of a file that a solver reads, the reported result is out of date until the complete run has passed again. Say so in the README.
- When you write or change a check, show that it can fail: give it a wrong input once.
- Somebody other than the author of a proof, or another agent, reviews it before it is listed as complete.

## Work with other projects

- Do not file an issue, open a pull request or post a comment in another project unless the maintainer approved the exact text. Follow the rules of that project about AI, and disclose AI.
- Search for known issues first. Ask for a private report if an error looks like a security problem.

## Files

- One directory for each core, named after the core and its version. Shared parts are at the top: `install-tools.sh`, `identify.sh`, `figures/`.
- Do not copy RTL or other foreign code. Fetch it at a fixed commit. If a short piece is needed, keep its notice and put its licence in `LICENSES/`.
- New files start with the copyright of their author and `SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1`. Never remove a notice.
- Tools have fixed versions and checksums, and work on x86-64 Linux, ARM Linux and Macs with Apple silicon. Make a large tool that only one proof needs optional.
- Do not commit logs, certificates or outputs. Nothing private: no paths of your machine, no names of internal sessions.
- Write for a reader who knows RISC-V but not formal methods: short sentences, plain words, and each term explained where it is first used.

## Git

- Pull before you push, and never force a push to `main`. Sign commits, and name the AI as co-author.
- Keep `main` runnable. A change from outside comes as a pull request, and the maintainer decides what is merged.
- Run `shellcheck` on changed scripts, and the first try of the proof that you changed.
- A new or changed proof also changes the table in the main README.
- Workflows start by hand only, because a complete run takes hours.
