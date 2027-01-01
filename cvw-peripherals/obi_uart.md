# Departures of PULP obi_uart

These were switched off in the random simulation of `obi_uart` (commit `d8454a28d984e1422d3a6738543703cba915dd91`), so the simulation does not test these rules. They are measured against the PC16550D data sheet.
All were seen in simulation, except where the text says that they come from the source.

- A framing error is never reported.
- The line status interrupt and the modem status interrupt last one cycle.
- THRE stays 1 after the first byte is written, and has no delay. A read of IIR does not end the THRE interrupt.
- The trigger level acts one character late.
- The timeout comes 3 bit times early, and a new character ends a timeout interrupt.
- Bit 2 of LCR (number of stop bits) is inverted.
- The scratch register reads as 0.
- Divisor 1 does not run.
- An old parity error remains after parity is switched off.
- A read of MSR while DLAB = 1 clears nothing.
- From the source only: a read of LSR does not seem to clear the error bits.

Not run: break, loopback, clearing of the FIFOs, overrun.
