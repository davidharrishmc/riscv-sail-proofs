#!/usr/bin/env python3
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Show by simulation that each patch in ../patches changes what a program does, and that the unchanged RTL is right there.

Usage: sim.py <output directory> [patch...]

Each case is a small program with the result that the RISC-V manual asks for.  The unchanged RTL has to give it, and the patched RTL has to give something else.
For the patches of a missing reset, a second reset of one cycle comes in each cycle of the program in turn: the unchanged RTL has to begin the program again
correctly each time, and the patched RTL has to fail at least once.  Exits 0 if each patch does what EXPECT says.
"""

import glob
import os
import pathlib
import shutil
import subprocess
import sys

here = pathlib.Path(__file__).resolve().parent
RTL = (here / "../../rtl").resolve()
IVERILOG = shutil.which("iverilog") or (glob.glob(str(pathlib.Path(shutil.which("yosys") or "/").parent / "../oss-cad-suite-*/bin/iverilog")) or ["iverilog"])[0]

CSR = {"mstatus": 0x300, "misa": 0x301, "mie": 0x304, "mtvec": 0x305, "mscratch": 0x340, "mepc": 0x341, "mcause": 0x342, "mtval": 0x343}


def i_type(op: int, f3: int, rd: int, rs1: int, imm: int) -> int:
    return (imm & 0xFFF) << 20 | rs1 << 15 | f3 << 12 | rd << 7 | op


def s_type(op: int, f3: int, rs1: int, rs2: int, imm: int) -> int:
    return (imm >> 5 & 127) << 25 | rs2 << 20 | rs1 << 15 | f3 << 12 | (imm & 31) << 7 | op


def addi(rd, rs1, imm): return i_type(0x13, 0, rd, rs1, imm)
def lui(rd, imm): return imm << 12 | rd << 7 | 0x37
def auipc(rd): return rd << 7 | 0x17
def sw(rs2, rs1, imm): return s_type(0x23, 2, rs1, rs2, imm)
def load(f3, rd, rs1, imm): return i_type(0x03, f3, rd, rs1, imm)
def csrw(csr, rs1): return i_type(0x73, 1, 0, rs1, CSR[csr])
def csrr(rd, csr): return i_type(0x73, 2, rd, 0, CSR[csr])
def csrsi(csr, imm): return i_type(0x73, 6, 0, imm, CSR[csr])
def branch(f3, rs1, rs2, offset): return (offset >> 11 & 1) << 7 | (offset >> 5 & 63) << 25 | rs2 << 20 | rs1 << 15 | f3 << 12 | (offset >> 1 & 15) << 8 | 0x63


LB, LH, LW, LBU, LHU = 0, 1, 2, 4, 5
ECALL, EBREAK, MRET, NOP = 0x73, 0x00100073, 0x30200073, 0x13
# x30 = 0x1000, where results go, x31 = 0x2000, where a store ends the run, x29 = 0x3000, where a store ends the interrupt
START = [lui(30, 1), lui(31, 2), lui(29, 3), addi(5, 0, 0x100), csrw("mtvec", 5)]
TIMER = [addi(5, 0, 0x80), csrw("mie", 5)]                   # MTIE = 1
ON = [csrsi("mstatus", 8)]
END = [sw(0, 31, 0)]


def li(rd: int, value: int) -> list[int]:
    return [lui(rd, (value + 0x800 >> 12) & 0xFFFFF), addi(rd, rd, value)]


def out(reg: int, slot: int) -> list[int]:
    return [sw(reg, 30, 4 * slot)]


def show(csr: str, slot: int) -> list[int]:
    return [csrr(20, csr), sw(20, 30, 4 * slot)]


def words(at: int, values: list[int]) -> dict[int, int]:
    return {at // 4 + n: value for n, value in enumerate(values)}


DATA = words(0x800, [0x8877F211, 0x04030201, 0x0C0B0A09, 0x14131211])
STOP = words(0x100, [*show("mcause", 0), *show("mepc", 1), *show("mtval", 2), *END])
HIGH = [lui(6, 0xC0000), csrw("mepc", 6), csrw("mtval", 0)]  # bits 31:30 of mepc are 1 before the trap
# the handler of an interrupt that returns
RETURN = words(0x100, [*show("mcause", 0), sw(0, 29, 0), MRET])


def r(*values: int | None) -> list[str]:
    """Stores to the result words 0, 1, ..., in this order."""
    return [f"store {0x1000 + 4 * n:08x} " + ("None" if value is None else f"{value:08x} 1111") for n, value in enumerate(values)]


def at(before: list[int]) -> int:
    return 4 * len(before)


B = [*START, *TIMER, *ON, *HIGH]
S = [*START, *li(6, 0x800)]
# name: program, options, the stores that are right (without those to 0x2000 and 0x3000), and the reason in words
CASES: dict[str, tuple[dict[int, int], dict[str, object], list[str], str]] = {
    "load_lane": (words(0, [*S, load(LBU, 7, 6, 2), *out(7, 0), *END]) | DATA, {}, r(0x77), "LBU from 0x802 gives 77"),
    "load_sign": (words(0, [*S, load(LB, 7, 6, 3), *out(7, 0), load(LBU, 7, 6, 3), *out(7, 1), *END]) | DATA, {}, r(0xFFFFFF88, 0x88), "LB of 88 gives ffffff88, LBU gives 88"),
    "load_signbit": (words(0, [*S, load(LB, 7, 6, 2), *out(7, 0), *END]) | DATA, {}, r(0x77), "LB of 77, with 88 in the next byte, gives 77"),
    "blt_overflow": (words(0, [*START, lui(6, 0x80000), addi(7, 0, 1), addi(8, 0, 1), branch(4, 6, 7, 8), addi(8, 0, 2), *out(8, 0), *END]), {}, r(1), "BLT: 80000000 is less than 1"),
    "jalr_bit0": (words(0, [*START, i_type(0x67, 0, 1, 0, 0x81)]) | words(0x80, [auipc(7), *out(7, 0), *END]), {}, r(0x80), "JALR to 0x81 goes to 0x80"),
    "tvec_bit0": (words(0, [*START, addi(5, 0, 0x181), csrw("mtvec", 5), ECALL]) | words(0x180, [0x008003EF, NOP, *out(7, 0), *END]), {}, r(0x184), "a trap with mtvec = 0x181 goes to 0x180: JAL there links 0x184"),
    "tvec_bit1": (words(0, [*START, addi(5, 0, 0x182), csrw("mtvec", 5), addi(8, 0, 0), ECALL]) | words(0x180, [0x04050405, *out(8, 0), *END]), {}, r(2), "a trap with mtvec = 0x182 goes to 0x180, and both C.ADDI run"),
    "csrrw_x0": (words(0, [*START, csrw("mscratch", 30), csrw("mscratch", 0), *show("mscratch", 0), *END]), {}, r(0), "CSRRW mscratch, x0 writes 0"),
    "irq_disabled": (words(0, [*START, NOP, NOP, *show("mstatus", 0), *END]) | STOP, {"irqat": at(START)}, r(0x1800), "no interrupt with MIE = 0 and MTIE = 0"),
    "irq_cause31": (words(0, [*B, NOP, NOP, *END]) | STOP, {"irqat": at(B)}, r(0x80000007, at(B) + 4, None), "mcause = 80000007"),
    "mstatus_mie_read": (words(0, [*START, *ON, *show("mstatus", 0), *END]), {}, r(0x1808), "mstatus = 1808 with MIE = 1"),
    "dbus_adr_low": (words(0, [*S, load(LBU, 7, 6, 2), *out(7, 0), *END]) | DATA, {"loads": True}, ["load 00000800 0100", *r(0x77)], "bits 1:0 of the data address are 0"),
    "jump_sticky": (words(0, [*START, addi(8, 0, 0), branch(0, 0, 0, 8), addi(8, 8, 16), addi(8, 8, 1), addi(8, 8, 2), addi(8, 8, 4), *out(8, 0), *END]), {}, r(7), "the instruction after a taken branch is followed by the next one"),
    "misalign_tval": (words(0, [*S, load(LW, 7, 6, 1)]) | STOP, {}, r(4, at(S), 0x801), "mtval = 801 after LW from 0x801"),
    "mret_trap": (words(0, [*START, addi(5, 0, 0x180), csrw("mepc", 5), MRET]) | words(0x180, [addi(7, 0, 5), *out(7, 0), *show("mepc", 1), *END]), {}, r(5, 0x180), "MRET goes to mepc and keeps mepc"),
    "irq_line_edge": (words(0, [*START, *TIMER, NOP, NOP, *ON, NOP, NOP, *out(0, 3), *END]) | STOP, {"irqat": at([*START, *TIMER])}, r(0x80000007, None, None), "an interrupt that waits is taken when MIE becomes 1"),
    "trap_keeps_mie": (words(0, [*START, *ON, ECALL]) | words(0x100, [*show("mstatus", 0), *END]), {}, r(0x1800), "MIE = 0 in the handler"),
    "cause_from_line": (words(0, [*B, ECALL]) | STOP, {"irqat": at(B), "irqwait": 15}, r(0xB, at(B), 0), "ECALL gives mcause = b also if the line rises during it"),
    "trap_in_count": (words(0, [*START, *HIGH, ECALL]) | STOP, {}, r(0xB, at([*START, *HIGH]), 0), "mepc is the address of the ECALL"),
    "wen_undelayed": (words(0, [*START, addi(7, 0, -1), *out(7, 0), *END]), {}, r(0xFFFFFFFF), "ADDI x7, x0, -1 gives ffffffff"),
    "x0_read": (words(0, [*START, addi(7, 0, 0), *out(7, 0), *END]), {"x0": 1}, r(0), "x0 is 0, whatever the memory holds"),
    "imm_sign": (words(0, [*START, csrsi("mscratch", 1), addi(7, 0, -1), *out(7, 0), *END]), {}, r(0xFFFFFFFF), "ADDI x7, x0, -1 after CSRRSI gives ffffffff"),
    "ebreak_tval": (words(0, [*START, EBREAK]) | STOP, {}, r(3, at(START), at(START)), "mtval is the address of the EBREAK, as in Sail"),
    "ecall_tval": (words(0, [*S, load(LW, 7, 6, 0), ECALL]) | DATA | STOP, {}, r(0xB, at(S) + 4, 0), "mtval = 0 after ECALL"),
    "misalign_release": (words(0, [*S, *HIGH, load(LW, 7, 6, 1)]) | STOP, {}, r(4, at([*S, *HIGH]), 0xC0000001), "mepc and mtval after a misaligned LW"),
    "irq_release": (words(0, [*B, NOP, NOP, *END]) | STOP, {"irqat": at(B)}, r(0x80000007, at(B) + 4, None), "mepc after an interrupt"),
    "mpp_zero": (words(0, [*START, *show("mstatus", 0), *END]), {}, r(0x1800), "mstatus = 1800: MPP is machine mode"),
    "misa_mstatus": (words(0, [*START, addi(7, 0, 8), csrw("misa", 7), *show("mstatus", 0), *END]), {}, r(0x1800), "CSRW misa does not change mstatus"),
    "bufreg_ungated": (words(0, [*S, load(LW, 7, 6, 0), addi(8, 0, 0), *out(8, 0), *END]) | DATA, {}, r(0), "ADDI x8, x0, 0 after a load gives 0"),
    "bufreg_early": (words(0, [*S, load(LW, 7, 6, 0), 0x4043D413, *out(8, 0), 0x00739493, *out(9, 1), ECALL]) | DATA | words(0x100, [*show("mtval", 2), *END]), {}, r(0xF8877F21, 0x3BF90880, 0),
                     "SRAI, SLLI and ECALL"),
}
# programs for a second reset.  The first instruction shows what was left, and the stores after the reset have to be those of a run from the beginning
AGAIN = [lui(30, 1), lui(31, 2), lui(29, 3), addi(8, 8, 0), addi(5, 0, 0x100), csrw("mtvec", 5), csrw("mstatus", 0)]
SWEEP: dict[str, tuple[dict[int, int], dict[str, object], list[str], str]] = {
    "reset_jump": (words(0, [*AGAIN, branch(0, 0, 0, 8), *out(0, 9), addi(7, 0, 3), *out(7, 0), *END]), {}, r(3), "the first instruction after reset does not jump"),
    "reset_stage": (words(0, [0x00802393, *AGAIN, *out(7, 0), load(LW, 9, 30, 0), *out(9, 1), *END]), {}, r(1, 1) , "SLTI x7, x0, 8 as the first instruction gives 1"),
    "reset_rf_ready": (words(0, [*AGAIN, addi(7, 0, 3), *out(7, 0), *END]), {}, r(3), "nothing counts before the first instruction comes"),
    "reset_pc": (words(0, [addi(7, 0, 3), *AGAIN, addi(7, 7, 1), *out(7, 0), *END]), {}, r(4), "the PC is 0 after reset"),
    "reset_cnt": (words(0, [*AGAIN, addi(7, 0, 3), *out(7, 0), *END]), {"fetches": True}, ["fetch 00000000", "fetch 00000004", *r(3)], "the first instruction after reset runs once"),
    "reset_count": (words(0, [*AGAIN, addi(7, 0, 3), *out(7, 0), *END]), {}, r(3), "the counter stands after reset"),
    "reset_misalign": (words(0, [*AGAIN, load(LW, 7, 30, 1)]) | STOP, {}, r(4, at(AGAIN), 0x1001), "the trap of a misaligned load does not stay"),
    "reset_irq": (words(0, [*AGAIN, *TIMER, *ON, NOP, NOP, NOP, *END]) | STOP, {"irqat": at([*AGAIN, *TIMER, *ON])}, r(0x80000007, None, None), "an interrupt does not stay"),
    "reset_mtie": (words(0, [*AGAIN, *ON, NOP, NOP, *TIMER, NOP, NOP, *out(0, 3), *END]) | STOP, {"irqat": at([*AGAIN, *ON, NOP])}, r(0x80000007, at([*AGAIN, *ON, NOP, NOP, *TIMER]), None), "MTIE is 0 after reset"),
}
SAME = {"bufreg_early", "reset_misalign", "reset_irq"}       # no program shows a difference: see ../README.md

NO_X = {"bufreg_early", "bufreg_ungated"}                                      # here a read that the RTL does not ask for gives random bits and not x, in both runs


def build(work: pathlib.Path, patch: str, name: str) -> str:
    """Compile the bench with the RTL, patched or not, for a case."""
    target = work / (patch or "unchanged")
    shutil.rmtree(target, ignore_errors=True)
    target.mkdir(parents=True)
    shutil.copytree(RTL / "serv/rtl", target / "rtl")
    if patch:
        subprocess.run(["patch", "-s", "-p1", "-d", target, "-i", here / f"../patches/{patch}.patch"], check=True)
    if name in NO_X:
        ram = target / "rtl/serv_rf_ram.v"
        ram.write_text(ram.read_text().replace("{width{1'bx}}", "$random"))
    files = [f for f in sorted((target / "rtl").glob("*.v")) if "synth_wrapper" not in f.name]
    subprocess.run([IVERILOG, "-g2012", "-s", "tb", "-o", target / "tb.vvp", here / "tb.v", *files, RTL / "mdu/rtl/mdu_top.v"], check=True, stderr=(target / "build.log").open("w"))
    return str(target / "tb.vvp")


def simulate(work: pathlib.Path, vvp: str, memory: dict[int, int], options: dict[str, object], **more: int) -> list[str]:
    """Return the lines that the bench prints."""
    (work / "prog.hex").write_text("".join(f"@{a:x} {v:08x}\n" for a, v in sorted(memory.items())))
    args = [f"+{key}={value:x}" if key == "irqat" else f"+{key}={value}" for key, value in {**options, **more}.items() if key not in ("loads", "fetches")]
    return subprocess.run([str(pathlib.Path(IVERILOG).with_name("vvp")) if "/" in IVERILOG else "vvp", "-n", vvp, *args], cwd=work, capture_output=True, text=True).stdout.splitlines()


def split(lines: list[str]) -> list[list[str]]:
    """Return the lines of each run that had a second reset."""
    starts = [n for n, line in enumerate(lines) if line == "RUN"] + [len(lines)]
    return [run for a, b in zip(starts, starts[1:]) if "RESET" in (run := lines[a + 1:b])]


def results(lines: list[str], options: dict[str, object]) -> list[str]:
    """Keep the results after the last reset, and the loads or the first two fetches if the case asks for them."""
    if "RESET" in lines:
        lines = lines[len(lines) - lines[::-1].index("RESET"):]
    kinds = ("store 00001", "TIMEOUT", *(["load"] if options.get("loads") else []))
    first = [line for line in lines if line.startswith("fetch")][:2] if options.get("fetches") else []
    return first + [line for line in lines if line.startswith(kinds)]


def good(got: list[str], want: list[str]) -> bool:
    """Compare, where None in r() means any value."""
    return len(got) == len(want) and all(g == w or ("None" in w and g[:14] == w[:14]) for g, w in zip(got, want))


def main() -> None:
    work = pathlib.Path(sys.argv[1]).resolve()
    work.mkdir(parents=True, exist_ok=True)
    failed = False
    for name in sys.argv[2:] or [*CASES, *SWEEP]:
        memory, options, want, text = (CASES | SWEEP)[name]
        unchanged, patched = build(work, "", name), build(work, name, name)
        if name in CASES:
            right, wrong = [], []
            for slow in range(4):
                right.append(good(results(simulate(work, unchanged, memory, options, slow=slow), options), want))
                got = results(simulate(work, patched, memory, options, slow=slow), options)
                if not good(got, want):
                    wrong.append(" | ".join(got) or "no store")
            note = wrong[0] if wrong else ""
            total = 4
        else:
            runs = [split(simulate(work, vvp, memory, options, rstat=0)) for vvp in (unchanged, patched)]
            right = [good(results(lines, options), want) for lines in runs[0]]
            total = len(runs[1])
            wrong = [cycle for cycle, lines in enumerate(runs[1], 8) if not good(results(lines, options), want)]
            note = f"reset in cycle {wrong[0]}: " + (" | ".join(results(runs[1][wrong[0] - 8], options)) or "no store") if wrong else ""
        ok = all(right) and bool(wrong) == (name not in SAME)
        failed |= not ok
        print(f"{'OK  ' if ok else 'FAIL'} {name}: {text}.  Unchanged RTL right in {sum(right)} of {len(right)} runs, patched RTL wrong in {len(wrong)} of {total}. {note}", flush=True)
    sys.exit(failed)


if __name__ == "__main__":
    main()
