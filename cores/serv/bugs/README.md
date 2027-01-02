# Errors of SERV that the proof found

SERV f200eb2e with mdu 8016099f, both unmodified, width=1, compressed=1, with_csr=1, MDU=1.
`rtl/run.sh <new directory>` shows 1 to 10 and both observations in simulation, each next to a control or the right value. Reported to the authors of SERV on 2026-12-31, with the approval of the maintainer: 2 ([#189](https://github.com/olofk/serv/issues/189)), 3 ([#188](https://github.com/olofk/serv/issues/188)), 7 ([#187](https://github.com/olofk/serv/issues/187)) and 9 ([#186](https://github.com/olofk/serv/issues/186)). Error 10 followed on 2027-01-01 ([#190](https://github.com/olofk/serv/issues/190)).
Others had already reported 1 ([#175](https://github.com/olofk/serv/issues/175), fix proposed in [#184](https://github.com/olofk/serv/pull/184)), 4 ([#179](https://github.com/olofk/serv/issues/179), fix proposed in [#180](https://github.com/olofk/serv/pull/180)) and 5 ([#173](https://github.com/olofk/serv/issues/173), fix proposed in [#174](https://github.com/olofk/serv/pull/174)).
On 2027-01-01 these three issues were open, and the fixes were not merged. The issue of 5 shows only the forms that should not write; the same cause also covers CSRRS and CSRRC with a mask that is not 0 and does not have bit 7.
6 and 8 were not reported. Error 10 was found later than the others, by the independent review of this proof. Another agent searched the tracker for it on 2027-01-01, before it was reported, and found no report.

What the author of the proof knows about these reports: another agent searched the tracker, and passed on the numbers, the titles and what is said here. The author did not open them.
The numbers are those in `../proof`. Below them are two observations that are not counted as errors.

| # | What happens | What is right | Effect on the statement |
|---|---|---|---|
| 1 | MRET clears bit 1 of `mepc`. A return to a halfword address runs the 16-bit instruction before it again. | The program continues at `mepc`. | MRET with `mepc[1]` = 1 is not covered. |
| 2 | An interrupt on MRET, or on a CSR instruction for `mepc` or `mtval`, jumps to the address in `mtval`. So does one on some words that SERV does not know: simulated for SRET and 0xffffffff. | It jumps to `mtvec`. | Interrupts on these instructions, and on all illegal instructions, are not covered. |
| 3 | An interrupt on a CSR instruction for `mstatus` loses MIE: interrupts stay off after the handler. So does one on `csrr x6, cycle`, a CSR that SERV does not have but takes for `mstatus`. | MIE returns with MRET. | The same. |
| 4 | An interrupt on ECALL gives `mcause` 0x8000000F. | 0x80000007. | The same. |
| 5 | Reading `mie` gives 0. CSRRS and CSRRC then also lose MTIE. | It returns MTIE. | Only accesses to `mie` whose result does not depend on its old value are covered. |
| 6 | `div_ready` of the MDU has no reset. A reset in the cycle in which a division finishes, or a 1 at power-up, breaks the first instruction or stops the core. | Reset always gives the same start. | Assumption `env_divreset`. |
| 7 | FENCE reads the data bus at an address from a register. FENCE.I reads too, and traps if fields that are to be ignored make the address odd. | No access and no trap. | The read is allowed, and has no effect on the registers. Only FENCE.I with all other fields 0 is covered. |
| 8 | Smaller differences in CSRs, below. | | Listed as differences from Sail. |
| 9 | If the instruction memory answers in the cycle of the request, a CSR write before it loses its top two bits. | It writes all 32. | Assumption `env_iack`. The documentation of SERV that was read does not exclude such a memory. |
| 10 | If an interrupt is taken instead of an instruction that writes `mie`, the write still takes effect. | The interrupted instruction changes nothing. | Interrupts on accesses to `mie`, and to a CSR that SERV takes for it, are not covered. |

Number 10 in detail. All of this was simulated on the unmodified RTL, with MTIE = 1 before, and the interrupt on the instruction. With NOP and with `csrw mscratch, x0` instead of it MTIE stays 1.

- `csrw mie, x0`, `csrrw x6, mie, x0` and `csrrc x6, mie, x5` with bit 7 set in x5: MTIE is 0 when the handler starts.
- `csrr x6, mie` too, but that is a result of error 5: the instruction writes back the 0 that it read.
- If the handler returns to the interrupted instruction, `csrw mie, x0` clears MTIE anyway. Then the only error is that the handler sees 0.
- It matters if the handler does not return there, for example because it switches to another task. In `rtl/run.sh` the other task then gets no more timer interrupts, although the line stays high.
- It also matters for code that saves and restores `mie`: `csrrw x6, mie, x0`, later `csrw mie, x6`. After the handler the first instruction runs again, reads 0, and MTIE stays 0 after the second. On the unmodified RTL error 5 loses MTIE in this sequence even without an interrupt.
- It is an error of its own. In a copy of the RTL in which `mie` can be read, which is not the RTL of this proof, the sequence works without an interrupt and still fails with one, and `csrr x6, mie` is right. So it would remain after a fix of 5 alone.

Number 8 in detail. Simulated: `mtval` is not 0 after an interrupt; `mstatus.MIE` has no reset; software cannot write MPIE, and MRET leaves it unchanged.
By reading only: `mtvec[1:0]` and `mepc[0]` are stored and read back; `mcause` has only bits 31 and 3:0; WFI is taken for EBREAK. This one is simulated, in `../proof/core/needed.py`.

**Observation A.** At a halfword address SERV always fetches the next word too, also if the instruction there has only 16 bits. So a 16-bit instruction in the last halfword of a memory makes it ask for a word beyond the end. If nothing answers there, SERV stops for good. If a device is there, the read can have an effect in it.
Simulated on the unmodified RTL, with C.J in the last halfword (`last16` in `rtl/run.sh`); the control is a 32-bit JAL in the last word.
It is not counted as an error, because the ISA allows extra fetches from memory where a read has no side effect. It is worth knowing for two reasons: a core can hang at the end of its memory, and the map of a system has to keep the next word free of devices. We have not reported it, and nobody has searched the tracker for it.

**Observation B.** An instruction for a CSR that SERV does not have reads and changes another CSR. SERV looks only at bits 6, 2, 1 and 0 of the address. A read and a write of each of the 4,096 addresses in simulation showed the same for all addresses that agree in these bits. (`rtl/run.sh` has only the 19 below.) SERV's author knows and accepts this, to save area ([comment](https://github.com/olofk/serv/issues/133#issuecomment-2306928806)). So it is not counted as an error here.
It is still against the ISA for `misa`, `mvendorid`, `marchid`, `mimpid`, `mhartid`, `mip`, `mcycle`, `minstret` and others, which must be readable in every implementation. Zero would be allowed for most of them. That `misa` reaches `mtvec` is not reported or documented, as far as the agent that searched the tracker found. The statement says what each such instruction does in SERV, and goes on after it. But these steps are proved against our description only, and not against Sail ([details](../README.md#csrs-that-serv-does-not-have)).

Simulated on the unmodified RTL, each with a read and a write, and with `mscratch` as the control (`rtl/run.sh`):

| CSR in the instruction | CSR of SERV that it reads and writes |
|---|---|
| `misa`, `mideleg`, `mvendorid`, `mimpid`, `mconfigptr`, `time` | `mtvec` |
| `mip` | `mscratch` |
| `mcycle`, `mstatush`, `mcountinhibit`, `pmpcfg0`, `pmpaddr0`, `cycle` | `mstatus` |
| `marchid`, `minstret`, `medeleg`, `instret` | `mstatus` and `mcause`. A read gives the OR of both |
| `mcounteren` | `mie` and `mcause` |
| `mhartid` | `mie`. It reads 0 |

`medeleg`, `mideleg` and `mcounteren` should raise an exception here, because SERV has only machine mode. So should a write to `mvendorid`, `marchid`, `mimpid`, `mhartid`, `mconfigptr`, `cycle`, `time` and `instret`, which are read-only.

Four results can surprise a program. All are simulated, and the controls with `mscratch` are right.

- **`csrw misa`, and then a trap:** the trap goes to the value written, and not to the handler.
- **`csrr` of `mhartid` clears MTIE.** The timer interrupt stays off until software sets it again. The reason is error 5: the instruction writes back the 0 that it read.
- **`csrr` of `marchid`, `minstret` or `instret` can set MIE.** It writes back the OR of `mstatus` and `mcause`. If `mcause` is 11, as after ECALL, interrupts are on afterwards, for example inside the handler.
- **`csrr` of `misa` returns the address of the trap handler,** which a program can take for a list of extensions.

SERV has no illegal-instruction exception. Its README says so, and the statement ends at such an instruction.
