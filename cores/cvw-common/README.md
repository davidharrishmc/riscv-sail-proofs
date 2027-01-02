# What the proofs of Wally rv32e and rv32imc share

**This directory is no proof by itself.** It has what the proofs in [cvw-rv32e](../cvw-rv32e/README.md) and [cvw-rv32imc](../cvw-rv32imc/README.md) both use: the scripts that fetch the RTL and run the checks, and the tools that all steps share. Each of the two proofs also reads some files of the other.
`fetch-rtl.sh` puts the RTL and the configurations of [CORE-V Wally](https://github.com/openhwfoundation/cvw) here, into `src` and `config`. `cvw-commit` names the commit, and [The commit of Wally](../cvw-rv32imc/README.md#the-commit-of-wally) explains it.

## What is proved

Both proofs compare the RTL of the core with instructions extracted from the official Sail RISC-V model, for programs of any length and with any bus and stall timing, between one reset and the next.
Neither covers the uncore, instructions that the program itself has stored, synthesis, or any other configuration.
The README of each proof has the exact statement, what has to be trusted, and what is not covered.

- **[rv32e](../cvw-rv32e/README.md):** the same instructions in the same order, the same registers and memory after each one, and one correct bus transfer for each load or store, on memory that is accessible at every address and has no side effects. The configuration has no traps, so the proof says nothing after a program executes an illegal instruction, ECALL or EBREAK, or makes a misaligned access or jump.
- **[rv32imc](../cvw-rv32imc/README.md):** the same for the I, M and C instructions, and also traps, interrupts at any time, machine and user mode, and the CSRs. The multiplier, divider and decompressor are included. A second, weaker statement is about the same core with `EXTERNAL_STALL_SUPPORTED` = 1, which has [one known problem](../cvw-rv32imc/README.md#known-problem-of-the-rtl) with no merged fix on 2027-01-01.

## Running

In this directory, `cores/cvw-common`:

```bash
../../install-tools.sh ~/riscv-sail-tools                 # once; no root needed
./fetch-rtl.sh                                            # once; the RTL
bin/formal-wally rv32e --tools ~/riscv-sail-tools         # one configuration
bin/formal-wally --tools ~/riscv-sail-tools               # every configuration
bin/formal-wally rv32e rv32imc --tools ~/riscv-sail-tools -j 4                # both, with 4 jobs
MUTANTS=1 bin/formal-wally rv32e rv32imc --tools ~/riscv-sail-tools -j 4      # also with planted bugs, which takes hours more
```

The README of each proof has a first try that takes minutes.
The last line is `ALL STEPS PASSED`, and the exit code is 0, only if every step passed.

`--jobs` sets the number of parallel jobs, and `FORMAL_TOOLS` can take the place of `--tools`.
On a machine that was busy with other work, with 4 jobs, `rv32e` took 21 minutes and `rv32imc` 2 to 3 hours. With `MUTANTS=1` they took 25 minutes and 7 hours 48 minutes. The Times of [`rv32e`](../cvw-rv32e/README.md#times) and [`rv32imc`](../cvw-rv32imc/README.md#times) have the details.
`formal-wally` prints PASS or FAIL for each step and exits with an error if any step fails.
A missing tool, or a step that gives no result, is a failure.
`MUTANTS` is the only variable of your environment that changes what a run does. The scripts below have other settings, for work on one part by hand, and `formal-wally` and every `check.sh` clear them.

The [main README](../../README.md) lists the tools and their versions. These proofs use all of them but Verilator.

### Another version of Wally

```bash
./fetch-rtl.sh main                                       # the newest main branch, or any commit
```

`formal-wally` then says at the start, at the end and in the title of the report that this is not the pinned commit. It does the same if you change a file of the RTL.
If a step fails there, the RTL can still be right: the invariants name internal signals, and a change can break them. A counterexample from reset shows a program.
Until [pull request 2270](https://github.com/openhwfoundation/cvw/pull/2270) is merged, main also has another memory map for the Sail side of `rv32imc` than the one that is proved here.
Without an argument, `fetch-rtl.sh` goes back to the pinned commit. It replaces `src` and `config` only if they are unchanged.

## Reading the report

The report is `work/report.md` here unless `--report` names another file.
Check these in it:

- The result of every step. `PASS` and `FAIL` mean what the main README says. `formal-wally` prints `PASS` also for a certificate that `cake_lpr` accepted, and `check.log` has `CHECKED`. "Proof checked by cake_lpr" means that CaDiCaL solved the step a second time and `cake_lpr` accepted its proof.
- Whether the planted bugs were checked too, which needs `MUTANTS=1`.
- The commit of cvw that `src` and `config` are, whether they differ from it, and whether it is the pinned one. The first line of the report says if it is not.
- The commit of the proofs, and whether `cvw-common`, `cvw-rv32e` or `cvw-rv32imc` differ from it.
- The assumptions. Every one in the elaborated designs, the RTL included, is listed (`ASSUME` in `check.log`), with the designs that have it. One that `assumptions.txt` does not expect is a failure, also if it is inside `src/`. A change in what an expected one says fails too, but not a change in the signals that it uses.
- *What was compared*: the branch, commit and date of the RTL, of the Sail model and of the proofs, and the versions of the tools. The `BASE` lines say which commit of main the pinned one adds to, by which pull request, and which files that changes. `./identify.sh ~/riscv-sail-tools/sail-riscv` prints only the lines about both sides and the tools (`SOURCE`, `BASE`, `RUN` and `TOOL`), and they are also at the start of `check.log`. The run stops if the Sail model is another commit or was changed.

The logs of each step are in `cores/cvw-<config>/work`, and the one of the whole check is `check.log` there.

## What the reported runs used

The reported runs ended on 2027-01-01, on x86-64 Linux, with these tools:

| Tool | Version |
|---|---|
| SymbiYosys | 0.70-9, commit 79fc9ed, from the OSS CAD Suite of 2026-11-16 |
| Yosys and yosys-smtbmc | 0.71+34, commit e419c4eef, from the same suite |
| yosys-slang | commit fc131711d4e8, with slang 12.1.0 |
| Bitwuzla | 0.9.1 |
| Yices | 2.7.0 |
| cvc5 | 1.0.1-dev.2, commit 77d0bec48 |
| CaDiCaL | 2.1.3 |
| `cake_lpr` | commit 2f20b1486c7c, 2026-12-15 |
| Sail | 0.20.3, commit 60695b1ea377, with z3 4.13.0 |
| `sail_riscv_sim` | 0.17.1 |

## Adding a configuration

Add a directory `cores/cvw-<config>` with a `README.md`, which says what is proved, trusted and not covered, and a `check.sh`:

- `check.sh --steps` prints the name of every step, one per line, without colons.
- `check.sh <sail-riscv checkout> <output directory> <jobs>` runs every step from source, with the tools on `PATH`, and never uses results of an earlier run.
- It sources `../cvw-common/clean_env.sh` before anything else, so that no variable in the caller's environment can choose what is proved.
- For each step it prints one line: `PASS <step>`, `CHECKED <step>` if `cake_lpr` accepted a proof of it, or `FAIL <step>: <reason>`.
- For each assumption in the elaborated designs it prints `ASSUME <file>:<line>: <text>`, and it fails if `assumptions.txt` does not list it. `assumptions.py` does both.
- It has the stock simulator validate every Sail configuration that it uses, because Sail's export does not.
- It exits 0 only if every step passed.

`formal-wally` finds the directory by its `check.sh`.
This directory has what any configuration can use: `certify.sh` solves a k-induction proof again with CaDiCaL and checks it with `cake_lpr`, `induct.py` writes the CNF for it, `assumptions.py` finds the assumptions in the elaborated designs, `sby.sh` runs SymbiYosys and reports its results, `clean_env.sh` clears the environment, and `sail_sv.py` repairs the SystemVerilog that Sail generates.

## Patches

No RTL is changed.
All the patches are to the Sail side.
Scripts apply them to copies in the output directory, not to the sail-riscv checkout.

| Where | Change | Why |
|---|---|---|
| `sail_sv.py` | Replaces the generated arithmetic right shift, used by `sra` and `srai` | Sail 0.20.3 generates one that always shifts in ones when the operand width is not resolved. Reported as [sail#1898](https://github.com/rems-project/sail/issues/1898). |
| `sail_sv.py` | `enum [n:0]` becomes `enum logic [n:0]` | The SystemVerilog standard requires it. Reported as [sail#1899](https://github.com/rems-project/sail/issues/1899). |
| `sail_sv.py` | Removes `$finish` and turns the `$fatal` checks into assertions | The proof then also shows that no Sail assertion fails. |
| `sail_sv.py` | Truncates a sum or difference whose width is computed | Sail 0.20.3 leaves the carry in the unused upper bits, where it can change a later comparison. Reported as [sail#1902](https://github.com/rems-project/sail/issues/1902). |
| `sail_sv.py` | Puts back the exceptions that a module loses, and returns the last version of each result | Sail 0.20.3 can connect the exception output of a module to an early exception and drop the later ones. Reported as [sail#1913](https://github.com/rems-project/sail/issues/1913); the [reproducer](../cv32e40p-v1/bugs/sail-sv-lost-exception/README.md) shows it. The repair can only report more exceptions than Sail raises. |
| `sail_sv.py` | An update of a slice keeps the width of the vector | Sail 0.20.3 gives the result the width of the slice. The main branch of Sail no longer does. The [reproducer](../cv32e40p-v1/bugs/sail-sv-slice-width/README.md) shows it. |
| `sail_sv.py` | A slice with computed bounds gets its length | Sail 0.20.3 gives it the length 128, with the right bits. In these two configurations only the upper or lower half of a product is such a slice, and nothing reads its length. There is no issue yet. |
| `sail_sv.py`, `sail_versions.py` | Stops if one of these three errors is left | So no export can run without the repair. `sail_versions.py` looks for the lost results. It follows the values in another way than the repair does, and stops at text that it does not know. |
| `sail_laws.py` | Adds claims about the lengths of vectors | Not a repair. Sail's types say which vectors have the same length, and that no bit lies beyond the length. The solver proves that the generated text keeps both, so an unknown error of this kind would show. Nothing is assumed. |
| `sail_sv.py` | Stops if an export catches an exception | In `y = g(y)`, Sail 0.20.3 changes `y` even if `g` throws. Only code after a catch could see that, and no export has one: sail-riscv catches exceptions only in `main/main.sail`, which no export contains. |
| `sail_sv.py` | `bit` becomes `logic` | Not a bug. A `bit` without a driver is 0, and the proof needs every Boolean of the starting state to be arbitrary. |
| `../cvw-rv32e/sail/extract.py` | Binds subtraction to the compiler's `sub_bits` | sail-riscv's prelude binds it to `sub_vec`, which the SystemVerilog backend does not have. Reported as [sail-riscv#2235](https://github.com/riscv/sail-riscv/issues/2235). |
| `../cvw-rv32e/sail/extract.py` | Leaves out assembly, CSR and unused clauses, and builds ten instruction classes separately | Export time grows exponentially with the number of decode clauses. `../cvw-rv32e/sail/decode.sh` proves that no other instruction decodes. |
| `../cvw-rv32e/sail/begin.sail`, `step.sail` | Small hand-written stand-ins for Sail's memory path and step function | rv32e has no virtual memory, PMP, traps or interrupts. |

`rv32imc` uses the repairs in `sail_sv.py` too, and changes more of the Sail text to make traps, CSRs and the memory map exportable.
[../cvw-rv32imc/README.md](../cvw-rv32imc/README.md) lists where, under *What you have to trust*.

The shift, `enum` and truncation patches can go once a Sail release fixes those issues.
The `sub_vec` change can go once a sail-riscv release fixes its issue.
