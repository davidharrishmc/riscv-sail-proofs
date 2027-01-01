#!/usr/bin/env python3
# Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
# Origin: cv32e40p-v1/proof/sail/samples.py, adapted to cve2
"""Run random programs on the unmodified Sail simulator, and write what each step did for samples_tb.sv.

Usage: samples.py <configuration> <output file> [programs]

Line "P pc" starts a program, "S" is a step (samples_tb.sv names the fields), "E" ends the file.

The proofs of this directory use Sail text that extract.py takes apart and that wrap.py repairs.  This is a test that the whole
model agrees with cve2_spec and cve2_priv: samples_tb.sv makes every step of these programs with the specification alone and compares.
After rv32e/sail/samples.py of the Wally proof, with compressed and M instructions, misaligned accesses, CSRs, traps, WFI, interrupts
and bus errors.  Encodings, addresses and jump targets are partly wrong on purpose.  A program goes on after a trap: its handler skips
the instruction, returns to the address in x29 after a fetch fault, or removes the interrupt.  A program ends at its limit, or before it
leaves what README.md says is compared: accesses across the end of a region, and reads of Sail's devices.
Bus errors: the simulator has no bus, but it refuses an access where its map has nothing, and its CLINT and interrupt generator refuse
each part of an access that is no register of theirs.  refused() says which, from the addresses alone; that is the answer of the bus for
samples_tb.sv.
"""

import collections
import pathlib
import random
import re
import struct
import subprocess
import sys

LIMIT = 300  # steps of each program
CODE, DATA, EDGE, HANDLER = 0x1000, 0x8000, 0x01FFFF00, 0x400
TOP = 0x10000000  # the end of the map
RAM = 0x02000000  # the end of the executable region
FAULTS = [TOP, 0x80000000, 0x02000010, 0x020BFFF0, 0x0BFFFFF0, 0x0BFFFFF0, 0x0C000010, 0xFFFFFF00]  # loads and stores near these fail, or some of their parts
MSIP, TIMECMP, SIG = 0x02000000, 0x02004000, 0x0C000004
CSRS = [0x300, 0x301, 0x304, 0x305, 0x320, 0x322, 0x323, 0x324, 0x340, 0x341, 0x342, 0x343, 0x344, 0xB02, 0xB02, 0xB82, 0xB82, 0xC02, 0xC82, 0xB01, 0xB81, 0xF11, 0xF12, 0xF13, 0xF14, 0xF15, 0x30A, 0x310, 0x321]
# Counters whose values are not compared, and the CSRs that only one of the two has (chain_equiv.sv)
COUNTERS = [0xB00, 0xB80, *(bank + i for bank in (0xB00, 0xB80, 0x320) for i in range(3, 32))]
DIFFER = {0x7A0, 0x7A1, 0x7A2, 0x7A3, 0x7A8, 0x7AA, 0x7C1}
CORNERS = [0, 1, 2, 4, 0x7FFFFFFF, 0x80000000, 0xFFFFFFFF, 0xFFFFFFFE, 0x8000, 0x7FFF, 0x10000]


def bits(value: int, high: int, low: int) -> int:
    return value >> low & (1 << high - low + 1) - 1


def itype(op: int, f3: int, rd: int, rs1: int, imm: int) -> int:
    return bits(imm, 11, 0) << 20 | rs1 << 15 | f3 << 12 | rd << 7 | op


def stype(f3: int, rs1: int, rs2: int, imm: int) -> int:
    return bits(imm, 11, 5) << 25 | rs2 << 20 | rs1 << 15 | f3 << 12 | bits(imm, 4, 0) << 7 | 0x23


def branch(f3: int, rs1: int, rs2: int, imm: int) -> int:
    return bits(imm, 12, 12) << 31 | bits(imm, 10, 5) << 25 | rs2 << 20 | rs1 << 15 | f3 << 12 | bits(imm, 4, 1) << 8 | bits(imm, 11, 11) << 7 | 0x63


def jal(rd: int, imm: int) -> int:
    return bits(imm, 20, 20) << 31 | bits(imm, 10, 1) << 21 | bits(imm, 11, 11) << 20 | bits(imm, 19, 12) << 12 | rd << 7 | 0x6F


def li(rd: int, value: int) -> list[int]:
    return [bits(value + 0x800, 31, 12) << 12 | rd << 7 | 0x37, itype(0x13, 0, rd, rd, value)]


def handler() -> bytes:
    """Vectored entries and a handler that uses x30 and x31: skip the instruction, go to x29 after a fetch fault, or remove every interrupt."""
    words = [jal(0, 128 - 4 * i) for i in range(32)]
    clear = [*li(31, MSIP), stype(2, 31, 0, 0), *li(31, TIMECMP), itype(0x13, 0, 30, 0, -1), stype(2, 31, 30, 0), stype(2, 31, 30, 4)]
    clear += [*li(31, SIG), *li(30, 0x808), stype(2, 31, 30, 0), 0x30200073]
    skip = [itype(0x73, 2, 31, 0, 0x341), itype(0x03, 1, 30, 31, 0), itype(0x13, 7, 30, 30, 3), itype(0x13, 0, 30, 30, -3)]
    skip += [itype(0x13, 0, 31, 31, 2), branch(1, 30, 0, 8), itype(0x13, 0, 31, 31, 2), itype(0x73, 1, 0, 31, 0x341), 0x30200073]
    fetch = [itype(0x73, 2, 31, 0, 0x343), itype(0x13, 0, 31, 0, 1), branch(1, 30, 31, 12), itype(0x73, 1, 0, 29, 0x341), 0x30200073]
    words += [itype(0x73, 2, 30, 0, 0x342), branch(4, 30, 0, 4 + 4 * len(fetch + skip)), *fetch, *skip, *clear]
    return struct.pack(f"<{len(words)}I", *words)


def program(rng: random.Random) -> bytes:
    """Return the code of a random program."""
    words: list[int] = [*li(30, HANDLER | rng.randrange(2)), itype(0x73, 1, 0, 30, 0x305)]
    # nothing pending at first
    words += [*li(31, TIMECMP), itype(0x13, 0, 30, 0, -1), stype(2, 31, 30, 0), stype(2, 31, 30, 4)]
    for rd in range(1, 30):
        words += li(rd, rng.choice([rng.choice(CORNERS), rng.getrandbits(32), rng.getrandbits(8)]))
    code = struct.pack(f"<{len(words)}I", *words)
    while len(code) < 2000:
        rd, rs1, rs2 = (rng.randrange(32) for _ in range(3))
        imm = rng.choice([rng.getrandbits(12), rng.randrange(-8, 8)])
        near = 2 * rng.randrange(2, 9)
        kind = rng.choice(["load", "store", "branch", "imm", "op", "mul", "upper", "jump", "comp", "comp", "comp", "csr", "csr", "csr", "system", "fence", "random", "irq", "fault", "wild"])
        words = []
        if kind in ("load", "store"):
            rs1 = rs1 or 1
            words = li(rs1, rng.choice([DATA, EDGE, 0x02800000]) + rng.randrange(180))
            f3 = rng.randrange(8) if rng.random() < 0.1 else rng.choice([0, 1, 2, 4, 5] if kind == "load" else [0, 1, 2])
            words.append(itype(0x03, f3, rd, rs1, imm % 64) if kind == "load" else stype(f3, rs1, rs2, imm % 64))
        elif kind == "fault":  # a load or store of which the bus refuses a part, or everything
            rs1 = rs1 or 1
            second = rng.random() < 0.4  # only the second word fails
            words = li(rs1, 0x0BFFFFFD + rng.randrange(3) if second else rng.choice(FAULTS) + rng.randrange(20))
            words.append(itype(0x03, rng.choice([0, 1, 2, 2, 4, 5]), rd, rs1, 0) if rng.random() < 0.5 else stype(rng.choice([0, 1, 2, 2]), rs1, rs2, 0))
            words += [*li(rs1, 0x0BFFFFFC), itype(0x03, 2, rd, rs1, 0)] if second else []  # what it has written
        elif kind == "wild":  # a jump to where nothing can be fetched, or only the first half; x29 is the address after it
            target = rng.choice([RAM - 2, RAM - 2, RAM, RAM + 2, TOP, 2 * rng.getrandbits(31)])
            words = [29 << 7 | 0x17, itype(0x13, 0, 29, 29, 20), *li(31, target), itype(0x67, 0, rd, 31, 0)]
        elif kind == "branch":
            words = [branch(rng.randrange(8), rs1, rng.choice([rs1, rs2]), near)]
        elif kind == "imm":
            f3 = rng.randrange(8)
            words = [itype(0x13, f3, rd, rs1, (rng.choice([0, 0x400, imm]) | imm & 31) if f3 in (1, 5) else imm)]
        elif kind in ("op", "mul"):
            words = [(1 if kind == "mul" else rng.choice([0, 0, 0, 32, rng.randrange(128)])) << 25 | rs2 << 20 | rs1 << 15 | rng.randrange(8) << 12 | rd << 7 | 0x33]
            if rng.random() < 0.5:
                words = li(rs1, rng.choice(CORNERS)) + li(rs2, rng.choice(CORNERS)) + words
        elif kind == "upper":
            words = [rng.getrandbits(20) << 12 | rd << 7 | rng.choice([0x37, 0x17])]
        elif kind == "jump":
            rs1 = rs1 or 1
            words = [jal(rd, near)] if rng.random() < 0.5 else [rs1 << 7 | 0x17, itype(0x67, 0 if rng.random() < 0.95 else 1, rd, rs1, near + 4 + rng.randrange(2))]
        elif kind == "csr":
            f3 = rng.choice([1, 2, 3, 5, 6, 7])
            adr = rng.choice(CSRS) if rng.random() < 0.7 else rng.choice([rng.getrandbits(12), rng.choice(COUNTERS), rng.choice([*CSRS, *COUNTERS]) ^ 1 << rng.randrange(12)])
            if adr in DIFFER:
                adr = 0x340
            if adr == 0x305:  # keep a handler, with any mode and low bits
                words, rs1, f3 = li(rs1 or 1, HANDLER | rng.randrange(256)), rs1 or 1, 1
            elif adr == 0x342 and rng.random() < 0.7:  # causes, known and unknown to Sail
                rs1 = rs1 or 1
                words = li(rs1, rng.randrange(2) << 31 | rng.randrange(20))
            elif adr == 0x304:
                words = li(rs1 or 1, rng.choice([0x888, 8, 0x80, 0x800, 0xFFFF, 0]))
                rs1 = rs1 or 1
            words.append(itype(0x73, f3, rd, rs1, adr))
        elif kind == "system":
            words = [rng.choice([0x73, 0x100073, 0x10500073, 0x10200073, 0x73 | rng.getrandbits(12) << 20, 0x100073 | rd << 7])]
            if rng.random() < 0.3:  # MRET to the next instruction
                words = [rs1 << 7 | 0x17 if rs1 else 0x97, itype(0x13, 0, rs1 or 1, rs1 or 1, 16), itype(0x73, 1, 0, rs1 or 1, 0x341), 0x30200073]
        elif kind == "fence":
            words = [rng.choice([0x8330000F, itype(0x0F, 0, rd, rs1, imm), itype(0x0F, 1, rd, rs1, imm)])]
        elif kind == "random":
            words = [rng.getrandbits(30) << 2 | 3]
        elif kind == "irq":  # raise an interrupt, sometimes with MIE set just before or after
            adr, value = rng.choice([(MSIP, 1), (TIMECMP, 0), (SIG, 0x80000800), (SIG, 0x80000008), (SIG, 0x80000808)])
            words = [*li(31, adr), *li(30, value), stype(2, 31, 30, 0), *([stype(2, 31, 30, 4)] if adr == TIMECMP else [])]
            words += [*li(30, rng.choice([0x888, 0x888, 8, 0x80, 0x800])), itype(0x73, 1, 0, 30, 0x304)] if rng.random() < 0.8 else []
            words += rng.choice([[], [0x10500073], [itype(0x73, 6, 0, 8, 0x300)], [itype(0x73, 6, 0, 8, 0x300)], [0x10500073, itype(0x73, 6, 0, 8, 0x300)], [itype(0x73, 7, 0, 8, 0x300)]])
        if kind == "comp" and rng.random() < 0.3:  # the rare ones: register operations, C.ADDI16SP, C.EBREAK, C.JR and C.JALR to the next instruction
            rs1 = rs1 or 1
            to_next = struct.pack("<II", rs1 << 7 | 0x17, itype(0x13, 0, rs1, rs1, 10))
            shift = struct.pack("<H", 0x8001 | rng.getrandbits(3) << 7 | rng.randrange(2) << 10 | rng.getrandbits(5) << 2)
            code += rng.choice([shift, struct.pack("<H", 0x8C01 | rng.getrandbits(3) << 7 | rng.getrandbits(5) << 2), struct.pack("<H", 0x6101 | rng.getrandbits(5) << 2), struct.pack("<H", 0x9002), to_next + struct.pack("<H", 0x8002 | rng.randrange(2) << 12 | rs1 << 7)])
        elif kind == "comp":
            code += struct.pack("<H", rng.getrandbits(14) << 2 | rng.randrange(3))
        else:
            code += struct.pack(f"<{len(words)}I", *words)
    return code


def elf(segments: list[tuple[int, bytes]]) -> bytes:
    """Return an RV32 executable with these segments, which starts at CODE."""
    header = struct.pack("<4sBBBBB7xHHIIIIIHHHHHH", b"\x7fELF", 1, 1, 1, 0, 0, 2, 243, 1, CODE, 52, 0, 1, 52, 32, len(segments), 0, 0, 0)
    offset = 52 + 32 * len(segments)
    table = data = b""
    for address, content in segments:
        table += struct.pack("<IIIIIIII", 1, offset + len(data), address, address, len(content), len(content), 7, 4)
        data += content
    return header + table + data


config, out = sys.argv[1], pathlib.Path(sys.argv[2])
rng = random.Random(1000)
STEP = re.compile(r"(?m)^\[\d+\] \[M\]: 0x([0-9A-F]{8}) \(0x([0-9A-F]+)\) (\S+)|^handling int#(\S+)|^handling exc#(fetch-access-fault)")
WRITE = re.compile(r"(?m)^x(\d+) <- 0x([0-9A-F]+)$")
ACCESS = re.compile(r"(?m)^mem\[([RW]),0x([0-9A-F]+)\] (?:->|<-) 0x([0-9A-F]+)$")
# Every one of these has to occur: instructions by Sail's names, exceptions and interrupts
KINDS = "lui auipc jal jalr beq bne blt bge bltu bgeu lb lh lw lbu lhu sb sh sw addi slti sltiu xori ori andi slli srli srai add sub sll slt sltu xor srl sra or and"
KINDS += " mul mulh mulhsu mulhu div divu rem remu fence fence.i csrrw csrrs csrrc csrrwi csrrsi csrrci mret wfi"
KINDS += " c.addi4spn c.lw c.sw c.nop c.addi c.jal c.li c.addi16sp c.lui c.srli c.srai c.andi c.sub c.xor c.or c.and c.j c.beqz c.bnez c.slli c.lwsp c.jr c.mv c.ebreak c.jalr c.add c.swsp"
KINDS += " exc:illegal-instruction exc:software-breakpoint exc:m-call int:machine-software-interrupt int:machine-timer-interrupt int:machine-external-interrupt"
KINDS += " misaligned-load misaligned-store wfi-timeout wfi-wake"
KINDS += " exc:load-access-fault exc:store/amo-access-fault fetch-first fetch-second load-one load-first load-second store-one store-first store-second read-partial exc:fetch-access-fault"
kinds: collections.Counter[str] = collections.Counter()
lines: list[str] = []


def refused(adr: int, size: int) -> bool:
    """Say whether Sail's map and devices refuse this aligned part of a load or store."""
    if 0x02000000 <= adr < 0x020C0000:
        return size != 4 or adr not in (MSIP, TIMECMP, TIMECMP + 4, 0x0200BFF8, 0x0200BFFC)
    if 0x0C000000 <= adr < 0x0C000020:
        return size != 4 or adr not in (0x0C000000, SIG)
    return adr >= TOP


def parts(adr: int, size: int) -> list[tuple[int, int]]:
    """Return the aligned parts of an access."""
    if adr % size == 0:
        return [(adr, size)]
    return [part for half in (adr, adr + size // 2) for part in parts(half, size // 2)]


def address(word: int, x: list[int]) -> tuple[int, int]:
    """Return the address and the size of a load or store."""
    if word & 3 == 3:
        imm = bits(word, 31, 20) if word & 0x20 == 0 else bits(word, 31, 25) << 5 | bits(word, 11, 7)
        return x[bits(word, 19, 15)] + (imm ^ 0x800) - 0x800 & 0xFFFFFFFF, 1 << bits(word, 13, 12)
    if word & 3 == 0:  # c.lw, c.sw
        return x[8 + bits(word, 9, 7)] + (bits(word, 12, 10) << 3 | bits(word, 6, 6) << 2 | bits(word, 5, 5) << 6) & 0xFFFFFFFF, 4
    if word & 0x8000 == 0:  # c.lwsp
        return x[2] + (bits(word, 12, 12) << 5 | bits(word, 6, 4) << 2 | bits(word, 3, 2) << 6) & 0xFFFFFFFF, 4
    return x[2] + (bits(word, 12, 9) << 2 | bits(word, 8, 7) << 6) & 0xFFFFFFFF, 4


def region(adr: int) -> int:
    return 2 if adr >= TOP else int(adr >= RAM)


def simulate(path: pathlib.Path) -> str:
    """Return the trace of the program."""
    command = ["sail_riscv_sim", "--config", config, "--inst-limit", str(LIMIT), "--trace-instr", "--trace-gpr", "--trace-mem", "--trace-exception", "--trace-interrupt", "--disable-trap-loop-detection", path]
    result = subprocess.run(command, capture_output=True, text=True)
    if result.returncode != 0:
        sys.exit(f"samples.py: sail_riscv_sim failed: {(result.stdout + result.stderr)[-500:]}")
    return result.stdout


def sample(number: int, text: str, memory: dict[int, int]) -> None:
    """Add the steps of one program to lines."""
    device = {MSIP: 0, TIMECMP: 0, TIMECMP + 4: 0}
    meip = sig_msip = 0
    x = [0] * 32
    partial: set[int] = set()  # bytes that a store has written before it failed
    steps = list(STEP.finditer(text))
    lines.append(f"P {CODE:x}")
    for step, following in zip(steps, [*steps[1:], None]):
        events = text[step.end() : following.start() if following else len(text)]
        # the interrupts at the start of the step; mtime counts steps, so only a small mtimecmp has been reached
        timer = device[TIMECMP + 4] == 0 and device[TIMECMP] == 0
        ip = meip << 11 | timer << 7 | (device[MSIP] & 1 | sig_msip) << 3
        if step[4]:
            kinds["int:" + step[4]] += 1
            lines.append(f"S 1 0 0 {ip:x} 0 0 0 0 0 0 0 0 0 0 0 0")
            continue
        tval = int(re.search(r"tval=0x([0-9A-F]+)", events)[1], 16) if "handling exc#" in step[0] + events else 0
        if step[5]:  # samples_tb.sv knows the PC.  The instruction is what is left of one in the last two bytes that can be executed.
            half = memory.get(RAM - 2, 0) | memory.get(RAM - 1, 0) << 8
            lines.append(f"S 0 {half:x} 0 {ip:x} 0 0 0 0 0 0 0 0 0 0 2 {tval:x}")
            kinds["exc:" + step[5]] += 1
            kinds["fetch-second" if (tval, x[31]) == (RAM, RAM - 2) else "fetch-first"] += 1
            continue
        pc, word, name = int(step[1], 16), int(step[2], 16), step[3]
        name = {0x0F: "fence", 0x100F: "fence.i"}.get(word & 0x707F, name)  # Sail prints some of them as .insn
        trap = re.search(r"handling exc#(\S+)", events)
        if word & 0x7F == 0x73 and bits(word, 13, 12) and word >> 20 in DIFFER:
            return
        write = WRITE.search(events)
        reads, writes = ([(int(a, 16), int(d, 16), len(d) // 2) for k, a, d in ACCESS.findall(events) if k == kind] for kind in "RW")
        errors, faults = 0, bool(trap and "access-fault" in trap[1])
        if (reads or writes or faults) and (memory_op := address(word, x)):
            adr, size = memory_op
            if region(adr) != region(adr + size - 1 & 0xFFFFFFFF):
                return
            answers = [(a, n, refused(a, n)) for a, n in parts(adr, size)]
            errors = sum(1 << w for w in (0, 1) if any(bad and (a >> 2) - (adr >> 2) == w for a, _, bad in answers))
            if faults and not errors and adr == SIG:  # it refuses some data too
                return
            if faults != bool(errors):
                sys.exit(f"samples.py: program {number}, word {word:x} at {pc:08x}: refused() is wrong for {adr:08x}")
            if faults and "store" in trap[1]:  # the parts before the first that fails are written, but not in the trace; later loads show it
                data = x[bits(word, 24, 20) if word & 3 == 3 else bits(word, 6, 2) if word & 3 == 2 else 8 + bits(word, 4, 2)]
                for a, n, bad in answers:
                    if bad:
                        break
                    writes.append((a, data >> 8 * (a - adr) & (1 << 8 * n) - 1, n))
                    partial |= set(range(a, a + n))
            if faults:
                kinds[("store" if "store" in trap[1] else "load") + ("-one" if adr >> 2 == adr + size - 1 >> 2 else "-first" if errors & 1 else "-second")] += 1
        touched = [a + i for a, _, n in reads + writes for i in range(n)]
        base = min(touched, default=0) & ~3
        if any(0x02000000 <= a < 0x020C0000 or 0x0C000000 <= a < 0x0C000020 for a in touched):
            if reads or len(writes) != 1 or writes[0][2] != 4 or writes[0][0] not in (*device, SIG):
                return
            adr, data, _ = writes[0]
            if adr == SIG:
                meip = data >> 31 if data >> 11 & 1 else meip
                sig_msip = data >> 31 if data >> 3 & 1 else sig_msip
            else:
                device[adr] = data
        loaded = sum(memory.get(base + i, 0) << 8 * i for i in range(8)) if reads else 0
        for adr, data, size in reads:
            if data != loaded >> 8 * (adr - base) & (1 << 8 * size) - 1:
                sys.exit(f"samples.py: program {number} loads {data:x} from {adr:08x}, but its memory holds {loaded:016x} from {base:08x}")
        kinds["read-partial"] += any(a in partial for a in touched) and bool(reads)
        partial -= {a + i for a, _, n in writes for i in range(n)} if not faults else set()
        strobe = stored = 0
        for adr, data, size in writes:
            for i in range(size):
                memory[adr + i] = bits(data, 8 * i + 7, 8 * i)
                strobe |= 1 << adr + i - base
                stored |= memory[adr + i] << 8 * (adr + i - base)
        rd, value = (int(write[1]), int(write[2], 16)) if write else (0, 0)
        count = value if word & 0x7F == 0x73 and word >> 20 in COUNTERS else 0
        lines.append(f"S 0 {word:x} {pc:x} {ip:x} {count:x} {loaded & 0xFFFFFFFF:x} {loaded >> 32:x} {rd:x} {value:x} {int(bool(reads)):x} {base:x} {strobe:x} {stored:x} {errors:x} {int(bool(trap)):x} {tval:x}")
        if rd:
            x[rd] = value
        kinds[name] += not trap or name.endswith("ebreak")
        if trap:
            kinds["exc:" + trap[1]] += 1
        for way, accesses in (("load", reads), ("store", writes)):
            if accesses and min(a for a, _, _ in accesses) % sum(n for _, _, n in accesses):
                kinds["misaligned-" + way] += 1
        if name == "wfi" and not trap:
            kinds["wfi-timeout" if "forced exit" in events else "wfi-wake"] += 1


programs = int(sys.argv[3]) if len(sys.argv) > 3 else 800
for number in range(programs):
    segments = [(HANDLER, handler()), (CODE, program(rng)), (DATA, rng.randbytes(256)), (EDGE, rng.randbytes(254) + bytes([rng.getrandbits(6) << 2 | 3, rng.getrandbits(8)]))]
    path = out.with_suffix(".elf")
    path.write_bytes(elf(segments))
    sample(number, simulate(path), {address + i: byte for address, content in segments for i, byte in enumerate(content)})
out.write_text("\n".join([*lines, "E"]) + "\n")
print(f"samples.py: {sum(line[0] == 'S' for line in lines)} steps in {programs} programs")
print(", ".join(f"{count} {kind}" for kind, count in sorted(kinds.items())))
if missing := [kind for kind in KINDS.split() if not kinds[kind]]:
    sys.exit(f"samples.py: none of {' '.join(missing)}")
