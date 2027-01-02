#!/usr/bin/env python3
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Plant errors in the RTL of SERV at places that this program chooses, and show that the proof refuses them.

Usage: chosen.py <output directory> [jobs] [number...]

The places are in the design that Yosys elaborates from the RTL.  Each cell in it has the lines of the source that it comes from.  The program takes COUNT
different source texts at random, with a fixed seed, then one cell of each, one of its ports, one bit and one kind of error: the bit is inverted, always 0,
always 1, or inverted when another bit of the port is 1.  COUNT and SEED were fixed before the first run.
Then the induction of ../proof/core has to fail for the changed design.  That alone does not show that a program goes wrong.  So the random programs of run.py run
on it from reset, with the theorem beside them, until a claim (thm_*) fails.
chosen.txt lists every error for which the induction does not fail, or only because of a helper invariant, with the reason, and this program
proves for each of them again that it is harmless.  Most of these proofs compare the logic.  The next value of every register and every output have to be the same function of registers and inputs as before:
  same                       always
  same unless <condition>    in every state in which the condition does not hold for the instruction that the decoder holds
Or the whole theorem holds for the changed design, if one helper invariant says something else:
  theorem with <invariant> [and <invariant>...]   the induction passes with these texts of invariants (inv_*, in serv_inv.svh).  No claim and no assumption changes
Each condition is a list of fields of the instruction with their values, such as "op[6]=1 funct3!=0".  Another proof shows that every word for which it holds is in row 1 of
the table of steps that are not covered (../proof/core/serv_rows.sv), interrupted or not.  That the registers of the decoder hold the fields of the instruction is the invariant
inv_dec of ../proof/core.  The SAT solver of Yosys does these proofs.
Exits 0 if the control, which is the unchanged design, passes, and if exactly the errors in chosen.txt are not found and are harmless in the way that the list says.
More controls: without its condition each of these proofs has to fail, and with a part of the condition left out there has to be a word that is not in row 1.
The proof that an error which the induction finds is the same function has to fail too.
"""

import concurrent.futures
import functools
import json
import pathlib
import random
import re
import subprocess
import sys

here = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(here / "../proof/core"))
import sim  # noqa: E402

_arguments, sys.argv = sys.argv, ["run.py", sys.argv[1]]
sys.path.insert(0, str(here))
import run as planted  # noqa: E402

sys.argv = _arguments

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


# field of the instruction: register of the decoder, its bit or None for all of it, and the bits of the instruction word
FIELDS = {f"op[{bit}]": ("opcode", bit - 2, f"Instr[{bit}]") for bit in range(2, 7)} | {
    "funct3": ("funct3", None, "Instr[14:12]"), "csr[0]": ("op20", None, "Instr[20]"), "csr[1]": ("op21", None, "Instr[21]"), "csr[2]": ("op22", None, "Instr[22]"), "csr[6]": ("op26", None, "Instr[26]")}
Condition = list[tuple[str, str, int]]                       # field, = or !=, value


def parse(how: str) -> Condition:
    """Return the condition of an entry of chosen.txt, empty for "same"."""
    if how == "same":
        return []
    parts = [re.fullmatch(r"([^=!]+)(!?=)(\d+)", part) for part in how.removeprefix("same unless ").split()]
    if not how.startswith("same unless ") or not parts or not all(part and part[1] in FIELDS for part in parts):
        sys.exit(f"FAIL chosen.txt: {how}")
    return [(part[1], part[2], int(part[3])) for part in parts if part]


@functools.cache
def names() -> dict[str, list[list[str]]]:
    """Return for each register of the decoder in FIELDS the names of each of its bits after the cut.

    The cut makes a separate input of every name of a register.  Parts of the instruction word have several, and same() says that they are equal.
    """
    nets = json.loads((out / "core/cut.json").read_text())["modules"]["serv_refine"]
    flops = {bit for cell in nets["cells"].values() if "ff" in cell["type"] for bit in cell["connections"]["Q"]}
    bits: dict[int, list[str]] = {}
    for net, info in nets["netnames"].items():
        if not info.get("hide_name") and all(bit in flops for bit in info["bits"]):
            for position, bit in enumerate(info["bits"]):
                bits.setdefault(bit, []).append(f"{net}.q[{position}]")
    return {register: [bits[bit] for bit in nets["netnames"][f"dut.cpu.decode.{register}"]["bits"]] for register in {register for register, _, _ in FIELDS.values()}}


def same(number: int, command: str, condition: Condition) -> str:
    """Prove that the changed logic is the unchanged one, with each register cut into an output and an input, where the condition does not hold.

    It does not hold if one of its parts does not, so there is one proof for each part.  Returns same, not the same, or an error.
    """
    work = out / str(number)
    side = "read_rtlil {}/core/cut.il\n{}\nexpose -evert-dff\ndesign -stash {}\n"
    script = side.format(out, "", "gold") + side.format(out, command, "gate") + """design -copy-from gold -as gold serv_refine
design -copy-from gate -as gate serv_refine
miter -equiv -flatten -make_outputs gold gate miter
hierarchy -top miter
opt -full
"""
    equal = " ".join(f"-set in_{other} in_{first}" for bits in names().values() for first, *others in bits for other in others)
    cases = []
    for field, sign, value in condition:
        register, bit, _ = FIELDS[field]
        wires = [bits[0] for bits in names()[register]] if bit is None else [names()[register][bit][0]]
        for other in [value] if sign == "!=" else [other for other in range(2 ** len(wires)) if other != value]:
            cases.append(" ".join(f"-set in_{wire} 1'd{other >> position & 1}" for position, wire in enumerate(wires)))
    cases = cases or [""]
    script += "".join(f"log {case}\nsat -prove trigger 0 {equal} {case} miter\n" for case in cases)
    file = work / ("same.ys" if condition else "always.ys")
    file.write_text(script)
    done = subprocess.run(["timeout", "3000", "yosys", file], capture_output=True, text=True)
    file.with_suffix(".log").write_text(done.stdout + done.stderr)
    answers = re.findall(r"SAT proof finished - (no model found: SUCCESS|model found: FAIL)", done.stdout)
    if done.returncode or len(answers) != len(cases):
        return f"ERROR: no answer, see {file.with_suffix('.log')}"
    return "not the same" if "model found: FAIL" in answers else "same"


def outside(number: int, condition: Condition) -> str:
    """Prove that the statement leaves out every step with an instruction for which the condition holds: row 1 of the table, interrupted or not.

    Returns outside, covered, which means that there is a word in another row or in none, or an error.
    """
    work = out / str(number)
    holds = " & ".join(f"{FIELDS[field][2]} {'==' if sign == '=' else '!='} {value}" for field, sign, value in condition)
    (work / "outside.sv").write_text(f"""module outside (input logic [31:0] Raw, PC, Rs1Val, Rs2Val, Word, MulDivRes, EPC, input logic TakeInt, output logic Bad, Seen);
  logic [31:0] Instr;
  logic        Illegal, Inside;
  serv_spec spec(.Raw, .PC, .Rs1Val, .Rs2Val, .Word, .MulDivRes, .Instr, .Illegal);
  serv_rows rows(.Instr, .Rs1Val, .EPC, .Illegal, .TakeInt, .Inside);
  assign Bad  = {holds} & (Inside | ~rows.Row1);
  assign Seen = {holds};
endmodule
""")
    (work / "outside.ys").write_text(f"""plugin -i slang
read_slang --top outside {out}/core/core/serv_rows.sv {out}/core/core/serv_spec.sv {work}/outside.sv
prep -top outside -flatten
setundef -undriven -anyseq
sat -prove Bad 0 outside
sat -prove Seen 0 outside
""")
    done = subprocess.run(["timeout", "3000", "yosys", work / "outside.ys"], capture_output=True, text=True)
    (work / "outside.log").write_text(done.stdout + done.stderr)
    answers = re.findall(r"SAT proof finished - (no model found|model found)", done.stdout)
    if done.returncode or len(answers) != 2 or answers[1] == "no model found":  # the second one shows that such words exist
        return f"ERROR: no answer, see {work}/outside.log"
    return "outside" if answers[0] == "no model found" else "covered"


def harmless(number: int, command: str, how: str) -> tuple[bool, str]:
    """Prove that an error which the induction does not find is harmless."""
    condition = parse(how)
    answer = same(number, command, condition)
    if answer != "same":
        return False, f"the logic: {answer}"
    if not condition:
        return True, "the logic is the same"
    always = same(number, command, [])
    if always != "not the same":
        return False, f"without the condition the logic: {always}"
    answer = outside(number, condition)
    if answer != "outside":
        return False, f"the words with {how.removeprefix('same unless ')}: {answer}"
    wider = {outside(number, condition[:part] + condition[part + 1 :]) for part in range(len(condition))}
    if "covered" not in wider:
        return False, f"control: no word is covered with one part of the condition left out: {wider}"
    return True, f"the logic is the {how}, and no step with such a word is covered"


def theorem(number: int, listed: str, how: str) -> tuple[bool, str]:
    """Prove the whole theorem for an error with another text of helper invariants."""
    texts = [re.fullmatch(r"(inv_\w+:) assert \([^;]*\);", text) for text in how.removeprefix("theorem with ").split(" and ")]
    if not all(texts):
        sys.exit(f"FAIL chosen.txt: {how}")
    core = out / f"{number}-theorem-core"
    sim.copy(core)
    file = core / "core/serv_inv.svh"
    lines = file.read_text().splitlines()
    for match in filter(None, texts):
        found = [at for at, line in enumerate(lines) if match[1] in line]
        if len(found) != 1 or not lines[found[0]].endswith(");"):
            return False, f"ERROR: {match[1]} is not on one line"
        lines[found[0]] = lines[found[0]].split(match[1])[0] + match[0]
    file.write_text("\n".join(lines) + "\n")
    if error := sim.build(core, RTL):
        return False, error
    text, command = choose(places(core))[number - 1]  # the names of the cells can differ from those of the first build
    if text != listed:
        return False, f"ERROR: another place: {text}"
    proof = run(number, command, core, out / f"{number}-theorem")
    return proof == "passes", f"with other texts of helper invariants the induction {proof}"


def run(number: int, command: str, core: pathlib.Path = out / "core", work: pathlib.Path | None = None) -> str:
    """Build the changed design and return what the induction says."""
    work = work or out / str(number)
    work.mkdir(parents=True, exist_ok=True)
    script = (core / "build2.ys").read_text().replace(f"{core}/refine", f"{work}/refine").replace(f"{core}/theorem", f"{work}/theorem")
    read = f"read_rtlil {core}/elaborated.il\n"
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


def harm(number: int) -> str:
    """Return the claim that fails in a random program on the changed design, or nothing."""
    work, last = out / str(number), "nothing"
    for seed, words, bench in planted.runs():
        failed, _ = sim.simulate(work / f"run{seed}", work, bench, planted.SIGNALS, 52 * len(words), number != 0)
        last = last if failed == "nothing" else f"{failed} in run {seed}"
        if failed.startswith(("thm_", "ERROR")):
            break
    return last


def main() -> None:
    jobs = int(sys.argv[2]) if len(sys.argv) > 2 else 2
    sim.copy(out / "core")
    if error := sim.build(out / "core", RTL):
        sys.exit(error)
    cut = "delete t:$check t:$print t:$anyseq; memory_map; async2sync; setundef -undriven -expose"
    subprocess.run(["yosys", "-q", "-p", f"read_rtlil {out}/core/elaborated.il; {cut}; write_rtlil {out}/core/cut.il; write_json {out}/core/cut.json"], check=True)
    found = places(out / "core")
    errors = choose(found)
    print(f"{len(found)} source texts in the elaborated RTL, {COUNT} chosen with seed {SEED}", flush=True)
    known = {}
    for line in (here / "chosen.txt").read_text().splitlines():
        if line and not line.startswith("#"):
            number, text, how, reason = line.split(" ||| ")
            if not how.startswith("theorem with "):
                parse(how)
            if not 1 <= int(number) <= COUNT:
                sys.exit(f"FAIL chosen.txt: {line}")
            known[int(number)] = (text, how, reason)
    wanted = [int(number) for number in sys.argv[3:]] or [0, *range(1, COUNT + 1)]

    def check(number: int) -> tuple[bool, str, str]:
        """Return whether the result is the expected one, the proof and the line for the log."""
        text, command = errors[number - 1] if number else ("the unchanged design", "")
        proof = run(number, command)
        if number == 0:
            shown = harm(0)
            return proof == "passes" and shown == "nothing", proof, f"control, {text}: the induction {proof}, and in the random programs {shown} fails"
        if number not in known:
            shown = harm(number)
            return proof.startswith("fails") and shown.startswith("thm_"), proof, f"{number}, {text}: the induction {proof}; from reset {shown} fails"
        listed, how, reason = known[number]
        if how.startswith("theorem with "):
            shown, result = theorem(number, listed, how) if proof.startswith("fails at inv_") else (False, "not expected")
        else:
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
        answer = same(first, errors[first - 1][1], [])
        good &= answer == "not the same"
        print(f"{'PASS' if answer == 'not the same' else 'FAIL'} control of the proofs that an error is harmless: error {first} gives logic that is {answer}")
    elif not sys.argv[3:]:
        good = False
        print("FAIL control of the proofs that an error is harmless: no error makes a claim fail")
    sys.exit(not good)


if __name__ == "__main__":
    main()
