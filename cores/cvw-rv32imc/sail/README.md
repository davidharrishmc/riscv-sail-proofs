# Proof that the rv32imc privileged specification matches Sail

The core proof in `../core` compares the RTL with `rv32imc_spec.sv` and `rv32imc_priv.sv`.
Those files were transcribed by hand from the official Sail RISC-V model.
This directory proves them equal to the SystemVerilog that Sail exports from the model itself, configured by `config/rv32imc/act/sail.json`.
It says nothing about the RTL directly; `../README.md` says what it proves together with `../core` and `../units`.

The transcription was found to be right in every part compared here.

## What is proved

Every check is combinational, so one solver query covers every instruction word, register value and CSR state that the assumptions below allow.

| Part | What the assertions say |
|---|---|
| `decode` | For all 2^32 words, the specification calls a word illegal exactly when no clause of Sail's decoder accepts it. The multiply, divide, remainder, CSR, load and store classes agree. No clause of an extension that `extract.py` leaves out ever matches. |
| `jump` | LUI, AUIPC, JAL, JALR and the branches, from any even PC and to targets at 2 mod 4 |
| `arith` | The integer instructions and FENCE, with all of x1–x31. For these and for multiply, divide and remainder, that the next PC is right and that no CSR or other state changes |
| `muldiv` | The specification picks the right half of the product, the quotient or the remainder. This compares it with `../units/mdu_result.sv`, not with Sail; `../units` links that file to Sail. |
| `step` | One call of Sail's `try_step`: which CSRs exist, access rights, the value read and the value written for every CSR, `minstret` and `mcountinhibit`; cause, `mtval`, `mepc`, target and privilege of every trap; ECALL, EBREAK, MRET; which interrupt is taken; WFI waiting, waking and timing out. Also that the registers of Sail that this configuration does not have keep their values, except that Sail clears `mtval2` and `mtinst` in a trap, and three bits of `mseccfg` after a write to `misa`, which no program can read here, and that the next step starts in the hart state in which this one ends. This holds for every instruction. |
| `reset` | After Sail's `reset()`, the state is the one that `../core` starts from: machine mode, and 0 in x1–x31 and the CSRs. It satisfies the invariant that `step` needs. `step` proves that every step keeps it, also where Wally and Sail make different legal choices. |
| `access` | Loads and stores: register result, store address, byte strobes and data, misaligned addresses, access faults, and the memory maps of `config.vh` and `sail.json`, address by address. No other register of Sail changes |
| `fetch` | Instruction fetch from any even address, compressed or not, and the address that a fetch fault reports. No other register of Sail changes |
| `chain` | Which of the 4096 CSR addresses exist, with Sail's `is_CSR_accessible` in one piece |
| `enabled` | `table.sail` equals Sail's `currentlyEnabled` for every extension in every state |

### Every register of Sail

An export gives each register of Sail a value before the step (`in_*`) and one after it (`out_*`). Two kinds of steps make sure that no register is left out:

- `free registers of Sail` (`../../cvw-common/free_registers.py`) reads the netlists just after Sail is in them. Every bit of every register before the step has to be a free value of its own. Otherwise the claims would be about one value only.
- `sail <part> complete` (`determined.py`) proves that the claims fix every result of Sail: if two runs from the same state both satisfy the claims, they give the same registers, the same return value and the same exception flag. Sail itself is not in this proof. A register that no claim compares gives a counterexample. `uncompared.txt` lists the exceptions, each with its reason and the cases in which it holds. Covers show that the cases are not all cases.

`MUTANTS=1` takes away a claim or an exception in five places, and `complete` has to name the register. Each of these steps has a certificate.

## Running it

`../check.sh` runs this part with the others. To run it alone, with the tools of `install-tools.sh` on `PATH`:

```bash
./check.sh <sail-riscv 0.17.1 checkout>/model <output directory>
```

It prints PASS or FAIL for each proof and its covers, and CHECKED for a certificate that `cake_lpr` accepted, and exits 0 only if all pass.
`ONLY="jump step"` runs some parts, and `MUTANTS=1` also checks that changes to the specification are caught, and that an export without the repair of lost exceptions or of the length of a slice is refused.

Times in the complete run of 2027-01-01, on a shared machine with up to four parts at once, with the certificates. `step` needs 12 GB, for the preparation of its certificate. `reset` was not timed.

| Part | Sail's export | Everything |
|---|---|---|
| `decode` | 6.5 min | 7.9 min |
| `enabled` | 2.6 min | 4.1 min |
| `jump` | 2.3 min | 3.7 min |
| `arith` | 2.9 min | 10 min |
| `muldiv` | none | 13 s |
| `step` | 3.4 min | 69 min |
| `access` | 3.5 min | 13 min |
| `fetch` | 3.8 min | 6.4 min |
| `chain` | 4.2 min | 5.2 min |

## How it works

- `extract.py` and `decode.py` copy the model and make it small enough to export. Their headers list every change.
- `wrap.py` repairs the SystemVerilog that Sail writes. Its header lists every change.
- `*_equiv.sv` hold the theorems.
- Bitwuzla proves each one, with a task of `sail.sby` for each part. Then CaDiCaL solves it again, and the verified checker `cake_lpr` checks CaDiCaL's proof. The designs have no state, so one formula is the whole theorem.
- In `arith`, the results of Sail's 128-bit multiply and divide are replaced by arbitrary values. Nothing compared there depends on them, and this can only make a proof fail.
- The decoder has more than 400 clauses, and the time of Sail's export grows exponentially with them. So each clause becomes a decoder of its own, and the first that matches wins, as in Sail.
- Functions that only other extensions use are replaced by `assert(false)`. That is not trusted: the proof fails if one is reached.

## Assumptions

| Where | Assumption | Why it holds |
|---|---|---|
| `step` | The invariant `OkIn`, an even PC, no trigger register written, `minstretcfg` 0 | `reset` checks the first state; `inv_out` proves that every step keeps it, and `inv_spec` that the specification's own result satisfies it |
| `step` | A waiting hart holds a WFI, and `nextPC` is the address after it | `wait_out` proves it when the wait starts and while it lasts |
| `step` | An instruction without a clause in the export (arithmetic, jumps, M, FENCE) is legal, retires, and sets the next PC of the specification | `decode` proves the first; `arith` and `jump` the others, for the 32-bit instruction; `../units` that a compressed one does the same as its expansion |
| `step` | The fetch and the data access end as the specification says | `fetch` and `access` compare both with Sail. Where the memory maps differ, the outcome is Wally's. |
| `decode`, `jump`, `arith`, `access`, `fetch`, `chain` | `misa` is 0x40101104, the PC is even, the privilege is M or U, and `mstatus`, `menvcfg` and `mcounteren` have only the bits of this configuration | Part of the same invariant |
| `decode` | The top bit of `vtype.vsew` is 0 | `reset` checks it. Only vector instructions write it, and `decode` proves that none matches. |
| `access` | The word is a legal 32-bit load or store | It selects the case; `decode` proves which words those are |
| `access`, `fetch` | The one word of memory is the one addressed | It holds for an arbitrary address, so for each one. Reading outside it fails an assertion. |
| `enabled` | The extension is one of the enumeration | The encoding has unused values |

## What you have to trust

1. **Everything that `../../cvw-rv32e/README.md` lists for the tools**: yosys-slang, Yosys, and Sail 0.20.3's SystemVerilog backend with the corrections there.
2. **For each part, `cake_lpr` and the translation to CNF** by Yosys and `../../cvw-common/induct.py`. The solvers need not be trusted, except Bitwuzla for the covers. `reset` is not a solver proof; see item 9.
3. **Two of those corrections matter most here.** Without the truncation of sums, a fetch at 0x419FFFFC seems to be inside a memory region. Without arbitrary Booleans, a proof would silently skip compressed instructions and faults.
4. **The changes in `wrap.py`:** registers start arbitrary instead of with Sail's initial value, except for seven that the configuration sets (the step `free registers of Sail` checks this in the netlists), global constants are computed by Yosys, and each module is read once and then connected.
5. **The hand-written Sail:**
   - `step.sail`: `fetch()` returns an input, and `transform_exception_context` asserts that there is no hypervisor extension and does nothing
   - `data.sail`: a load or store traps as an input says, or retires. Every other instruction without a clause in the export retires.
   - `memory.sail`: memory is one arbitrary word
   - `top.sail`, `jump.sail`, `arith.sail`, `access.sail`: they call the official functions
6. **Changes to official text in `extract.py`:** the list of memory regions is unrolled, an access is not split (an assertion checks that it would not be), `translateAddr` keeps only the case without translation (asserted), large functions are divided, the LR/SC reservation is an input, and messages and event reports are dropped.
7. **Two changes to the configuration in `config.py`**, which the stock simulator still accepts: `num_triggers` is 1 instead of 0, because Sail cannot export an empty vector, and the memory regions are copied to separate names. The host interface (HTIF) is off.
8. **`determined.py`**, which builds the question whether the claims leave out a result of Sail, and the reasons in `uncompared.txt`. They decide no claim: if one of them is wrong, a register of Sail could be without a claim, as it was before this check existed.
9. **For `reset`, Sail's interpreter** instead of the export. It is one run, of a function without inputs.

## Where Wally and Sail make different legal choices

The proofs show that the two differ only in the cases below. Section names are those of the RISC-V Privileged ISA manual.

| Case | Specification | Sail | Why both are legal |
|---|---|---|---|
| `mtvec` written with mode 2 or 3 | Mode becomes 0 or 1 | Keeps the old mode | WARL: an implementation may "return any legal value" that depends on the value written and the state |
| `mcause` written with a code that Sail does not support | Bits 30:5 become 0 | Keeps the old value | The Exception Code is WLRL, "only guaranteed to hold supported exception codes" |
| WFI without a pending interrupt | `TakeInt` and `Timeout` are inputs, and `../core` fixes the time | Waits until an interrupt is pending, or a limit is reached | "Implementations are permitted to resume execution for any reason" |
| `mstatus.TW` | As above | 200 steps | The time limit is "implementation-specific" |
| Some accesses to peripherals | See below | See below | Each platform defines its own physical memory attributes |

`mhpmcounter3`–`6` are compared for reads, writes and access rights. What they count is the platform's choice: Sail has no events here.

### Registers of Sail that no program can read here

The specification and the core have no register for these three, because `rv32imc` does not have their extensions. Sail has them, and changes them:

| Register | When Sail changes it | Claim in `step` |
|---|---|---|
| `mtval2`, `mtinst` | Every trap to machine mode sets them to 0 | `keep_mtval2` |
| `mseccfg` | A write to `misa` clears bits 8 to 10, which belong to Zkr and Zicfilp | `keep_seccfg` |

This is not a difference that a program can see: reading any of their CSRs is an illegal instruction in both, which `chain` and `step` prove for every CSR number.
The first versions of these claims said that the registers never change. They were wrong, and the solver refuted them.

### The memory map

`sail.json` has a region for the local memories and one for each device of `config.vh`. `access` compares the two maps for every address, every size, loads and stores, and `fetch` for every address of an instruction. The two accept the same accesses, except for the ones in this table. The list stands in the claims `sail_only` and `wally_only` of `access_equiv.sv`, which hold in both directions, so an access that is listed really differs. Covers show each kind.

| Accepted only by | Accesses | Reason |
|---|---|---|
| Sail | Bytes and halfwords in the PLIC, SPI, PWM and GPIO, and halfwords and words in the UART | A region of Sail cannot limit the size of an access |
| Sail | The rest of the first 4 KiB of the UART, PWM and GPIO, which are smaller | A region of Sail has at least 4 KiB |
| Wally | Everything in the CLINT but the words at offsets 0, 0x4000, 0x4004, 0xBFF8 and 0xBFFC | Sail's CLINT refuses all others |
| Wally | Words at offsets 8 to 0x1F of the PLIC, and a store to offset 4 that sets a reserved bit | Sail has an interrupt generator there. Sail refuses these, and both refuse bytes and halfwords |

Sail answers the five words of the CLINT, and the words at offsets 0 and 4 of the interrupt generator, from registers of its own.
There `access` proves that a load puts the word of that register into `rd` as the specification does with the word from the bus, and that a store changes the register as the address, strobes and data of the specification say.
It does not prove that Wally's CLINT and PLIC hold the same values: at offsets 0 and 4 of the PLIC they do not.

## Not covered

- What multiply, divide and remainder write to `rd`; `../units` proves that
- That a compressed instruction does the same as its expansion; `../units` proves that. `access`, `jump` and `arith` use the expansion.
- The values that peripheral registers return
- Whether Sail's choice of interrupt or trap comes at the same time as the core's; `../core` states when the core may take one
