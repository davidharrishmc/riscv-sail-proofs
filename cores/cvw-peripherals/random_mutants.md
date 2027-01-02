# Planted bugs at places that a program chose: Wally's peripherals

Authors plant bugs where they already looked. Here Yosys chose the places, with its command `mutate`, as the tool `mcy` uses it.
`random_mutants.sh` asks it for 10 changes in each block, one at a time, with the seed 20270102. The seed was written down before the first run, and no place was left out afterwards.

- **What is checked.** The rules that the [README](README.md#results) marks as proved for every run on Wally, with the conditions and the helper invariants of those proofs.
- **Where.** In cells of Wally's RTL on which a rule, a condition or a cover depends, and not in rules, adapters or harness. The block of the UART transmitter is the whole `uartPC16550D.sv`, but the other parts of it can only be chosen where these rules depend on them.
- **Clock pins** would be left out, because the proof has only one clock edge. Yosys chose none.
- **Kinds.** `inv`: the bit is inverted. `const0`, `const1`: it is stuck. `cnot0`, `cnot1`: it is inverted when another bit of the same port is 0 or 1. "constant" marks a pin that has a constant or undefined (x) value already.

RESET: a run from reset breaks a rule, in the step given. INDUCTION: the search found nothing, and the induction fails for these claims (`inv_` is a helper invariant); it may start in a state that no run reaches.
PASSES: the search found nothing and the induction passes. ERROR: a tool failed or was stopped, so there is no result. A search had 1200 seconds, and none reached that limit. The control is the unchanged design in the same search and the same induction.

| Block | Steps of the search | RESET | INDUCTION | PASSES | ERROR | Control |
|---|---|---|---|---|---|---|
| SPI, settings written at rest | 60 | 7 | 0 | 3 | 0 | passes |
| GPIO | 50 | 10 | 0 | 0 | 0 | passes |
| PWM | 20 | 10 | 0 | 0 | 0 | passes |
| PLIC | 45 | 8 | 1 | 1 | 0 | passes |
| UART transmitter | 90 | 2 | 1 | 7 | 0 | passes |

A step is one clock cycle, and for the SPI half a cycle.

**The 11 changes that pass are not explained here.** They may be harmless, or show something that the rules leave out. Nobody has looked at them yet: spi 2, 3, 5; plic 8; uart-send 1, 2, 3, 4, 5, 6, 8.

To repeat it, with the tools on `PATH`: `./random_mutants.sh <work directory>`. It fetches the RTL if it is not there. A block and numbers after the directory run only these places.

## SPI, settings written at rest

| Number | Place | Kind | Result | Claim, or how far the search went |
|---|---|---|---|---|
| control | none | none | PASSES | the search passes all 60 steps |
| 1 | `uncore/spi_apb.sv:197.22-197.56`, $pmux Y[20], on the way to `dut.Loaded` | cnot0 by bit 17 | RESET | `m_register` in step 9 |
| 2 | `uncore/spi_apb.sv:161.9-174.16`, $mux A[0], constant x | const0 | PASSES | the search passes all 60 steps |
| 3 | `uncore/spi_apb.sv:143.19-158.8`, $mux A[7], constant x | inv | PASSES | the search passes all 60 steps |
| 4 | `uncore/spi_controller.sv:174.19-174.32`, $add B[1], constant 0 | const1 | RESET | `m_auto` in step 41 |
| 5 | `uncore/spi_apb.sv:230.37-230.56`, $eq B[4], constant 0 | const0 | PASSES | the search passes all 60 steps |
| 6 | `uncore/spi_controller.sv:298.25-298.46`, $eq A[2], `dut.dut.controller.CurrState[2]` | cnot0 by bit 0 | RESET | `m_half` in step 35 |
| 7 | `uncore/spi_controller.sv:208.22-208.42`, $xor Y[0], on the way to `dut.dut.EndOfFrame` | const1 | RESET | `m_received` in step 37 |
| 8 | `uncore/spi_apb.sv:349.14-349.109`, $eq Y[0], on the way to `dut.dut.ChipSelectAuto` | inv | RESET | `m_end` in step 33 |
| 9 | `uncore/spi_controller.sv:299.23-299.138`, $and Y[0], `dut.dut.controller.EnterDelay` | const1 | RESET | `m_cssck` in step 35 |
| 10 | `uncore/spi_apb.sv:258.18-258.36`, $not A[0], `dut.dut.txFIFO.rempty` | inv | RESET | `m_written` in step 17 |

## GPIO

| Number | Place | Kind | Result | Claim, or how far the search went |
|---|---|---|---|---|
| control | none | none | PASSES | the search passes all 50 steps |
| 1 | `uncore/gpio_apb.sv:111.29-111.79`, $not A[6], on the way to `dut.dut.rise_ip` | const0 | RESET | `m_interrupt` in step 13 |
| 2 | `uncore/gpio_apb.sv:76.19-91.8`, $mux B[1], on the way to `dut.dut.fall_ip` | const0 | RESET | `m_interrupt` in step 13 |
| 3 | `uncore/gpio_apb.sv:95.9-106.16`, $mux B[1], on the way to `dut.dut.iof_en` | const0 | RESET | `m_out` in step 9 |
| 4 | `generic/flop/flop.sv:22.3`, $dff D[30], `dut.dut.input2d[30]` | const1 | RESET | `m_load` in step 8 |
| 5 | `uncore/gpio_apb.sv:75.3`, $dff Q[10], `dut.dut.fall_ip[10]` | const1 | RESET | `m_load` in step 8 |
| 6 | `uncore/gpio_apb.sv:98.28-98.46`, $mux A[28], `dut.dut.output_val[28]` | const1 | RESET | `m_out` in step 9 |
| 7 | `uncore/gpio_apb.sv:111.18-111.103`, $or A[11], on the way to `dut.dut.rise_ip` | inv | RESET | `m_load` in step 8 |
| 8 | `uncore/gpio_apb.sv:99.28-99.46`, $mux B[2], `dut.Data[2]` | const1 | RESET | `m_load` in step 10 |
| 9 | `uncore/gpio_apb.sv:75.3`, $dff Q[23], `dut.Loaded[23]` | const0 | RESET | `m_load` in step 8 |
| 10 | `uncore/gpio_apb.sv:75.3`, $dff Q[31], `dut.dut.iof_en[31]` | const0 | RESET | `m_load` in step 10 |

## PWM

| Number | Place | Kind | Result | Claim, or how far the search went |
|---|---|---|---|---|
| control | none | none | PASSES | the search passes all 20 steps |
| 1 | `uncore/pwm_apb.sv:207.36-207.44`, $not Y[0], `dut.dut.pwmcompareipreg.reset` | inv | RESET | `m_gpio` in step 9 |
| 2 | `uncore/pwm_apb.sv:130.3`, $dff Q[12], `dut.dut.PWMConfig[12]` | inv | RESET | `m_load` in step 9 |
| 3 | `uncore/pwm_apb.sv:146.22-146.58`, $mux B[15], `dut.Data[15]` | const1 | RESET | `m_gpio` in step 10 |
| 4 | `uncore/pwm_apb.sv:202.8-202.57`, $or Y[0], on the way to `dut.dut.PWMDeglitchMux` | const1 | RESET | `m_gpio` in step 7 |
| 5 | `uncore/pwm_apb.sv:177.45-177.93`, $mux Y[7], `dut.dut.PWMCompareXNOR0[7]` | const1 | RESET | `m_gpio` in step 10 |
| 6 | `uncore/pwm_apb.sv:165.3`, $dff Q[10], `dut.dut.PWMCount[10]` | inv | RESET | `m_load` in step 9 |
| 7 | `uncore/pwm_apb.sv:121.27-121.56`, $and Y[0], `dut.dut.PWMConfigWrite` | const0 | RESET | `m_gpio` in step 9 |
| 8 | `uncore/pwm_apb.sv:182.45-182.93`, $mux Y[3], `dut.dut.PWMCompareXNOR1[3]` | cnot1 by bit 14 | RESET | `m_gpio` in step 10 |
| 9 | `uncore/pwm_apb.sv:146.22-146.58`, $mux B[4], `dut.Data[4]` | inv | RESET | `m_gpio` in step 10 |
| 10 | `uncore/pwm_apb.sv:166.19-166.34`, $mux Y[14], on the way to `dut.dut.PWMCount` | cnot1 by bit 18 | RESET | `m_load` in step 11 |

## PLIC

| Number | Place | Kind | Result | Claim, or how far the search went |
|---|---|---|---|---|
| control | none | none | PASSES | the search passes all 45 steps |
| 1 | `uncore/plic_apb.sv:193.43-193.104`, $and Y[0], `dut.dut.irqMatrix[28]` | const1 | RESET | `m_notify` in step 8 |
| 2 | `uncore/plic_apb.sv:128.13-129.84`, $mux B[6], on the way to `dut.dut.intInProgress` | const0 | INDUCTION | `inv_progress`; the search passes all 45 steps |
| 3 | `uncore/plic_apb.sv:193.43-193.104`, $and Y[0], `dut.dut.irqMatrix[123]` | const1 | RESET | `m_notify` in step 8 |
| 4 | `uncore/plic_apb.sv:110.3`, $dff Q[12], `dut.dut.intEn[26]` | cnot1 by bit 6 | RESET | `m_load` in step 10 |
| 5 | `uncore/plic_apb.sv:121.52-121.88`, $mux A[3], `dut.dut.intPriority[3]` | cnot0 by bit 20 | RESET | `m_load` in step 10 |
| 6 | `uncore/plic_apb.sv:237.43-237.66`, $mux S[0], `dut.dut.irqs_at_max_priority[26]` | const0 | RESET | `m_load` in step 12 |
| 7 | `uncore/plic_apb.sv:154.32-158.14`, $pmux B[16], on the way to `dut.dut.intInProgress` | const0 | RESET | `m_notify` in step 13 |
| 8 | `uncore/plic_apb.sv:151.49-151.71`, $shl A[1], constant 0 | const0 | PASSES | the search passes all 45 steps |
| 9 | `uncore/plic_apb.sv:202.7-202.25`, $reduce_or Y[0], `dut.dut.priorities_with_irqs[10]` | inv | RESET | `m_notify` in step 8 |
| 10 | `uncore/plic_apb.sv:92.21-92.54`, $and Y[0], `dut.dut.memwrite` | const1 | RESET | `m_notify` in step 9 |

## UART transmitter

| Number | Place | Kind | Result | Claim, or how far the search went |
|---|---|---|---|---|
| control | none | none | PASSES | the search passes all 90 steps |
| 1 | `uncore/uartPC16550D.sv:143.3`, $dff Q[1], `dut.FCR[1]` | cnot1 by bit 7 | PASSES | the search passes all 90 steps |
| 2 | `uncore/uartPC16550D.sv:223.18-223.73`, $and A[0], on the way to `dut.baudcount` | inv | PASSES | the search passes all 90 steps |
| 3 | `uncore/uartPC16550D.sv:449.3`, $dff Q[0], `dut.txhrfull` | inv | PASSES | the search passes all 90 steps |
| 4 | `uncore/uartPC16550D.sv:455.9-462.12`, $mux A[2], on the way to `dut.txsr` | cnot0 by bit 7 | PASSES | the search passes all 90 steps |
| 5 | `uncore/uartPC16550D.sv:157.9-167.16`, $mux Y[3], on the way to `dut.FCR` | cnot1 by bit 0 | PASSES | the search passes all 90 steps |
| 6 | `uncore/uartPC16550D.sv:235.27-235.75`, $eq Y[0], `dut.baudpulseComb` | const1 | PASSES | the search passes all 90 steps |
| 7 | `uncore/uartPC16550D.sv:136.21-136.49`, $and Y[0], on the way to `dut.thrwrite` | const1 | RESET | `m_written` in step 5 |
| 8 | `uncore/uartPC16550D.sv:159.35-159.46`, $mux A[4], `dut.DLM[4]` | cnot1 by bit 7 | PASSES | the search passes all 90 steps |
| 9 | `uncore/uartPC16550D.sv:424.18-424.62`, $mux Y[2], `dut.nexttxdata[2]` | cnot0 by bit 1 | RESET | `m_frame` in step 79 |
| 10 | `uncore/uartPC16550D.sv:405.22-408.10`, $mux A[0], on the way to `dut.txstate` | const1 | INDUCTION | `inv_mark`; the search passes all 90 steps |
