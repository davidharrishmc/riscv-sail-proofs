#!/usr/bin/env python3
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Show that what the statement leaves out or assumes because of an error of SERV is needed.

Usage: needed.py <output directory> <serv rtl directory> [jobs] [case...]

Takes back one exclusion or assumption at a time, and runs a small program on the unmodified RTL with the theorem beside it, in the simulator
of Yosys.  A claim (thm_*) has to fail, and no assumption (env_*).  The control runs the program with the statement as it is: nothing may fail.
The table of README.md, in serv_rows.sv, decides where the claim ends.  In the runs without an exclusion serv_priv.sv decides it instead, and the
claims that the two agree (thm_covered, thm_live) are taken out, because they would fail each time.
For an assumption, the control run keeps it, and a third run shows that the run that breaks the claim is one that the assumption leaves out.
Every run has to reach the last instruction of its program.  These are tests, not proofs.
"""

import concurrent.futures
import pathlib
import re
import sys

import sim

out, rtl = pathlib.Path(sys.argv[1]).resolve(), pathlib.Path(sys.argv[2]).resolve()
jobs = int(sys.argv[3]) if len(sys.argv) > 3 else 2
PRIV, REFINE, SPEC = "serv_priv.sv", "serv_refine.sv", "serv_spec.sv"
# serv_rows.sv decides where the claim ends, so without an exclusion the end has to come from serv_priv.sv, where the exclusion is taken back
COVERED = (
    ("always_comb if (~rst) thm_covered: assert (Undefined == Ended);", ""),
    ("assign Live = ~rst & ~Ended;", "assign Live = ~rst & ~Undefined;"),
    ("always_comb thm_live: assert (Live == (~rst & ~Ended));", ""),
)
ANYWORD = ("Covered = ~Illegal & (~Sys", "Covered = TakeInt | ~Illegal & (~Sys")  # an interrupt on a word that SERV does not know
ALIAS = "(OnStatus | OnMie | OnEPC | OnTval)) Covered"  # an interrupt on a CSR that SERV does not have
INT = "{12'h300, 12'h304, 12'h341, 12'h343}"


def li(value: int) -> int:
    """Return li x5, value."""
    return value << 20 | 0x293


def csrw(csr: int) -> int:
    """Return csrw csr, x5."""
    return csr << 20 | 0x29073


def csrr(csr: int) -> int:
    """Return csrr x6, csr."""
    return csr << 20 | 0x2373


MRET, ECALL, DIV = 0x30200073, 0x00000073, 0x0252C333  # div x6, x5, x5
# mtvec and mepc = 0x100, mtval = 0x200, then the timer interrupt is enabled.  The interrupt comes with the instruction after these.
SETUP = [li(0x100), csrw(0x305), csrw(0x341), li(0x200), csrw(0x343), li(0x80), csrw(0x304), 0x30046073]
# numbers in ../../bugs/README.md, file, text, its replacement, the program, whether the interrupt comes with its last instruction
CASES = {
    "mret_bit1": (1, PRIV, "if (Mret & S.EPC[1]) Covered = 1'b0;", "", [li(0x102), csrw(0x341), MRET], False),
    "int_mret": (2, PRIV, "if (Ecall | Mret | (Csr", "if (Ecall | (Csr", [*SETUP, MRET], True),
    "int_mepc": (2, PRIV, INT, INT.replace("12'h341, ", ""), [*SETUP, csrr(0x341)], True),
    "int_mtval": (2, PRIV, INT, INT.replace(", 12'h343", ""), [*SETUP, csrr(0x343)], True),
    "int_mstatus": (3, PRIV, INT, INT.replace("12'h300, ", ""), [*SETUP, csrr(0x300)], True),
    "int_ecall": (4, PRIV, "if (Ecall | Mret | (Csr", "if (Mret | (Csr", [*SETUP, ECALL], True),
    "int_mie": ("5 and 10", PRIV, INT, INT.replace("12'h304, ", ""), [*SETUP, csrr(0x304)], True),
    "int_mie_write": (10, PRIV, INT, INT.replace("12'h304, ", ""), [*SETUP, 0x30401073], True),  # csrw mie, x0
    "int_ones": (2, PRIV, *ANYWORD, [*SETUP, 0xFFFFFFFF], True),
    "int_sret": (2, PRIV, *ANYWORD, [*SETUP, 0x10200073], True),
    "int_cycle": (3, PRIV, ALIAS, ALIAS.replace("OnStatus | ", ""), [*SETUP, csrr(0xC00)], True),
    "int_mhartid": (10, PRIV, ALIAS, ALIAS.replace("OnMie | ", ""), [*SETUP, csrr(0xF14)], True),
    "int_0x741": (2, PRIV, ALIAS, ALIAS.replace("OnEPC | ", ""), [*SETUP, csrr(0x741)], True),  # SERV takes it for mepc
    "int_0x743": (2, PRIV, ALIAS, ALIAS.replace(" | OnTval", ""), [*SETUP, csrr(0x743)], True),  # and this for mtval
    "odd_fencei": (7, SPEC, "F3 == 3'b000 | Instr == 32'h0000100F;", "F3 == 3'b000 | F3 == 3'b001;", [li(1), 0x0002900F], False),  # rs1 = x5 = 1
    "wfi": (8, PRIV, "| (Wfi & TakeInt))", "| Wfi)", [0x10500073], False),
    "read_mie": (5, PRIV, "if (Csr & Adr == 12'h304 & ~BlindMie) Covered = 1'b0;", "", [li(0x80), csrw(0x304), csrr(0x304)], False),
    "no_divreset": (6, REFINE, "always_comb env_divreset: assume (~rst | ~mdu.div_ready);", "", [li(0x80), DIV], False),
    "fast_fetch": (9, REFINE, "assume (~ibus_ack | (ibus_cyc & Tail != 2'd0))", "assume (~ibus_ack | ibus_cyc)", [0xFFF00293, csrw(0x340)], False),
}
# An instruction comes three cycles after its request, so that the theorem compares the registers in between, and data after one.  ibus_cyc and ibus_adr are signals of serv_refine
BENCH = """module bench(input clk);
  wire ibus_cyc, dbus_cyc, div_ready;
  wire [31:0] ibus_adr;
  reg  [1:0] wait_ = 0;
  wire iack = ibus_cyc & (wait_ == 2'd3 | (@FAST@ & ibus_adr == @TRIG@ + 32'd4));
  reg  started = 0, dack = 0, irq = 0, again = 0;
  reg  [31:0] word;
  wire rst = ~started | (@DIVRST@ & div_ready & ~again);
  always @(posedge clk) begin
    started <= 1;
    if (ibus_cyc & ibus_adr == @TRIG@ & iack) $display("REACHED");
    again   <= again | (started & rst);
    wait_   <= ibus_cyc & ~iack ? wait_ + 2'd1 : 2'd0;
    dack    <= dbus_cyc & ~dack;
    irq     <= ibus_cyc & ibus_adr == @TRIG@ ? @IRQ@ : ibus_cyc & ibus_adr >= 32'h100 ? 1'b0 : irq;
  end
  always @* case (ibus_adr)
@ROM@
    default: word = 32'h00000013;
  endcase
  serv_refine t(.clk(clk), .rst(rst), .timer_irq(irq), .ibus_rdt(word), .dbus_rdt(32'd0), .ibus_ack(iack), .dbus_ack(dack), .AnyT(30'h3fffffff), .AnyMem(32'd0), .AnyW(32'd0), .AnyRes(32'd0),
    .ibus_cyc(ibus_cyc), .ibus_adr(ibus_adr), .dbus_cyc(dbus_cyc), .\\mdu.div_ready (div_ready));
endmodule
"""


def build(work: pathlib.Path, file: str = "", old: str = "", new: str = "") -> str:
    """Build the theorem, with one text of the statement replaced, and return an error."""
    sim.copy(work)
    error = sim.replace(work / "core" / file, old, new) if file else ""
    if file in (PRIV, SPEC):
        for text, other in COVERED:
            error = error or sim.replace(work / "core" / REFINE, text, other)
    return error or sim.build(work, rtl)


def simulate(name: str, kind: str, theorem: pathlib.Path, special: bool) -> str:
    """Run the program of a case.  Return what failed first, or nothing.  special: with the early answer or the second reset."""
    program, irq = CASES[name][4:]
    rom = "\n".join(f"    32'h{4 * i:x}: word = 32'h{word:08x};" for i, word in enumerate(program))
    values = {"DIVRST": str(int(special and name == "no_divreset")), "TRIG": f"32'h{4 * len(program) - 4:x}", "IRQ": str(int(irq)), "ROM": rom}
    values["FAST"] = str(int(special and name == "fast_fetch"))
    bench = re.sub("@([A-Z]+)@", lambda m: values[m[1]], BENCH)
    failed, log = sim.simulate(out / name / kind, theorem, bench, ["ibus_cyc", "ibus_adr", "dbus_cyc", "mdu.div_ready"], 48 * (len(program) + 2))
    return failed if "REACHED" in log or failed.startswith("ERROR") else f"ERROR: the program does not reach its last instruction, see {out}/{name}/{kind}/sim.log"


def case(name: str, error: str) -> tuple[bool, str]:
    """Do the runs of one case."""
    number, file, old, new = CASES[name][:4]
    assumption = re.search(r"env_\w+", old)
    special = file == REFINE
    error = error or build(out / name, file, old, new)
    if error:
        return False, f"FAIL needed {name} (error {number}): {error}"
    without = simulate(name, "without", out / name, special)
    control = simulate(name, "control", out / "unchanged", False)
    good = without.startswith("thm_") and control == "nothing"
    text = f"without it {without} fails, with it {control}"
    if special:
        kept = simulate(name, "kept", out / "unchanged", special)
        good &= kept == ("env_iack" if name == "fast_fetch" else assumption[0])
        text += f"; it is {kept} that leaves this run out"
    return good, f"{'PASS' if good else 'FAIL'} needed {name} (error {number}): {text}"


def main() -> None:
    names = sys.argv[4:] or list(CASES)
    error = build(out / "unchanged")
    with concurrent.futures.ThreadPoolExecutor(jobs) as pool:
        results = list(pool.map(lambda n: case(n, error), names))
    print("\n".join(text for _, text in results))
    sys.exit(not all(good for good, _ in results))


if __name__ == "__main__":
    main()
