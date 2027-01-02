# The peripherals of CORE-V Wally compared with designs of others

**What this is.** The rules in the proofs of Wally's SPI, UART, GPIO, PWM and PLIC are our own reading of a manual.
If we misread a sentence, Wally and the rules can agree and both be wrong. So the same rules are checked here on designs that other people built for the same manual.

**Result.** The complete run passed on x86-64 Linux on 2027-01-01 (UTC), from an empty directory, with the files of commit `fa503a9` of this repository: 256 of 256 jobs, and nothing failed. Only README files changed since.
We found no rule that misreads its manual. We found two known errors of Wally's SPI, both for settings written while bytes are still being sent: chip select moves too early, and the first received bit of a byte can be wrong. We also found a number of departures of the other designs.

**What these checks missed.** The simulations here had passed on RTL with the second error. They never wrote a setting between two frames that follow without a pause, and the proof covers only settings written at rest. Reading the code found it.
The simulations now include that case, but for such writes they remain random tests. Other errors in this part of the SPI could still be missed.

**What it is not.** These comparisons are neither Theorem 1 (RTL vs. One-Step) nor Theorem 2 (One-Step vs. Sail) of a core. Sail does not describe these peripherals.
A rule that all sides read wrongly in the same way would not be found.

**Author.** An AI (Claude, from Anthropic) wrote the rules, the scripts and this text under the direction of a human. Another AI agent reviewed them and repeated the run. No outside expert has.

## Results

*Proved for every run* means: from reset, for a run of any length, with any input and any software that meets the conditions.
The method is induction, and a second solver repeated it with a certificate that a verified checker (`cake_lpr`) accepted.
*Simulated* means random software and random inputs. This is a test, not a proof.

| Peripheral and part | Other design | Rules on the other design | The same rules on Wally |
|---|---|---|---|
| SPI, settings written at rest | SiFive | **proved for every run**, with 5 switches | **proved for every run** |
| SPI, settings written during a frame or at the end of a hold | SiFive | simulated, passes | simulated, **fails**: known error, chip select ([issue](https://github.com/openhwfoundation/cvw/issues/2271), [proposed fix](https://github.com/openhwfoundation/cvw/pull/2272)) |
| SPI, settings written between two frames that follow without a pause | - | not run | simulated, **fails**: known error, first received bit (no issue, [proposed fix](https://github.com/openhwfoundation/cvw/pull/2272)) |
| GPIO | SiFive | **proved for every run** | **proved for every run** |
| PWM | SiFive | **proved for every run**, with 2 switches | **proved for every run** |
| PLIC, 14 sources, 2 contexts, 3 bits of priority | Rocket Chip | **proved for every run** | **proved for every run** |
| UART registers, FIFOs, interrupts | OpenCores | **proved for every run**, under many conditions | by another proof (a) |
| UART transmitter, bits on the line | OpenCores | **proved for every run** | **proved for every run** |
| UART receiver, bits on the line | OpenCores | **proved for every run**, for a line within limits | by another proof (a) |
| UART receiver and transmitter with the divisor and the synchronizer | OpenCores | simulated only | not run here |
| UART, whole | PULP `obi_uart` | simulated only, weak evidence | not run here |

(a) The proof of Wally's peripherals, which is not in this directory and not published yet, shows that Wally's RTL obeys the same rules files. Nothing here repeats it.

A *switch* turns one rule into what the other design does, because it departs from its manual there. That rule is then **not** tested by the other design. Each switch is listed below.

## What was compared

| Design | Repository | Branch | Commit | Date | Licence |
|---|---|---|---|---|---|
| CORE-V Wally | [openhwfoundation/cvw](https://github.com/openhwfoundation/cvw) | of [pull request 2237](https://github.com/openhwfoundation/cvw/pull/2237) | `a1300ffbe57fa371a5d5d10d5b79b821bc2f4304` | 2026-12-30 | Apache-2.0 WITH SHL-2.1 |
| SPI, GPIO, PWM of SiFive | [chipsalliance/rocket-chip-blocks](https://github.com/chipsalliance/rocket-chip-blocks) | `main` | `f8c7fddbd7639b15fefc968af59fcc4a8f7df73b` | 2025-03-30 | Apache-2.0 |
| PLIC | [chipsalliance/rocket-chip](https://github.com/chipsalliance/rocket-chip) | `master` | `55bcad0f59436de98ea510334121de8546b9e9d7` | 2026-06-02 | Apache-2.0 and BSD-3-Clause |
| UART 16550 of OpenCores | [olofk/uart16550](https://github.com/olofk/uart16550) | `master` | `dbc4d72fd5d12423cce84a3520900b3d79bfcd9b` | 2024-04-09 | LGPL-2.1-or-later |
| `obi_uart` of PULP | [pulp-platform/obi_peripherals](https://github.com/pulp-platform/obi_peripherals) | `main` | `d8454a28d984e1422d3a6738543703cba915dd91` | 2026-08-24 | SHL-0.51 |

Wally is the configuration rv64gc. None of this RTL is copied here: `fetch.sh` gets it by commit, and also the libraries that it needs. It is not changed, with one exception:
`job.sh` takes the `$write` out of Wally's `uartPC16550D.sv`, which prints each character that is sent during a simulation and is no hardware.
The SiFive blocks and the PLIC are written in Chisel. `generator/` makes SystemVerilog from them, and the run checks its checksum. `fetch.sh` has the commits of the libraries.

| Manual | Version |
|---|---|
| SPI, GPIO, PWM | SiFive [FU540-C000 Manual](https://sifive.cdn.prismic.io/sifive/d3ed5cd0-6e74-46b2-a12d-72b06706513e_fu540-c000-manual-v1p4.pdf) v1p4, SHA-256 `0053c7781703724e0dc36353062b56de8c0bb2eb3e65d60ad20a87bb1b40188f` |
| UART | National Semiconductor [PC16550D data sheet](https://www.scs.stanford.edu/10wi-cs140/pintos/specs/pc16550d.pdf), June 1995, SHA-256 `4d6b3c2f74f013e416be87cccf8d68b0e1858872e2b4bfcf8e5a2b9b3920e49a` |
| PLIC | [RISC-V PLIC specification](https://github.com/riscv/riscv-plic-spec) 1.0.0, commit `f8ec1b7e9b1a92c34af8e0ab7eb33838813785a3`, 2023-03-12 |

| Tool | Version in the reported run |
|---|---|
| Yosys and yosys-smtbmc | 0.71+34, commit e419c4eef |
| yosys-slang | commit fc131711d4e8, with slang 12.1.0 |
| Bitwuzla | 0.9.1 |
| CaDiCaL | 2.1.3 |
| `cake_lpr` | commit 2f20b1486c7c, 2026-12-15 |
| Verilator | 5.054 (`install-tools.sh` installs 5.055 devel, which was not used here) |
| Java, sbt, Scala, Chisel, firtool | OpenJDK 21.0.12.1, 1.10.7, 2.13.16, 6.7.0, 1.62.1 |

## Running it

Install the tools with `../../install-tools.sh`, and Java 11 to 21 and a C++20 compiler. Then, with an empty directory:

```sh
./run.sh ~/peripheral-work
```

It fetches and generates the designs, runs 256 jobs, and ends with `ALL STEPS PASSED` only if each of them passed. The reported run took 12 minutes with 3 jobs at a time, 0.7 core-hours of CPU time, and at most 4.3 GB for one process.
`./run.sh ~/peripheral-work '^prove spi'` runs only the jobs whose line matches.

The files: `<block>/<block>_rules.sv` (for the SPI `spi_manual.sv`, for the lines of the UART `uart_line_rules.sv` and `uart_receiver_rules.sv`) has the rules with the sentences of the manual.
`*_wally.sv` and `*_sifive.sv` are adapters for the bus. `*_inv*.svh` has helper invariants, which the solver checks too, so they need no trust. `*_covers.svh` has the cases that must be reached.

## The rules, and what each side does

*Rules* are what the manual promises. *Helper invariants* only help the induction; their number depends on how a design stores its state.

| Block | Rules on Wally | Helper invariants | Rules on the other design | Helper invariants |
|---|---|---|---|---|
| SPI | 18 | 55 | 18 | 104 |
| GPIO | 3 | 13 | 5 | 16 |
| PWM | 3 | 9 | 4 | 20 |
| PLIC | 3 | 9 | 4 | 33 |
| UART registers | - | - | 11 | 124 |
| UART transmitter | 4 | 47 | 4 | 34 |
| UART receiver | - | - | 5 | 67 |

Where the numbers of rules differ, these are the rules that only one design has:

- `m_bus`, on the SiFive blocks and on Rocket Chip's PLIC: each request on their bus, TileLink, gets its answer in time. Wally's bus, APB, has no such answer.
- `m_each`, GPIO of SiFive: one interrupt for each pin. Wally has one for all pins, which both sides compare.
- `m_answer_short`, SPI on Wally: answers shorter than 8 bits. The switch `KNOWN_SHORT` takes it out on SiFive. So 17 of the 18 rules are the same.
- `m_notify_late`, PLIC: checked on Wally only. It says something on Wally alone; on Rocket Chip it is in the list but always true. See below.
- `m_break` on OpenCores and `m_pin` on Wally, UART transmitter: a break, and on Wally loopback, at the pin.

| Rule | Manual | Wally | The other design |
|---|---|---|---|
| **SPI.** Every byte goes out once, in order, with the chosen length, bit order, polarity and phase | 16.4, 16.5, 16.10, 16.11 | proved | proved |
| The right CS pin is active; AUTO releases it after each frame | 16.6 to 16.8 | proved | proved |
| HOLD keeps CS active until csmode or csid changes, or csdef changes that pin | 16.8 | proved | proved, but it also lets go when csdef changes another pin |
| Delays cssck, sckcs, intercs, interxfr | 16.9 | proved | proved, but in AUTO it adds interxfr to sckcs |
| Answers arrive once and in order | 16.12 | proved | proved for 8 bits; shorter ones are not aligned |
| Interrupts at the watermarks | 16.13 to 16.15 | proved | proved |
| A new setting waits until the frame is complete | 16.1 | **no**, two known errors, see below ([issue](https://github.com/openhwfoundation/cvw/issues/2271), [proposed fix](https://github.com/openhwfoundation/cvw/pull/2272)) | simulated |
| **GPIO.** All registers of Table 104 without pue and ds, pins, interrupts | 17 | proved | proved |
| **PWM.** Count, scale, one-shot, compare, center, gang, sticky, deglitch, interrupts | 14 | proved | proved, except two rules |
| **PLIC.** Gateway, pending bits, priorities, threshold, claim, completion, notification | all | proved | proved |
| **UART.** Registers, FIFOs, trigger, timeout, line status, modem status, interrupt priority | 8 | (a) | proved under the conditions |
| Frames on the line | 8.1 | proved | proved |
| Sampling, parity, framing, break | 8.1, 8.4 | (a) | proved for the limits below |

## UART against OpenCores uart16550

**The register rules agree in every run that meets these conditions.** Each has a name in `uart/uart_oc_compare.sv`:

- **Distance** (`req_apart`, `req_event_rx`, `req_event_tx`, `req_race`). No access comes within 5 clock cycles of another access, of a change of a modem pin, or of a serial event, such as a character that arrives or leaves, or a timeout.
  *Software cannot guarantee this*, because it does not know when a character arrives. The condition is there because the two designs need different numbers of cycles. **Wally's own proof does not need it.**
  It also leaves out the short time in which only one of the two has ended its FIFO timeout, or its delay of THRE. Two rules, `thm_time` and `thm_window`, limit this time: one baud pulse for the timeout, 8 for THRE.
- **No overrun** (`req_overrun`). An overrun is assumed away in the proof. Simulation compares it: the overrun bit agrees, but what the FIFO then gives differs.
- **Order of use** (`req_setup`, `req_ready`, `req_format`, `req_empty`, `req_full`, `req_test`). Software writes FCR, LCR and the divisor first. It changes the format only at rest, does not read an empty FIFO or write a full one, and does not write LSR and MSR.
- **Departures of OpenCores** (`req_dep_*`), which the comparison therefore does not test:
  - it has no 16450 mode; interrupts stay after the FIFOs are cleared, or after a higher trigger level, while characters wait;
  - MCR reads as 0; loopback differs;
  - a read of IIR, LSR or MSR while DLAB = 1 clears nothing;
  - the second of two characters with errors in a row is lost for the line status interrupt;
  - after a read of IIR has ended the THRE interrupt, a write of IER that sets its bit again acts differently;
  - both edges of RI set TERI, so RI is constant here;
  - THRE has no delay for a byte that was written while another one was being sent;
  - bit 7 of LSR is not compared.
- **Two cases of the FIFO timeout** (`req_case_a`, `req_case_b`), where 16550 designs differ:
  - *Case A.* Characters wait, four character times pass while IER0 = 0, another character arrives, and then software sets IER0. Wally raises the timeout interrupt at once. OpenCores waits again for four character times.
    The data sheet does not say what the timer does while IER0 = 0. Other 16550 designs and models exist with each behaviour. We do not call one of them wrong.
  - *Case B.* The timeout interrupt has occurred, software clears IER0, a character arrives, and software sets IER0 again. Wally shows the interrupt again, OpenCores waits again.
    Here the data sheet favours Wally, but does not settle the case. It says in 8.11 C: "When a timeout interrupt has occurred it is cleared and the timer reset when the CPU reads one character from the RCVR FIFO."
    But these sentences are introduced by "When RCVR FIFO and receiver interrupts are enabled", and 8.12 says for IER0 = 0: "There is no trigger level reached or timeout condition indicated in the FIFO Polled Mode".

  Only the write that sets IER0 in these two cases is excluded, and nothing wider. The job `random cases` shows that both cases happen and that the designs then differ.

The rules take from inside the core when a character has arrived or is loaded for sending. The next two comparisons are about that part.

**Transmitter.** Both designs send the frames of the rules in every run: each character that was written, once, in order, in all 64 formats, and nothing else.
The first start bit comes at most 3 baud pulses after the write or the last stop bit. The data sheet has no number for this.
Conditions: no more characters than the FIFO holds, and the format changes only when all is sent. For Wally, which runs here with all its registers, the FIFOs also stay enabled and are not cleared.
On OpenCores this is the transmitter alone.

**Receiver.** In every run, OpenCores and the rules get the same characters and error flags, and these are what was sent, if the line stays within these limits. 16 baud pulses are one bit:

- each edge comes at most 6 pulses early or late, measured from the start bit;
- the next start bit comes at most 4 pulses early;
- a false start bit is at most 8 pulses long;
- a break lasts at least a whole word with all its stop bits;
- after a stop bit of 0, the line rests for one character, and such a character has another bit that is 1.

One pulse beyond any of the first four limits fails in simulation. **The divisor and the synchronizer are not in this proof**: the line enters behind the synchronizer, and the baud pulses come at any time.
Two differences: for a break OpenCores sets the break flag only, without the framing error. After a stop bit of 0 it waits for a 1,
while the data sheet says that the receiver "will try to resynchronize", which Wally does.

**Simulation of the whole core.** In 1,200 random episodes, 3 show a difference. All three come after a read of RBR in exactly the cycle in which a character arrives, which happened in 15 episodes. From its source, OpenCores then has two faults:
the received-data interrupt stays away although the FIFO is at its trigger level, and the error bits of the character that was read stay in the FIFO for a later one. The condition on the distance excludes this in the proof.

**PULP obi_uart** was only simulated with the register rules. With its departures switched off, 1,200 random episodes show no difference.
Only 4 of 13 planted misreadings are seen in this setting, so this is weak evidence. [obi_uart.md](obi_uart.md) lists the departures.

## SPI against SiFive

**Both controllers obey the 17 rules that they share in every run in which settings are written at rest.** At rest means that all bytes are sent and the delays have passed. More conditions, for both:
csmode is not 1 (reserved); the protocol is single and the length is 1 to 8 bits; txdata is not written when its FIFO is full, and its reserved bits are 0;
the receive FIFO does not overflow; the watermarks are at most 7; no reserved register is written; the device changes MISO only at the edges for that.
For SiFive, sckdiv is at least 2; for Wally any value.

The proof on SiFive also needs five switches. Each names what SiFive does **not** test:

| Switch | What SiFive does | Rule that SiFive does not test |
|---|---|---|
| `KNOWN_INTERXFR` | in AUTO it also waits interxfr before sckcs | with interxfr above 0, that the delay before CS is released is sckcs alone (16.9) |
| `KNOWN_SHORT` | a received value shorter than 8 bits is not aligned | left aligned for the most significant bit first, right aligned otherwise (16.12) |
| `KNOWN_HELD` | ignores a new sckdiv or sckmode in HOLD and OFF until CS is released | that these settings act there at rest |
| `KNOWN_OTHERPIN` | a write of csdef that changes another pin also ends a hold | "A write to csdef changes the state of the selected pin" (16.8) |
| `KNOWN_RELEASED` | takes over new settings only when it is idle and no byte waits | a byte or a setting that is written directly after software ends a hold |

Traces of the last one are in `expected/spi.txt`: a new sckdiv that the next frame does not use (case 0),
a wrong CS between two frames after csid changed (cases 1 and 3), and CS that becomes active already during sckcs and intercs after csdef changed (case 2). If software waits, all is as the manual says (case 4).

**Known error of Wally: a write of csid or csdef while a byte is being sent changes chip select at once.** The device then loses the end of the byte, and another device may see the rest.
The manual says in 16.1: "Hardware interlocks ensure that the current transfer completes before mode transitions and control register updates take effect."
SiFive's controller completes the byte. Other settings written during a frame also act at once on Wally.
This is [cvw issue 2271](https://github.com/openhwfoundation/cvw/issues/2271) (SPI: a write of csid or csdef during a frame moves chip select before the byte is complete),
and [pull request 2272](https://github.com/openhwfoundation/cvw/pull/2272) (SPI: finish the frame in flight before new settings take effect) is a fix for csid, csdef, csmode, sckmode and sckdiv. Neither was closed or merged on 2027-01-01.

**Known error of Wally: the first received bit of a byte can be wrong.** This needs sckdiv = 0, CS that stays active (HOLD or OFF), interxfr = 0, and a byte that waits.
If csmode, csid, csdef or interxfr then changes in the cycle after a byte has ended, the first bit that is received for the next byte is the last bit of the byte before.
It has no issue of its own. [Pull request 2272](https://github.com/openhwfoundation/cvw/pull/2272) has a fix for it since commit `a6be9d234`, which was not merged on 2027-01-01.
The proof does not show it, because it holds for settings written at rest.

A smaller difference: when a write of csmode ends a hold and sckcs is 1, CS is released on Wally half a period of SCK after the last sampling edge, and on SiFive one and a half (`expected/release.txt`).
So Wally leaves out sckcs here. SiFive follows the manual.

**The RTL of pull request 2272**, merged with 2237, at commit `a6be9d234cd2e2a1ea31388e7f2d49339e382848`, was run apart from the above. At rest all rules are proved for every run.
In random simulation with settings written during a frame, writes of csid, csdef and csmode give no failure in 2,000 episodes each, while without the fix most episodes fail. Nor do writes of sckmode in AUTO.
These writes come between the first edge of a frame and a few edges before its last one. Until 2027-01-01 no check wrote between two frames that follow without a pause, and the simulations followed only one byte in each episode.
So they passed on an earlier commit of the pull request that still had the error of the first bit. Reading the code found it.
Now the jobs with `-gap` also write csid, csdef, csmode and delay1 there, and every simulation follows one byte after the other: no failure in 2,000 episodes each. With the line of the fix taken out, each of the four fails, in 25 to 131 episodes.
**This is random simulation and no proof**, so a case that is rarer than these can still be missed.
sckdiv gives none if it is written at least two edges of SCK before the end of the frame. A new sckmode acts on bytes that already wait in HOLD and OFF, which is intended.
The release at rest without sckcs is as before.

Not compared: dual and quad lanes, the flash interface, and lengths 0 and 9 to 15. The manual allows length 0. Wally sends 16 bits for it, and says so in `spi_apb.sv`.

More departures of SiFive: watermarks have 4 bits; a write of txdata with bit 31 set is ignored; sckdiv 0 and 1 do not work.

## GPIO against SiFive

**Both obey the rules in every run.** Condition for SiFive (`own_known`): software uses only the registers of Table 104 without pue and ds. Wally needs no condition.

- Wally has no pue (0x10) and ds (0x14), although Table 104 lists them.
- A hardware function drives the output and input enables on SiFive. Wally leaves them to output_en and input_en. The manual allows both.
- SiFive's interrupts come one cycle later, and its synchronizer has one more flop. The manual gives no number of cycles.

## PWM against SiFive

**Both obey the rules in every run**, SiFive with two switches. Conditions for SiFive: only registers that the manual names (`own_known`), reserved bits are 0 (`own_reserved`), pwms is not written (`own_pwms`),
and software writes the compare registers before it uses them (`own_setup`). Wally needs no condition.

| Switch | What SiFive does | Rule that SiFive does not test |
|---|---|---|
| `KNOWN_CENTER` | in the second half of a cycle in center mode, neither pwmsticky nor pwmdeglitch acts | "The pwmsticky bit disallows the pwmcmp`X`ip registers from clearing if they are already set" (14.8) in that half |
| `KNOWN_CARRY` | without pwmzerocmp, a one-shot runs 131,072 steps instead of 65,536, and never ends with scale 15 | "The counter will run for one PWM cycle" (14.12), when the cycle ends by the carry of pwms |

Traces are in `expected/pwm.txt`. Also, SiFive ignores a write of pwms, which Table 72 lists as read and write. So its writes are not tested either. Its interrupts come one cycle later.

## PLIC against Rocket Chip

**Both obey the same rules in every run, for 14 sources, 2 contexts and 3 bits of priority.** Wally connects 8 of the 14 sources (3, 6 and 9 to 14), and only these can request there. This says nothing about other sizes.

**Why the numbers of properties differ.** The run checks 37 properties on Rocket Chip and 12 on Wally. Both claim the same rules:

- `m_load`: every read, and so every claim, gives the value of the rules;
- `m_notify`: the interrupt to each context is that of the rules;
- `m_notify_late`: on Wally, in the cycle after a claim, the interrupt may still be there for one cycle too long, and is never missing. `m_notify` is not checked in that cycle.
  The specification allows this: "The value in an interrupt notification is only guaranteed to hold an EIP value that was valid at some point in the past". Rocket Chip has no such cycle, so there the rule is always true.

`m_bus`, on Rocket Chip only, is about its bus and not about the PLIC. The other 33 properties on Rocket Chip and 9 on Wally are helper invariants. Rocket Chip has more because it keeps each priority in a register of its own, so 14 of them say the same of 14 registers.

The decision of Rocket Chip is registered once more than that of Wally. The parameter `LATE` of the rules allows this cycle.

Conditions for Rocket Chip: software first writes all priorities, enables and thresholds; it uses offsets below 0x400000 (`own_range`);
a completion has an ID of at most 15 (`own_id`) and is not for an enabled source that was not claimed (`own_complete`). Wally needs none of them. They come from four differences, with traces in `expected/plic.txt`:

1. *After reset*, the priorities, enables and thresholds of Rocket Chip have no defined value, and those of Wally are 0. Specification 1.0.0 does not mention reset or an initial value at all. So this is a **choice** that it leaves open.
2. *A completion for a source that waits and was not claimed.* Rocket Chip's gateway then sends a second request, without a completion after the claim. Wally's does not.
   The specification says "The PLIC does not check whether the completion ID is the same as the last claim ID for that target", and "The gateway will only forward additional interrupts to the PLIC core after receiving the completion message." We cannot decide which one is meant here.
3. *A completion with an ID that does not exist.* Rocket Chip looks at 4 bits, so ID 26 completes source 10. This is a **departure**: "If the completion ID does not match an interrupt source that is currently enabled for the target, the completion is silently ignored."
4. *Offsets from 0x400000* reach the registers below again on Rocket Chip. On Wally they read as 0. They belong to contexts that do not exist.

## Would a misreading have been found?

We planted errors in the rules, mostly the opposite reading of a sentence. Simulation finds each from reset. Then the proof must fail too.

| Rules | Planted | Seen in simulation | The proof fails too |
|---|---|---|---|
| SPI | 23 | 23 on SiFive; 22 on Wally | 22 on both. The other, `interlock`, is about writes during a frame, which the proof leaves out. On Wally that rule fails without a planted error |
| GPIO | 13 | 13 on both | 13 on both |
| PWM | 16 | 16 on both | 16 on both |
| PLIC | 12 | 12 on both | 12 on both |
| UART registers | 13 | 13, two of them only with overruns | 11. `lsrread` and `ovr` are about the overrun, which the proof assumes away |
| UART transmitter | 11 | 11 on both | 11 on both |
| UART receiver | 12 | 12 | 12 |

A proof that fails shows only that the induction does not go through. The run from reset in simulation shows that the error is real.

**Errors in Wally's RTL, at places that Yosys chose.** `random_mutants.sh` planted 50 of them, 10 in each of the five blocks that are proved for every run on Wally. 37 break a rule in a run from reset, 2 only the induction, and 11 pass and are not explained yet.
[random_mutants.md](random_mutants.md) lists every place. `run.sh` does not run this.

**Adapters.** An error in an adapter could hide a difference. We planted 31 errors in them. 27 are seen. The other four are wrong byte strobes: `spi_apb`, `gpio_apb`, `pwm_apb` and `plic_apb` ignore `PSTRB` and expect word accesses.
The Wishbone side of uart16550 has a proof of its own, with three planted errors.

**Conditions.** A condition can make a proof empty. So for each condition there are covers: cases next to it that must still happen, such as a write to an idle transmitter, or a timeout interrupt that is taken and cleared. The run fails if one is not reached.

## What is not proved, and what is weak

- No rule is checked for what its manual does not say. Rules marked "own" in the files are our choice.
- Everything that the table under "Results" marks as simulated.
- Bits on the lines of the UART together with the divisor, and the accuracy of the baud rate.
- Overrun of the UART, and accesses near a serial event, on OpenCores.
- Each design has one clock here, and one reset at the start. Unknown values (X), synthesis and physical timing are not covered.
- The TileLink blocks get one request at a time, of a whole word.
- Chisel's generator is trusted for the SystemVerilog, and Yosys with yosys-slang for reading it. The certificates do not cover the step from SystemVerilog to the formula.
- Wally at the commit above is an open pull request and not a release.
- We report the departures of other designs here only to say what was compared. We did not report them to their projects.
