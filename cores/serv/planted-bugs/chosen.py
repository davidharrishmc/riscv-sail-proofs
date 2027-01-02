#!/usr/bin/env python3
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Plant errors in the RTL of SERV at places that this program chooses, and show that the proof refuses them.

Usage: chosen.py <output directory> [jobs] [number...]

The places are in the design that Yosys elaborates from the RTL.  Each cell in it has the lines of the source that it comes from.  The program takes COUNT
different source texts at random, with a fixed seed, then one cell of each, one of its ports, one bit and one kind of error: the bit is inverted, always 0,
always 1, or inverted when another bit of the port is 1.  COUNT and SEED were fixed before the first run.
Then the induction of ../proof/core has to fail for the changed design.  chosen.txt lists every error for which it does not fail, with the reason, and this program
shows for each of them again that it is harmless, in one of two ways:
  same    the next value of every register and every output are the same function of registers and inputs as before.  The SAT solver of Yosys proves it.
  claims  not the same function, but all claims still hold, and the reason says where the designs differ.  Random programs run on both, and all requests to the
          memories and the MDU are the same in every cycle.  This is a test, not a proof.
Exits 0 if the control, which is the unchanged design, passes, and if exactly the errors in chosen.txt are not found and are harmless in the way that the list says.
Two more controls: an error that the induction finds must not be the same function, and the random programs must show an error at which a claim fails.
"""

import concurrent.futures
import json
import pathlib
import random
import re
import subprocess
import sys

here = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(here / "../proof/core"))
sys.path.insert(0, str(here))
import run as planted  # noqa: E402
import sim  # noqa: E402

COUNT, SEED = 100, 1
out = pathlib.Path(sys.argv[1]).resolve()
RTL = (here / "../rtl/serv/rtl").resolve()
FILES = {path.name for path in RTL.glob("*.v")}


def places(work: pathlib.Path) -> dict[str, list[tuple[str, str, int, list]]]:
    """Return the ports of the cells that come from the RTL, by their source text."""
    subprocess.run(["yosys", "-q", "-p", f"read_rtlil {work}/elaborated.il; json -o {work}/elaborated.json"], check=True)
    found: dict[str, list[tuple[str, str, int, list]]] = {}
    for cell, info in json.loads((work / "elaborated.json").read_text())["modules"]["serv_refine"]["cells"].items():
        source = info["attributes"].get("src", "").split("|")[-1].split("/")[-1]
        if source.split(":")[0] not in FILES or info["type"] in ("$check", "$anyseq", "$scopeinfo"):
            continue
        for port, bits in sorted(info["connections"].items()):
            if port not in ("CLK", "EN") or info["type"] not in ("$dff", "$memrd_v2", "$memwr_v2"):
                found.setdefault(source, []).append((cell, port, len(bits), bits))
    return found


def choose(found: dict[str, list[tuple[str, str, int, list]]]) -> list[tuple[str, str]]:
    """Return the description of each error, and the command of Yosys that plants it."""
    r = random.Random(SEED)
    errors = []
    for source in r.sample(sorted(found), COUNT):
        cells = sorted({cell for cell, *_ in found[source]}, key=lambda name: (len(name), name))
        cell = r.choice(cells)
        _, port, width, bits = r.choice([entry for entry in found[source] if entry[0] == cell])
        bit = r.randrange(width)
        kinds = ["inv", *(["const0"] if bits[bit] != "0" else []), *(["const1"] if bits[bit] != "1" else []), *(["cnot1"] if width > 1 else [])]
        kind = r.choice(kinds)
        control = r.choice([other for other in range(width) if other != bit]) if kind == "cnot1" else None
        name = cell if cell.startswith("$") else "\\" + cell
        command = f"mutate -mode {kind} -module serv_refine -cell {name} -port {port} -portbit {bit}" + (f" -ctrlbit {control}" if control is not None else "")
        text = {"inv": "is inverted", "const0": "is 0", "const1": "is 1", "cnot1": f"is inverted if bit {control} is 1"}[kind]
        kind_of_cell = "one of the cells" if len(cells) > 1 else "the cell"
        errors.append((f"{source} {port}[{bit}] {text}, in {kind_of_cell}", command))
    return errors


def same(number: int, command: str) -> bool:
    """Prove that the changed logic is the unchanged one, with each register cut into an output and an input."""
    work = out / str(number)
    side = "read_rtlil {}/core/cut.il\n{}\nexpose -evert-dff\ndesign -stash {}\n"
    (work / "same.ys").write_text(side.format(out, "", "gold") + side.format(out, command, "gate") + """design -copy-from gold -as gold serv_refine
design -copy-from gate -as gate serv_refine
miter -equiv -flatten -make_outputs gold gate miter
hierarchy -top miter
opt -full
sat -verify -prove trigger 0 miter
""")
    done = subprocess.run(["timeout", "3000", "yosys", work / "same.ys"], capture_output=True, text=True)
    (work / "same.log").write_text(done.stdout + done.stderr)
    return done.returncode == 0 and "SAT proof finished - no model found: SUCCESS!" in done.stdout


COMPARED = "ibus_cyc ibus_adr dbus_cyc dbus_we dbus_adr dbus_dat dbus_sel Done mdu_valid ext_rs1 ext_rs2 ext_funct3".split()
COMPARE = """
  wire [3:0] sel2; wire [31:0] iadr2, dadr2, dat2, rs1, rs1_2, rs2, rs2_2; wire icyc2, dcyc2, we2, done2, val, val2; wire [2:0] op, op2;
  wire [31:0] mask = {{8{dbus_sel[3]}}, {8{dbus_sel[2]}}, {8{dbus_sel[1]}}, {8{dbus_sel[0]}}};
  serv_gate u(.clk(clk), .rst(rst), .timer_irq(irq), .ibus_rdt(word), .dbus_rdt(mine ? mem : data), .ibus_ack(iack), .dbus_ack(dack),
    .AnyT(@T@), .AnyMem(@MEM@), .AnyW(data), .AnyRes(32'd@RESULT@), .ibus_cyc(icyc2), .ibus_adr(iadr2), .dbus_cyc(dcyc2), .dbus_we(we2), .dbus_adr(dadr2),
    .dbus_dat(dat2), .dbus_sel(sel2), .Done(done2), .mdu_valid(val2), .ext_rs1(rs1_2), .ext_rs2(rs2_2), .ext_funct3(op2));
  wire differ = ibus_cyc !== icyc2 | dbus_cyc !== dcyc2 | Done !== done2 | val !== val2 | (ibus_cyc & ibus_adr !== iadr2) | (val & {op, rs1, rs2} !== {op2, rs1_2, rs2_2})
    | (dbus_cyc & ({dbus_we, dbus_sel, dbus_adr} !== {we2, sel2, dadr2} | (dbus_we & ((dbus_dat ^ dat2) & mask) !== 32'd0)));
  always @(posedge clk) if (started & differ) $display("EVENT differ");
endmodule
"""


def compare(number: int) -> str:
    """Run random programs on the unchanged and the changed design together, and return in how many cycles their requests differ, or an error."""
    work, differ, steps = out / str(number), 0, 0
    for seed in (0, *planted.SEEDS):
        words = planted.program(seed or 1)[: 999 if seed else 12]
        rom = "\n".join(f"    10'd{i}: ins = 32'h{word:08x};" for i, word in enumerate(words))
        bench = planted.BENCH.replace("@ROM@", rom).replace("    .\\mdu.div_ready", "    .mdu_valid(val), .ext_rs1(rs1), .ext_rs2(rs2), .ext_funct3(op), .\\mdu.div_ready")
        bench = bench.removesuffix("endmodule\n") + COMPARE
        for key, value in {"@RESULT@": str(planted.RESULT), "@T@": "30'h1ff" if seed else "30'h1", "@MEM@": "32'd0" if seed else "32'h00010000 | 16'h1234"}.items():
            bench = bench.replace(key, value)
        (work / f"pair{seed}.v").write_text(bench)
        script = ""
        for name, design, signals in (("serv_refine", out / "core", {*planted.SIGNALS, *COMPARED}), ("serv_gate", work, COMPARED)):
            script += f"""read_rtlil {design}/theorem.il
delete t:$assert t:$assume
expose {' '.join('w:' + signal for signal in sorted(signals))}
delete t:$anyseq t:$anyconst
connect -set mdu.o_mdu_rd 32'd{planted.RESULT}
setundef -undriven -zero
opt_clean
rename serv_refine {name}
design -stash {name}
"""
        script += f"""design -copy-from serv_refine serv_refine
design -copy-from serv_gate serv_gate
read_verilog {work}/pair{seed}.v
hierarchy -check -top bench
proc
flatten
opt_clean
sim -clock clk -zinit -n {52 * len(words)} bench
"""
        (work / f"pair{seed}.ys").write_text(script)
        done = subprocess.run(["timeout", "1200", "yosys", work / f"pair{seed}.ys"], capture_output=True, text=True)
        (work / f"pair{seed}.log").write_text(done.stdout + done.stderr)
        if done.returncode or "End of script" not in done.stdout:
            return f"ERROR: simulation, see {work}/pair{seed}.log"
        differ += done.stdout.count("EVENT differ")
        steps += done.stdout.count("EVENT done")
    return f"the requests differ in {differ} cycles of {steps} instructions"


def harmless(number: int, command: str, how: str) -> tuple[bool, str]:
    """Show that an error which the proof does not find is harmless."""
    if how == "same":
        good = same(number, command)
        return good, "the logic is the same, as SAT proves" if good else "NOT the same logic"
    text = compare(number)
    return "differ in 0 cycles" in text, text


def run(number: int, command: str) -> str:
    """Build the changed design and return what the induction says."""
    work = out / str(number)
    work.mkdir(parents=True, exist_ok=True)
    script = (out / "core/build2.ys").read_text().replace(str(out / "core") + "/refine", f"{work}/refine").replace(str(out / "core") + "/theorem", f"{work}/theorem")
    read = f"read_rtlil {out}/core/elaborated.il\n"
    if script.count(read) != 1:
        return "ERROR: build2.ys"
    (work / "build.ys").write_text(script.replace(read, read + command + "\n"))
    build = subprocess.run(["yosys", "-q", "-l", work / "build.log", work / "build.ys"], capture_output=True, text=True)
    if build.returncode:
        return f"ERROR: build, see {work}/build.log"
    for part in ([], ["-i"]):
        solver = subprocess.run(["timeout", "3000", "yosys-smtbmc", "-s", "bitwuzla", "--presat", *part, "-t", "1", work / "refine.smt2"], capture_output=True, text=True)
        log = re.sub(r"[\r\b]", "\n", solver.stdout + solver.stderr)
        (work / f"induction{len(part)}.log").write_text(log)
        failed = re.findall(r"Assert failed in serv_refine: (\S+)", log)
        if "Status: FAILED" in log and failed:
            return f"fails at {failed[0]}"
        if "Status: PASSED" not in log or solver.returncode:
            return f"ERROR: no answer, see {work}"
    return "passes"


def main() -> None:
    jobs = int(sys.argv[2]) if len(sys.argv) > 2 else 2
    sim.copy(out / "core")
    if error := sim.build(out / "core", RTL):
        sys.exit(error)
    cut = "delete t:$check t:$print t:$anyseq; memory_map; async2sync; setundef -undriven -expose"
    subprocess.run(["yosys", "-q", "-p", f"read_rtlil {out}/core/elaborated.il; {cut}; write_rtlil {out}/core/cut.il"], check=True)
    found = places(out / "core")
    errors = choose(found)
    print(f"{len(found)} source texts in the elaborated RTL, {COUNT} chosen with seed {SEED}", flush=True)
    known = {}
    for line in (here / "chosen.txt").read_text().splitlines():
        if line and not line.startswith("#"):
            number, text, how, reason = line.split(" ||| ")
            if how not in ("same", "claims") or not 1 <= int(number) <= COUNT:
                sys.exit(f"FAIL chosen.txt: {line}")
            known[int(number)] = (text, how, reason)
    wanted = [int(number) for number in sys.argv[3:]] or [0, *range(1, COUNT + 1)]

    def check(number: int) -> tuple[bool, str, str]:
        """Return whether the result is the expected one, the proof and the line for the log."""
        text, command = errors[number - 1] if number else ("the unchanged design", "")
        proof = run(number, command)
        if number == 0:
            return proof == "passes", proof, f"control, {text}: the induction {proof}"
        if number not in known:
            return proof.startswith("fails"), proof, f"{number}, {text}: the induction {proof}"
        listed, how, reason = known[number]
        shown, result = harmless(number, command, how) if proof == "passes" else (False, "not expected")
        return shown and listed == text, proof, f"{number}, {text}: the induction {proof}; {result}. {reason}"

    good, first = True, 0
    with concurrent.futures.ThreadPoolExecutor(jobs) as pool:
        for number, (fine, proof, line) in zip(wanted, pool.map(check, wanted)):
            good &= fine
            word = "FAIL" if not fine else "PASS" if number == 0 else "HARMLESS" if number in known else "CAUGHT"
            print(f"{word} {line}", flush=True)
            if not first and "fails at thm_" in proof:
                first = number
    if first:
        text, command = errors[first - 1]
        differs = not same(first, command) and "SAT proof finished - model found: FAIL!" in (out / str(first) / "same.log").read_text()
        requests = compare(first)
        fine = differs and "cycles of" in requests and "differ in 0 cycles" not in requests
        good &= fine
        print(f"{'PASS' if fine else 'FAIL'} control of the two ways, error {first}: {'not the same logic' if differs else 'NO ANSWER'}; {requests}")
    elif not sys.argv[3:]:
        good = False
        print("FAIL control of the two ways: no error makes a claim fail")
    sys.exit(not good)


if __name__ == "__main__":
    main()
