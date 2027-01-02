#!/usr/bin/env python3
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Show what the past bugs R26 and R30 do, which in the test only the induction noticed.

Usage: only_induction.py <output directory>

R26, reset_misalign: harmless.  The theorem holds for the patched RTL if two helpers are weaker.  inv_msync, which says that the flag for the trap of a misaligned access is
0, says it from the first instruction on and no longer before it.  And the machine of the proof starts mstatus.MIE with the value that the core really has if a stale MRET and a
stale trap meet in reset.  Any value is allowed there, so this changes no claim.  Controls: without one of the two the induction fails, and with both it passes for the unchanged RTL.
R30, bufreg_early: harmful only from an unusual state at power-up.
  Harm: a program runs from that state, and a claim fails.  The unchanged RTL passes, and so does the patched RTL if the carry bit is 0 at power-up.
  Otherwise harmless: the theorem holds for the patched RTL with one more invariant, and with the assumption that the carry bit is 0 in reset while the decoder can hold a
  shift.  Controls: without the assumption or without the invariant the induction fails.
Exits 0 if all this is so.
"""

import pathlib
import shutil
import subprocess
import sys

here = pathlib.Path(__file__).resolve().parent
out = pathlib.Path(sys.argv[1]).resolve()
sys.argv = ["run.py", str(out)]
sys.path.insert(0, str(here / "../planted-bugs"))
import run  # noqa: E402

REFINE, INV = "serv_refine.sv", "serv_inv.svh"
FLAG = "dut.cpu.state.gen_csr.misalign_trap_sync_r == (E.Mis"
MSYNC = (INV, f"inv_msync: assert ({FLAG}", f"inv_msync: assert (Boot | {FLAG}")
START = (REFINE, "dut.cpu.mret ? dut.cpu.gen_csr.csr.mstatus_mpie :", "dut.cpu.mret ? ~dut.cpu.trap & dut.cpu.gen_csr.csr.mstatus_mpie :")
CARRY = (INV, "    inv_icyc:", "    inv_carry: assert (~dut.cpu.bufreg.c_r | (~dut.cpu.decode.opcode[2] & ~(Ph inside {RD1, RD2})));\n    inv_icyc:")
POWER = (REFINE, "  always_comb env_reset:", "  always_comb env_carry: assume (~rst | ~dut.cpu.bufreg.c_r | ~dut.cpu.decode.opcode[2]);\n  always_comb env_reset:")
# what is run: the patch or none, the changes, and what the induction has to do
PROOFS = {
    "R26, with both changes": ("reset_misalign", [MSYNC, START], "passes"),
    "R26, control: without the first": ("reset_misalign", [START], "fails"),
    "R26, control: without the second": ("reset_misalign", [MSYNC], "fails"),
    "R26, control: the unchanged RTL with both": ("", [MSYNC, START], "passes"),
    "R30, with the invariant and the assumption": ("bufreg_early", [CARRY, POWER], "passes"),
    "R30, control: without the assumption": ("bufreg_early", [CARRY], "fails"),
    "R30, control: without the invariant": ("bufreg_early", [POWER], "fails"),
    "R30, control: the unchanged RTL with both": ("", [CARRY, POWER], "passes"),
}


def build(name: str, patch: str, changes: list[tuple[str, str, str]], ones: bool = False) -> pathlib.Path:
    """Build the theorem with a patch of the RTL and changes of the proof.  ones: the memory of the registers gives 1 while it is not read."""
    work = out / name.replace(",", "").replace(":", "").replace(" ", "_")
    run.sim.copy(work)
    shutil.copytree(run.RTL, work / "rtl")
    if ones:
        if error := run.sim.replace(work / "rtl/serv_rf_ram.v", "{width{1'bx}}", "{width{1'b1}}"):
            sys.exit(f"FAIL {name}: {error}")
    if patch:
        subprocess.run(["patch", "-s", "-p1", "-d", work, "-i", here / f"patches/{patch}.patch"], check=True)
    for file, old, new in changes:
        if error := run.sim.replace(work / "core" / file, old, new):
            sys.exit(f"FAIL {name}: {error}")
    if error := run.sim.build(work, work / "rtl"):
        sys.exit(f"FAIL {name}: {error}")
    return work


# One cycle of reset, and then SRLI x5, x0, 0 in each place.  At power-up the decoder holds SRLI with another first register, and the
# interface of that memory holds ones and is about to take two bits.
# The RTL says that the memory of the registers gives an undefined value (x) while it is not read.  Here this is always 1.
BENCH = """module bench(input clk);
  wire ibus_cyc, Done;
  reg  started = 0;
  reg  [1:0] waited = 0;
  wire iack = ibus_cyc & waited == 2'd3;
  always @(posedge clk) begin
    started <= 1;
    waited  <= ibus_cyc & ~iack ? waited + 2'd1 : 2'd0;
    if (Done) $display("EVENT done");
  end
  serv_refine t(.clk(clk), .rst(~started), .timer_irq(1'b0), .ibus_rdt(32'h00005293), .dbus_rdt(32'd0), .ibus_ack(iack), .dbus_ack(1'b0), .AnyT(30'h3fffffff), .AnyMem(32'd0),
    .AnyW(32'd0), .AnyRes(32'd0), .ibus_cyc(ibus_cyc), .Done(Done));
endmodule
"""


def power_up(name: str, patch: str, carry: int) -> str:
    """Run the program from the unusual state at power-up, and return the first claim that fails, or nothing."""
    work = build(name, patch, [], ones=True)
    (work / "bench.v").write_text(BENCH)
    (work / "sim.ys").write_text(f"""read_rtlil {work}/theorem.il
expose w:ibus_cyc w:Done
delete t:$anyseq t:$anyconst
connect -set mdu.o_mdu_rd AnyRes
setundef -undriven -zero
setattr -set init 1'b{carry} w:dut.cpu.bufreg.c_r
setattr -set init 5'b00100 w:dut.cpu.decode.opcode
setattr -set init 3'b101 w:dut.cpu.decode.funct3
setattr -set init 9'h1ff w:dut.cpu.immdec.gen_immdec_w_eq_1.imm19_12_20
setattr -set init 2'b11 w:dut.rf_ram.rdata w:dut.rf_ram_if.rdata0
setattr -set init 5'd1 w:dut.rf_ram_if.rcnt
select -assert-count 7 w:dut.rf_ram_if.rdata0 w:dut.rf_ram_if.rcnt w:dut.cpu.immdec.gen_immdec_w_eq_1.imm19_12_20 w:dut.cpu.bufreg.c_r w:dut.cpu.decode.opcode w:dut.cpu.decode.funct3 w:dut.rf_ram.rdata
read_verilog {work}/bench.v
hierarchy -check -top bench
proc
flatten
opt_clean
sim -clock clk -zinit -n 400 bench
""")
    done = subprocess.run(["timeout", "1200", "yosys", work / "sim.ys"], capture_output=True, text=True)
    log = done.stdout + done.stderr
    (work / "sim.log").write_text(log)
    failed = run.re.findall(r"(?:Assertion|Assumption) \S*?((?:thm|env)_\w+)\S* \(.*?\) failed", log)
    if done.returncode or "End of script" not in log or len(run.re.findall("EVENT done", log)) < 3 or (not failed and "failed" in log.lower()):
        sys.exit(f"FAIL {name}: see {work}/sim.log")
    return failed[0] if failed else "nothing"


good = True
for name, (patch, changes, wanted) in PROOFS.items():
    proof = run.induction(build(name, patch, changes))
    good &= proof.startswith(wanted)
    print(f"{'PASS' if proof.startswith(wanted) else 'FAIL'} {name}: the induction {proof}", flush=True)
for name, patch, carry, wanted in (
    ("R30, from the unusual state at power-up", "bufreg_early", 1, "thm_reg"),
    ("R30, control: the same with the carry bit at 0", "bufreg_early", 0, "nothing"),
    ("R30, control: the unchanged RTL from that state", "", 1, "nothing"),
):
    failed = power_up(name, patch, carry)
    good &= failed == wanted
    print(f"{'PASS' if failed == wanted else 'FAIL'} {name}: {failed} fails", flush=True)
sys.exit(not good)
