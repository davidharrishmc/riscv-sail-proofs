#!/usr/bin/env python3
"""prove.py: prove one part of an FPU: one format and one zone, which is a part of the operands.  check.sh runs all parts.

usage: prove.py <fpu> <h|s|d> <zone> <output directory> [--jobs N] [--limit SECONDS] [--only REGEX] [--reuse DIR ...] [--swap FILE=CHANGED ...] [--first]

--only   only the steps whose "<design> <claim>" matches, without the covers and the audit
--reuse  output directories of other parts.  Their answer counts for a step that is written the same, of a design that Yosys reads the same
--swap   read another file in place of a file of the RTL or of the specification: a planted bug.  top:FILE only where the RTL is whole
--first  stop at the first counterexample

A step is a line of lemmas/lemmas.steps or <fpu>/<fpu>.steps.  Every claim is an assertion with a name in a combinational design.
PASS     the solvers that the step names found no counterexample
CHECKED  CaDiCaL found none, and cake_lpr accepted its proof.  "free": with any number in place of each product, which only makes the claim harder
EMPTY    a passed step whose claims no operands reach in this zone.  The audit accepts it only if zone 0 reaches them
FAIL     a counterexample, no answer within the limit, or an error; the line says which
The audit at the end checks that every claim has a step, that no step rests on itself, that whatever is assumed is proved elsewhere, that a lemma is proved
for the parameters with which it is used, and that the theorem is there and assumes only what design.py lists.  test-audit.py tests the audit.
"""
# Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

import argparse
import filecmp
import importlib.util
import os
import re
import resource
import shutil
import signal
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from types import SimpleNamespace

HERE = Path(__file__).resolve().parent
LEMMAS = HERE / "lemmas"
# precision, exponent width, and the number of the format in RISC-V and in CVFPU
FORMATS = {"h": (11, 5, 2), "s": (24, 8, 0), "d": (53, 11, 1)}
SMT = {
    "bitwuzla": ["-s", "bitwuzla"],
    "yices": ["-s", "yices"],
    # these two calculate with whole numbers in place of bits
    "z3int": ["-s", "z3", "-S", "sat.smt=true", "-S", "smt.bv.solver=2"],
    "cvc5int": ["-s", "cvc5", "-S", "--solve-bv-as-int=sum"],
}
TIDY = "opt_clean -purge\nopt -full -noff\nsetundef -undriven -anyseq\nsetundef -anyseq\nopt_clean -purge\n"


def run(command, log, limit):
    """Run a command with its output in a file; False if it fails or takes too long.  Its solver ends with it."""
    with open(log, "w") as file:
        process = subprocess.Popen(command, stdout=file, stderr=subprocess.STDOUT, start_new_session=True)
        try:
            return process.wait(timeout=limit) == 0
        except subprocess.TimeoutExpired:
            os.killpg(process.pid, signal.SIGKILL)
            process.wait()
            file.write("\ntime limit\n")
            return False


def yosys(script, path, limit, plugin=False):
    path.write_text(script)
    return run(["yosys", "-q", *(["-m", "slang"] if plugin else []), "-s", str(path)], path.with_suffix(".log"), limit)


def named(prefix):
    """Yosys selection of the assertions whose own name, after the last instance name, starts with the prefix."""
    return f"t:$assert */{prefix}* */*.* %d */*.{prefix}* */*.{prefix}*.* %d %u %i"


def own_name(cell):
    return re.sub(r"\$.*", "", cell.split("/", 1)[1]).split(".")[-1].strip("\\")


class Part:
    def __init__(self, args):
        self.args = args
        self.out = Path(args.out).resolve()
        self.out.mkdir(parents=True, exist_ok=True)
        if any(self.out.iterdir()):
            sys.exit(f"prove.py: {self.out} is not empty")
        spec = importlib.util.spec_from_file_location("design", HERE / args.fpu / "design.py")
        design = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(design)
        pr, ew, fmt = FORMATS[args.format]
        self.f = SimpleNamespace(pr=pr, ew=ew, fmt=fmt, zone=args.zone)
        if args.zone not in range(design.ZONES):
            sys.exit(f"prove.py: {args.fpu} has zones 0 to {design.ZONES - 1}")
        self.far = design.far(self.f)
        self.zones, self.assumes = design.ZONES, design.ASSUMES
        swap = dict(item.split("=", 1) for item in args.swap)
        self.builds, self.include = design.builds(self.f, HERE / args.fpu, LEMMAS, HERE / "spec", self.out, swap)
        self.steps = []
        self.zone0 = set()
        for file in (LEMMAS / "lemmas.steps", HERE / args.fpu / f"{args.fpu}.steps"):
            for line in file.read_text().splitlines():
                if line and line[0] != "#":
                    where, solvers, claim, *uses = line.split()
                    name, _, only = where.partition("@")
                    if not only or "0" in only or args.format in only:
                        self.zone0.add((name, claim))
                    if not only or str(args.zone) in only or args.format in only:
                        self.steps.append((name, solvers, claim, tuple(uses)))
        (self.out / "steps").write_text("".join(" ".join([d, s, c, *u]) + "\n" for d, s, c, u in self.steps))
        self.log = open(self.out / "log", "w", buffering=1)
        self.failed = 0
        self.found = False
        self.passed = set()
        self.empty = set()

    def say(self, text):
        print(text, flush=True)
        self.log.write(text + "\n")

    def fail(self, text):
        self.failed += 1
        self.say("FAIL " + text)

    def build(self, name, top, parameters, files):
        """Read a design with yosys-slang.  Every design is combinational, so one cycle is all of it."""
        path = self.out / name
        path.mkdir()
        options = [f"-D FP_PR={self.f.pr}", f"-D FP_EW={self.f.ew}"]
        options += [f"-I {directory}" for directory in self.include] + [f"-G {key}={value}" for key, value in parameters.items()]
        script = f"read_slang --top {top} {' '.join(options)} {LEMMAS / 'fp_format.sv'} {' '.join(map(str, files))}\n"
        script += f"hierarchy -check -top {top}\nproc\nflatten\nselect -assert-none t:*dlatch* t:$mem* %u\n"
        # before any other pass, so that every reader of an undriven signal sees the same arbitrary value
        script += "setundef -undriven -anyseq\nsetundef -anyseq\nopt_clean -purge\nchformal -lower\nopt -full -noff\n"
        script += "setundef -undriven -anyseq\nsetundef -anyseq\nopt_clean\ncheck -assert\nselect -assert-none t:$*ff*\n"
        script += "".join(f"tee -q -o {path}/{kind} select -list t:${kind}\n" for kind in ("assert", "assume"))
        script += f"write_rtlil {path}/design.il\n"
        if not yosys(script, path / "build.ys", self.args.limit, plugin=True):
            self.fail(f"{name} does not build, see {path}/build.log")

    def names(self, name, kind="assert"):
        path = self.out / name / kind
        return sorted({own_name(line) for line in path.read_text().splitlines() if line}) if path.exists() else []

    def certificate(self, base, free):
        """The step as a SAT problem, its proof by CaDiCaL, and the check of that proof."""
        limit = self.args.limit
        products = f"techmap -map {LEMMAS}/free.v\nopt_clean\nselect -assert-none t:$mul\n" if free else ""
        script = f"read_rtlil {base}.il\n{products}chformal -cover -remove\ntechmap\naigmap\nopt_clean -purge\nwrite_aiger -ascii {base}.aag\n"
        if not yosys(script, Path(f"{base}.aig.ys"), limit):
            return "error"
        write_cnf(f"{base}.aag", f"{base}.cnf")
        run(["cadical", "-q", "--lrat", "--no-binary", f"{base}.cnf", f"{base}.lrat"], f"{base}.cadical", limit)
        answer = re.search("^s ((UN)?SATISFIABLE)$", Path(f"{base}.cadical").read_text(), re.MULTILINE)
        if not answer or not answer[2]:
            return "counterexample" if answer else "no answer"
        run(["cake_lpr", f"{base}.cnf", f"{base}.lrat"], f"{base}.check", limit)
        return "proved" if re.search("^s VERIFIED UNSAT$", Path(f"{base}.check").read_text(), re.MULTILINE) else "certificate not accepted"

    def smt(self, base, solver):
        run(["yosys-smtbmc", *SMT[solver], "--presat", "-t", "1", f"{base}.smt2"], f"{base}.{solver}", self.args.limit)
        answer = Path(f"{base}.{solver}").read_text()
        return "proved" if "Status: PASSED" in answer else "counterexample" if "Assert failed" in answer else "no answer"

    def step(self, name, solvers, claim, uses, label=None):
        """Prove the claims of a design that start with <claim>, assuming those that start with one of <uses>."""
        if self.args.first and self.found:
            return
        label, start = label or claim, time.time()
        path = self.out / "work" / f"{name}.{label}"
        path.mkdir(parents=True)
        base = path / claim
        script = f"read_rtlil {self.out / name if name != 'far' or label == claim else self.out / label}/design.il\ndelete t:$cover\n"
        for use in uses:
            script += f"select -set lemma {named(use)}\nselect -assert-min 1 @lemma\nchformal -assert2assume @lemma\n"
        script += f"select -set goal {named(claim)}\nselect -assert-min 1 @goal\n"
        # can the claims be reached at all?
        reach = script + "chformal -assert -coverenable @goal\ndelete t:$assert\n" + TIDY + f"dffunmap\nwrite_smt2 -wires {base}.reach.smt2\n"
        script += "select -set others t:$assert @goal %d\ndelete @others\n" + TIDY
        script += f"write_rtlil {base}.il\ndffunmap\nwrite_smt2 -wires {base}.smt2\n"
        if not yosys(script, Path(f"{base}.ys"), self.args.limit) or not yosys(reach, Path(f"{base}.reach.ys"), self.args.limit):
            self.fail(f"{name} {label}: error, see {path}")
            return
        word = "PASS"
        for solver in solvers.split(","):
            if solver in ("certificate", "free_certificate"):
                word, answer = "CHECKED", self.certificate(base, solver == "free_certificate")
            else:
                answer = self.smt(base, solver)
            if answer != "proved":
                self.found = self.found or answer == "counterexample"
                self.fail(f"{name} {label} {solver}: {answer} {time.time() - start:.0f} s, see {path}")
                return
        run(["yosys-smtbmc", *SMT["bitwuzla"], "-c", "-t", "1", f"{base}.reach.smt2"], f"{base}.reach", self.args.limit)
        reached = Path(f"{base}.reach").read_text()
        if "Reached cover" not in reached:
            if "Unreached cover" not in reached:
                self.fail(f"{name} {label}: no answer whether the claims can be reached, see {base}.reach")
                return
            self.empty.add((name, claim))
            self.say(f"EMPTY {name} {label}")
        self.passed.add((name, label))
        self.say(f"{word} {name} {label} {solvers} {time.time() - start:.0f} s")
        shutil.rmtree(path)

    def far_step(self, solvers, claim, uses, distance):
        name = f"{claim}.{distance}"
        top, parameters, files = self.builds["far"]
        self.build(name, top, {**parameters, "D": distance}, files)
        self.step("far", solvers, claim, uses, name)
        shutil.rmtree(self.out / name)

    def cover(self, name):
        """Every cover statement must be reachable, so that the design is not empty."""
        path = self.out / name
        script = f"read_rtlil {path}/design.il\ndelete t:$assert\nselect -assert-min 1 t:$cover\nopt_clean -purge\ndffunmap\nwrite_smt2 -wires {path}/cover.smt2\n"
        done = yosys(script, path / "cover.ys", self.args.limit)
        done = done and run(["yosys-smtbmc", *SMT["bitwuzla"], "-c", "-t", "1", str(path / "cover.smt2")], path / "cover.out", self.args.limit)
        self.say(f"PASS {name} covers") if done else self.fail(f"{name} covers, see {path}/cover.out")

    def complete(self, name, wire, values, condition, what):
        """Whenever the condition holds, the wire has one of the values.  So the cases that are proved one by one are all cases."""
        path = self.out / name / what
        script = f"read_rtlil {self.out / name}/design.il\ndelete t:$assert t:$cover %u\ndffunmap\nwrite_smt2 -wires {path}.smt2\n"
        if not yosys(script, Path(f"{path}.ys"), self.args.limit):
            self.fail(f"{name} {what}: error, see {path}.log")
            return
        width = re.search(rf"^; yosys-smt2-wire {re.escape(wire)} (\d+)$", Path(f"{path}.smt2").read_text(), re.MULTILINE)
        if not width:
            self.fail(f"{name} {what}: no signal {wire}")
            return
        bits = int(width[1])
        cases = [f"(= [{wire}] #b{value:0{bits}b})" if bits > 1 else f"(= [{wire}] {'true' if value else 'false'})" for value in values if value < 2**bits]
        Path(f"{path}.smtc").write_text(f"always\nassert (or (not [{condition}]) false {' '.join(cases)})\n")
        run(["yosys-smtbmc", *SMT["bitwuzla"], "--presat", "-t", "1", "--smtc", f"{path}.smtc", f"{path}.smt2"], f"{path}.out", self.args.limit)
        answer = Path(f"{path}.out").read_text()
        self.say(f"PASS {name} {what}") if "Status: PASSED" in answer else self.fail(f"{name} {what}: not all of them are proved, see {path}.out")

    def parameters(self):
        """The parameters of each lemma where it is proved, and wherever it is used: problems if they differ.  Read from a second, separate translation."""
        lemmas = {build[0]: name for name, build in self.builds.items() if name not in ("core", "top")}
        source = {name: "\n".join(Path(file).read_text(encoding="latin-1") for file in files) for name, (_, _, files) in self.builds.items()}
        probes, keys = {}, {}
        for module in lemmas:
            head = re.search(rf"^module {module} (?:#\(parameter (.*?)\) )?\(", source[lemmas[module]], re.MULTILINE)
            # ASSUME and D only switch assumptions on, and the audit looks at those by their names
            keys[module] = [key for key in re.findall(r"(\w+) = ", head[1] or "") if key not in ("ASSUME", "D")]
            if keys[module]:
                text = f"module probe_{module} #(parameter {', '.join(key + ' = 0' for key in keys[module])}) ();\n"
                text += "".join(f"  wire signed [31:0] par_{key}; assign par_{key} = {key};\n" for key in keys[module])
                probes[module] = text + f"endmodule\nbind {module} probe_{module} #({', '.join(f'.{key}({key})' for key in keys[module])}) probe_{module}();\n"
        found = {}
        for name in self.builds:
            path = self.out / name / "probes"
            Path(f"{path}.sv").write_text("".join(text for module, text in probes.items() if re.search(rf"^module {module}\b", source[name], re.MULTILINE)))
            script = (self.out / name / "build.ys").read_text().splitlines()[0] + f" {path}.sv\nproc\nflatten\nopt_expr\nopt_clean\nwrite_rtlil {path}.il\n"
            if not yosys(script, Path(f"{path}.ys"), self.args.limit, plugin=True):
                return [f"the parameters of {name} cannot be read, see {path}.log"]
            text = Path(f"{path}.il").read_text()
            wires = {wire: (place, module, key) for wire, place, module, key in re.findall(r"^  wire .*?(\S+)(?:  # \\(?:(\S+)\.)?probe_(\w+)\.par_(\w+))$", text, re.MULTILINE)}
            values = dict(re.findall(r"^  connect (\S+) (-?\d+|32's?[01]+)(?:  #.*)?$", text, re.MULTILINE))
            for wire, (place, module, key) in wires.items():
                found.setdefault((name, place, module), {})[key] = values.get(wire)
        problems = []
        for (name, place, module), have in found.items():
            want = found.get((lemmas[module], "", module), {})
            if sorted(have) != sorted(keys[module]) or None in have.values():
                problems.append(f"the parameters of {module} at {name} {place} cannot be read")
            problems += [f"{module} is used with another {key} at {name} {place} than it is proved for" for key in have if have[key] != want.get(key)]
        problems += [f"the parameters of {module} cannot be read where it is proved" for module in lemmas if keys[module] and (lemmas[module], "", module) not in found]
        return problems

    def reused(self, name, solvers, claim, uses, label):
        """The answer of another part to the same question."""
        line = " ".join([name, solvers, claim, *uses])
        for other in map(Path, self.args.reuse):
            if not (other / "steps").exists() or line not in (other / "steps").read_text().splitlines():
                continue
            mine, theirs = self.out / name / "design.il", other / name / "design.il"
            if not theirs.exists() or not filecmp.cmp(mine, theirs, shallow=False):
                continue
            for answer in (other / "log").read_text().splitlines():
                if re.match(rf"(REUSED )?(PASS|CHECKED) {re.escape(name)} {re.escape(label)} ", answer) and f"EMPTY {name} {label}" not in (other / "log").read_text().splitlines():
                    self.passed.add((name, label))
                    self.say("REUSED " + answer.removeprefix("REUSED ") + f" ({other.name})")
                    return True
        return False

    def prove(self):
        start = time.time()
        with ThreadPoolExecutor(self.args.jobs) as pool:
            jobs = [pool.submit(self.build, name, *build) for name, build in self.builds.items()]
            for job in jobs:
                job.result()
            self.say(f"BUILT {len(self.builds)} designs {time.time() - start:.0f} s")
            jobs = []
            if not self.args.only:
                jobs += [pool.submit(self.cover, name) for name in ("core", "top")]
                jobs.append(pool.submit(self.complete, "far", "d", self.far, "en", "distances"))
                jobs.append(pool.submit(self.complete, "core", "zone", range(self.zones), "spec.fin", "zones"))
            for name, solvers, claim, uses in self.steps:
                if self.args.only and not re.search(self.args.only, f"{name} {claim}"):
                    continue
                for distance in self.far if claim == "far_g" else [None]:
                    label = claim if distance is None else f"{claim}.{distance}"
                    if self.reused(name, solvers, claim, uses, label):
                        continue
                    work = (self.step, name, solvers, claim, uses) if distance is None else (self.far_step, solvers, claim, uses, distance)
                    jobs.append(pool.submit(*work))
            for job in jobs:
                job.result()
        if not self.args.only:
            self.audit()
        if not self.passed and not self.failed:
            self.fail("no step was run")
        usage = resource.getrusage(resource.RUSAGE_CHILDREN)
        unit = 1e9 if sys.platform == "darwin" else 1e6
        self.say(f"TIME {time.time() - start:.0f} s with {self.args.jobs} jobs, {usage.ru_utime + usage.ru_stime:.0f} s of CPU time, largest process {usage.ru_maxrss / unit:.1f} GB")
        self.say(f"PART {self.args.fpu} {self.args.format} {self.args.zone}: " + (f"FAILED {self.failed}" if self.failed else f"{'the chosen' if self.args.only else 'ALL'} {len(self.passed)} STEPS PASSED"))
        return self.failed == 0

    def audit(self):
        """That the steps together prove the theorem: the claims thm_ of the design top, for all operands of the zone."""
        problems = self.parameters()
        claims = {name: self.names(name) for name in self.builds}
        problems += [f"top does not have the claim {claim}" for claim in ("thm_result", "thm_flags") if claim not in claims["top"]]
        for name, solvers, claim, _ in self.steps:
            if solvers not in ("certificate", "free_certificate") and len(set(solvers.split(","))) < 2:
                problems.append(f"{name} {claim} has neither a certificate nor two solvers")
        rows = {(name, claim): uses for name, _, claim, uses in self.steps}

        def steps_of(name, claim):
            """The steps that prove a claim that a design contains.  top contains core, and both contain lemmas that are proved alone."""
            mine = [row for row in rows if row[0] == name and claim.startswith(row[1])]
            order = [other for other in claims if other not in (name, "top")]
            if name == "top":
                order = ["core"] + [other for other in order if other != "core"]
            elif name != "core":
                order = [other for other in order if other != "core"]
            for other in order:
                mine = mine or [row for row in rows if row[0] == other and claim in claims[other] and claim.startswith(row[1])]
            return mine

        for name, claim in rows:
            labels = [f"{claim}.{distance}" for distance in self.far] if claim == "far_g" else [claim]
            problems += [f"not passed: {name} {label}" for label in labels if (name, label) not in self.passed]
            if name not in claims or not any(have.startswith(claim) for have in claims[name]):
                problems.append(f"no such claim: {name} {claim}")
        for name, found in claims.items():
            problems += [f"no step proves {name} {claim}" for claim in found if not steps_of(name, claim)]
        # what is assumed: in top the operands, in core what top proves of it, and in a lemma what the core proves where it uses the lemma
        assumed = self.names("top", "assume")
        written = dict(re.findall(r"(\w+): assume \((.*)\);", Path(self.builds["top"][2][-1]).read_text()))
        problems += [f"top assumes {claim}: {written.get(claim)}" for claim in assumed if claim not in self.assumes or written.get(claim) != self.assumes[claim]]
        proofs = {}
        placed = set(claims["core"]) | set(claims["top"])
        for name in claims:
            if name == "top" or not placed.intersection(claims[name]):
                continue  # a lemma that this zone does not use
            for claim in self.names(name, "assume"):
                place, proof = ("top", "pr_" + claim[3:]) if name == "core" else ("core", "ob_" + claim[3:])
                if claim[:3] != "in_" or proof not in claims[place]:
                    problems.append(f"{name} assumes {claim}, which nothing proves")
                else:
                    proofs.setdefault(name, set()).update(steps_of(place, proof))
        state = {}

        def visit(row):
            """Follow what a step uses down to steps that use nothing."""
            if state.get(row) == "open":
                problems.append(f"{row[0]} {row[1]} rests on itself")
            if row in state:
                return
            state[row] = "open"
            below = set(proofs.get(row[0], ()))  # what the design assumes has to be proved without it
            for use in rows[row]:
                found = [claim for claim in claims[row[0]] if claim.startswith(use)]
                if not found:
                    problems.append(f"{row[0]} {row[1]} uses {use}, which does not exist")
                for claim in found:
                    below.update(steps_of(row[0], claim))
            for other in below:
                visit(other)
            state[row] = "done"

        for row in rows:
            visit(row)
        if self.args.zone == 0:
            problems += [f"no operands reach {name} {claim}" for name, claim in self.empty]
        else:
            # the audit of zone 0 fails if no operands reach a claim there, so it is enough that zone 0 has the claim
            problems += [f"no operands reach {name} {claim}" for name, claim in self.empty if name != "core" or (name, claim) not in self.zone0]
        for claim in assumed:
            self.say(f"ASSUME {claim}: {written.get(claim)}")
        for problem in problems:
            self.fail("audit: " + problem)
        self.say(f"PASS audit: {len(rows)} lines, {sum(map(len, claims.values()))} claims") if not problems else None


def write_cnf(aiger, cnf):
    """An operand that satisfies the constraints and breaks a claim, as a SAT problem.  The design has no registers."""
    with open(aiger) as file:
        _, _, inputs, latches, outputs, ands, bads, constraints, *_ = [*file.readline().split(), "0", "0", "0", "0"]
        inputs, latches, outputs, ands, bads, constraints = map(int, (inputs, latches, outputs, ands, bads, constraints))
        if latches or not bads:
            raise ValueError(f"{aiger}: a register, or no claim")
        rows = [[int(x) for x in file.readline().split()] for _ in range(inputs + outputs + bads + constraints + ands)][inputs + outputs :]
    # variable 1 is false; AIGER variable v is CNF variable v + 1
    literal = lambda x: -(x // 2 + 1) if x % 2 else x // 2 + 1
    clauses = [[-1], [literal(row[0]) for row in rows[:bads]]] + [[literal(row[0])] for row in rows[bads : bads + constraints]]
    for out, a, b in rows[bads + constraints :]:
        o, p, q = literal(out), literal(a), literal(b)
        clauses += [[-o, p], [-o, q], [o, -p, -q]]
    with open(cnf, "w") as file:
        file.write(f"p cnf {max(abs(x) for clause in clauses for x in clause)} {len(clauses)}\n")
        file.writelines(" ".join(map(str, clause)) + " 0\n" for clause in clauses)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("fpu", choices=sorted(path.parent.name for path in HERE.glob("*/design.py")))
    parser.add_argument("format", choices=FORMATS)
    parser.add_argument("zone", type=int)
    parser.add_argument("out")
    parser.add_argument("--jobs", type=int, default=2)
    parser.add_argument("--limit", type=int, default=7200)
    parser.add_argument("--only")
    parser.add_argument("--reuse", nargs="*", default=[])
    parser.add_argument("--swap", nargs="*", default=[])
    parser.add_argument("--first", action="store_true")
    sys.exit(0 if Part(parser.parse_args()).prove() else 1)


if __name__ == "__main__":
    main()
