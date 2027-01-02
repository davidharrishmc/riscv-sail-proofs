#!/usr/bin/env python3
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Plant one error at a time in a copy of the RTL of SERV or of the statement, and show that it is found.

Usage: run.py <output directory> [jobs] [bug...]

Random instructions run on the changed RTL with the theorem beside it, in the simulator of Yosys, and a claim (thm_*) has to fail before any
assumption (env_*).  The control is the unchanged RTL with the same instructions, bus delays and interrupts: nothing may fail, and the log
has to show that it takes interrupts, traps and returns.  Each run follows one word of memory: that at 0x7fc for loads and stores, and in a short run that at 4, which the program fetches.
A reset lasts 1 to 4 cycles, the interrupt line can change in any cycle, and the MDU returns any of a few values.  Two more runs have a reset about every 64 cycles.  The other runs have one about every 1,024 cycles.
In the last two runs the instructions use all registers.  The programs have every instruction of RV32IMC, and instructions for CSRs that SERV does not have.
Then the induction of ../proof/core has to fail for the changed RTL too, and to pass for the control.
The changes of the statement leave out more steps or more runs than the README says.  For them, either the induction has to fail, or the comparison of the
assumptions with ../proof/assumptions.txt, or a cover that the unchanged statement reaches must become unreachable within DEPTH cycles.  The control passes all three.
Wrong connections between the core, the model of the MDU and its rule have to be found by ../proof/units/joint.py, because the model gives any result for any operands.
Exits 0 if every error is found in these ways and the control passes.
The errors of the MDU are in ../proof/units/mutants.sh, and those of the comparison with Sail in ../proof/sail/mutants.sh and ../proof/units/sail.sh.
Not in the list, because it changes nothing: without the test of serv_rf_if.v that the register is not x0, a write to x0 reaches the memory of the
registers, but serv_rf_ram.v reads x0 as 0.
"""

import concurrent.futures
import os
import pathlib
import random
import re
import shutil
import subprocess
import sys

here = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(here / "../proof/core"))
import sim  # noqa: E402

out = pathlib.Path(sys.argv[1]).resolve()
jobs = int(sys.argv[2]) if len(sys.argv) > 2 else 2
RTL = (here / "../rtl/serv/rtl").resolve()
SEEDS = (1, 2, 3)  # of the programs
RESETS = (4, 5)  # two runs more, with a reset about every 64 cycles
WIDE = (6, 7)  # two more, in which the instructions use all registers and not only a few
# name: file, text, its replacement, what goes wrong
BUGS = {
    "slt_sign": ("serv_alu.v", "i_op_b[B]  & i_cmp_sig", "i_op_b[B]", "SLTU, BLTU and BGEU take the second operand as signed"),
    "sb_offset1": ("serv_bufreg2.v", "       (!i_bytecnt[1] & !i_lsb[0])     |\n       (!i_bytecnt[0] & !i_lsb[1]);", "       (!i_bytecnt[1] & !i_lsb[0]);", "SB at a byte address of 1 modulo 4 stores another byte of the register"),
    "sub_carry": ("serv_alu.v", "i_en ? add_cy : i_sub", "i_en ? add_cy : 1'b0", "SUB is one too small"),
    "eq_start": ("serv_alu.v", "(cmp_r | i_cnt0)", "(cmp_r)", "BEQ and BNE depend on an earlier comparison"),
    "srl_sign": ("serv_bufreg.v", "data[31] & i_sh_signed", "data[31]", "SRL shifts in the sign"),
    "jalr_bit0": ("serv_ctrl.v", "pc_plus_offset[0] & !i_cnt0", "pc_plus_offset[0]", "JALR keeps bit 0 of the sum"),
    "link_size": ("serv_ctrl.v", "i_iscomp ? i_cnt1 : i_cnt2", "i_cnt2", "the next PC after a compressed instruction is 4 further"),
    "tvec_bit1": ("serv_ctrl.v", "(i_csr_pc & !(i_cnt0 || i_cnt1)) : i_jump ? pc_plus_offset_aligned : pc_plus_4;\n         end else if", "(i_csr_pc & !i_cnt0) : i_jump ? pc_plus_offset_aligned : pc_plus_4;\n         end else if", "a trap jumps to bit 1 of mtvec"),
    "lbu_sign": ("serv_mem_if.v", "i_signed & signbit", "signbit", "LBU and LHU extend the sign"),
    "sh_strobe": ("serv_mem_if.v", "i_word | (i_half & i_lsb[1])", "i_word", "SH to the upper half writes one byte"),
    "mis_half": ("serv_mem_if.v", "i_lsb[0] & (i_word | i_half)", "i_lsb[0] & i_word", "a misaligned halfword does not trap"),
    "store_lane": ("serv_bufreg2.v", "(!i_bytecnt[1] & !i_lsb[0])     |\n", "\n", "a store to some bytes has the wrong data"),
    "shift_bit5": ("serv_bufreg2.v", "!(i_shift_op & i_cnt7 & !cnt_en)", "1'b1", "a shift uses bit 5 of the amount"),
    "trap_mie": ("serv_csr.v", "!i_trap & (i_mret ?", "(i_mret ?", "a trap leaves interrupts enabled"),
    "mret_mie": ("serv_csr.v", "i_mret ?  mstatus_mpie", "i_mret ?  1'b1", "MRET always enables interrupts"),
    "load_cause": ("serv_csr.v", "(i_mem_op & i_mem_cmd)", "i_mem_op", "a misaligned load has the cause of a store"),
    "irq_mie": ("serv_csr.v", "i_mtip & mstatus_mie & mie_mtie", "i_mtip & mie_mtie", "an interrupt is taken with MIE = 0"),
    "irq_cause": ("serv_csr.v", "i_trap ? o_new_irq : csr_in[B]", "i_trap ? 1'b0 : csr_in[B]", "an interrupt has the cause of an exception"),
    "csr_clear": ("serv_csr.v", "csr_out & ~d", "csr_out ^ d", "CSRRC toggles bits"),
    "break_tval": ("serv_rf_if.v", "i_mtval_pc ? i_bad_pc : i_bufreg_q", "i_bufreg_q", "mtval after EBREAK is not the PC"),
    "trap_epc": ("serv_rf_if.v", "i_cnt_en & (i_trap | i_csr_en)", "i_cnt_en & i_csr_en", "a trap does not write mepc"),
    "split_fetch": ("serv_aligner.v", "(i_ibus_adr+32'b100)", "(i_ibus_adr)", "the second half of an instruction comes from the first word"),
    "j_imm": ("serv_immdec.v", "{i_ctrl[3] ? signbit : imm24_20[0], imm19_12_20[8:1]};\n\t    if (i_wb_en | (i_cnt_en))", "{imm24_20[0], imm19_12_20[8:1]};\n\t    if (i_wb_en | (i_cnt_en))", "a jump backwards goes to a wrong address"),
    "csr_addr": ("serv_decode.v", "{op26 & op20, !op26 | op21}", "{op26 & op20, !op26}", "mepc and mtval are mixed up"),
    "mul_op": ("serv_decode.v", "co_ext_funct3 = funct3", "co_ext_funct3 = {funct3[2:1], 1'b0}", "the MDU gets a wrong operation"),
    "slt_hang": ("serv_state.v", "(i_rd_alu_en & i_alu_rd_sel1 & last_init)", "1'b0", "SLT never ends"),
    "irq_mem": ("serv_csr.v", "timer_irq & !timer_irq_r", "timer_irq & !timer_irq_r & !i_mem_op", "an interrupt is ignored after a load, a store or FENCE"),
    "data_low": ("serv_bufreg.v", "{data[31:2], 2'b00}", "{data[31:2], 2'b11}", "bits 1:0 of the data address are 3"),
    "fetch_low": ("serv_aligner.v", "ctrl_misal ? (i_ibus_adr+32'b100) : i_ibus_adr", "(ctrl_misal ? (i_ibus_adr+32'b100) : i_ibus_adr) | 32'd3", "bits 1:0 of the fetch address are 3"),
    "reset_data": ("serv_state.v", "assign o_dbus_cyc = ", "assign o_dbus_cyc = i_rst | ", "a data request during reset"),
    "reset_first": ("serv_state.v", "!o_cnt_en & init_done & i_dbus_en & !i_mem_misalign;", "(!o_cnt_en & init_done & i_dbus_en & !i_mem_misalign) | (i_rst & o_cnt_en);", "a data request in the first cycle of a reset, by an instruction that had none"),
    "c_swsp": ("serv_compdec.v", "{4'b0, i_instr[8:7], i_instr[12]", "{4'b0, i_instr[7], i_instr[8], i_instr[12]", "C.SWSP exchanges two bits of the offset"),
    "c_srai": ("serv_compdec.v", "{1'b0, i_instr[10], 5'b0", "{1'b0, 1'b0, 5'b0", "C.SRAI does not extend the sign"),
    "ram_write": ("serv_rf_ram.v", "if (i_wen)", "if (i_wen & ~(i_waddr == 159 & i_wdata == 2'b10))", "bits 31:30 of x9 cannot become 2"),
    "drop_fetch": ("serv_state.v", "assign o_ibus_cyc = ", "reg gap_i; always @(posedge i_clk) gap_i <= o_ibus_cyc; assign o_ibus_cyc = !gap_i & ", "a fetch that waits for its answer is taken back in every second cycle"),
    "drop_data": ("serv_state.v", "assign o_dbus_cyc = ", "reg gap_d; always @(posedge i_clk) gap_d <= o_dbus_cyc; assign o_dbus_cyc = !gap_d & ", "the same for a load or a store"),
    "rf_reset": ("serv_rf_ram_if.v", 'if (reset_strategy != "NONE") begin', "if (1'b0) begin", "the interface of the register memory has no reset"),
    "x1_zero": ("serv_rf_ram.v", "regzero <= !(|i_raddr[$clog2(depth)-1:5-$clog2(width)]);", "regzero <= !(|i_raddr[$clog2(depth)-1:6-$clog2(width)]);", "x1 reads as 0"),
    "res_min": ("serv_top.v", "i_ext_ready ? i_ext_rd:i_dbus_rdt", "i_ext_ready ? (i_ext_rd == 32'h80000000 ? 32'd0 : i_ext_rd):i_dbus_rdt", "the result 0x80000000 of the MDU arrives as 0"),
    "c_addi16sp": ("serv_compdec.v", "{{3 {i_instr[12]}}, i_instr[4:3], i_instr[5], i_instr[2],\n                        i_instr[6], 4'b0", "{{3 {i_instr[12]}}, i_instr[4:3], i_instr[2], i_instr[5],\n                        i_instr[6], 4'b0", "C.ADDI16SP exchanges two bits of the offset"),
    "c_bnez": ("serv_compdec.v", "i_instr[9:7], 2'b00, i_instr[13], i_instr[11:10]", "i_instr[9:7], 2'b00, 1'b0, i_instr[11:10]", "C.BNEZ branches as C.BEQZ"),
    "irq_late": ("serv_csr.v", "wire \ttimer_irq = i_mtip &", "reg mtip_late; always @(posedge i_clk) mtip_late <= i_mtip;\n   wire \ttimer_irq = mtip_late &", "the core takes the interrupt line of the cycle before"),
    "ext_rs1": ("serv_top.v", ".o_ext_rs1  (o_ext_rs1)", ".o_ext_rs1  ({o_ext_rs1[0], o_ext_rs1[31:1]})", "the first operand reaches the MDU rotated by one bit"),
    "ext_rs2": ("serv_top.v", "assign o_ext_rs2 = o_dbus_dat;", "assign o_ext_rs2 = o_ext_rs1;", "the MDU gets the first operand twice"),
    "ext_funct3": ("serv_top.v", ".o_ext_funct3       (o_ext_funct3)", ".o_ext_funct3       ({o_ext_funct3[0], o_ext_funct3[1], o_ext_funct3[2]})", "the bits of the operation reach the MDU in the wrong order"),
    "ext_valid": ("serv_state.v", "MDU & !o_cnt_en & init_done & i_mdu_op", "MDU & !o_cnt_en & init_done", "the MDU gets a request for loads, stores, shifts and branches too"),
    "ext_ready": ("serv_top.v", ".i_mdu_ready    (i_ext_ready)", ".i_mdu_ready    (i_dbus_ack)", "the core does not see the answer of the MDU"),
    "ext_rd": ("serv_top.v", "i_ext_ready ? i_ext_rd:i_dbus_rdt", "i_ext_ready ? {i_ext_rd[30:0], i_ext_rd[31]}:i_dbus_rdt", "the result of the MDU arrives rotated by one bit"),
    "c_jal": ("serv_compdec.v", "4'b0, ~i_instr[15], {OPCODE_JAL}", "5'b0, {OPCODE_JAL}", "C.JAL does not write x1"),
    "c_andi": ("serv_compdec.v", "{{6 {i_instr[12]}}, i_instr[12], i_instr[6:2], 2'b01", "{7'b0, i_instr[6:2], 2'b01", "C.ANDI does not extend the sign"),
    "c_jalr": ("serv_compdec.v", "3'b000, 5'b00001, {OPCODE_JALR}", "3'b000, 5'b00101, {OPCODE_JALR}", "C.JALR writes x5 and not x1"),
    "c_jr": ("serv_compdec.v", "3'b0, 5'b0, {OPCODE_JALR}", "3'b0, 5'b1, {OPCODE_JALR}", "C.JR writes x1"),
    "c_lui": ("serv_compdec.v", "{{15 {i_instr[12]}}, i_instr[6:2], i_instr[11:7]", "{15'b0, i_instr[6:2], i_instr[11:7]", "C.LUI does not extend the sign"),
    "c_mv": ("serv_compdec.v", "{7'b0, i_instr[6:2], 5'b0, 3'b0, i_instr[11:7], {OPCODE_OP}}", "{7'b0, i_instr[6:2], i_instr[11:7], 3'b0, i_instr[11:7], {OPCODE_OP}}", "C.MV adds"),
    "c_xor": ("serv_compdec.v", "3'b100,\n", "3'b110,\n", "C.XOR does OR"),
    "c_or": ("serv_compdec.v", "3'b110,\n", "3'b111,\n", "C.OR does AND"),
    "c_and": ("serv_compdec.v", "3'b111,\n", "3'b110,\n", "C.AND does OR"),
    "c_ebreak": ("serv_compdec.v", "32'h00_10_00_73", "32'h00_00_00_73", "C.EBREAK does ECALL"),
    "alias_cause": ("serv_decode.v", "csr_op         &  op21 & !op20", "csr_op & op26 &  op21 & !op20", "minstret is taken for mstatus only, and not for mcause too"),
    "alias_mie": ("serv_decode.v", "csr_op & !op26 &  op22 & !op20", "csr_op & !op26 &  op22 & !op21 & !op20", "mcounteren is taken for mcause only, and not for mie too"),
    "alias_mip": ("serv_decode.v", "csr_op & !op26 &  op22 & !op20", "csr_op &  op22 & !op20", "mip is taken for mie too, and not for mscratch only"),
    "alias_tvec": ("serv_decode.v", "{op26 & op20, !op26 | op21}", "{op26 & op20, !op26 ^ op21}", "mideleg is taken for mscratch, and not for mtvec"),
    "ram_read": ("serv_rf_ram_if.v", "rtrig1 ? i_rdata[B:0] : rdata1[B:0]", "i_rdata[B:0]", "odd bits of the second operand are wrong"),
}
CORE = here / "../proof/core"
DEPTH = 80  # cycles for the covers of STATEMENT
# changes of the statement.  name: file, text, its replacement, what goes wrong, and before that what finds it: the induction, the list of assumptions, a cover,
# the comparison of the connections of the MDU (joint, ../proof/units/joint.py) or the build
STATEMENT = {
    "no_int_m": ("serv_priv.sv", "if (Ecall | Mret | (Csr", "if (Ecall | Mret | (Instr[6:0] == 7'h33 & Instr[25]) | (Csr", "induction", "no claim for an interrupt on an M instruction"),
    "no_csr_imm": ("serv_priv.sv", "Covered = ~Illegal &", "Covered = ~Illegal & ~(Csr & Instr[14]) &", "induction", "no claim for CSRRWI, CSRRSI and CSRRCI"),
    "no_alias": ("serv_rows.sv", "4'b0??1, 4'b1??0: ;", "4'b0??1, 4'b1??0: Row1 = 1'b1;", "induction", "the claim ends at an instruction for misa"),
    "alias_or": ("serv_priv.sv", "CsrVal = CsrVal | {S.CauseInt", "CsrVal = {S.CauseInt", "induction", "a read of minstret gives mcause only"),
    "no_comp": ("serv_refine.sv", "(Ph == RD1 & ~Covered)", "(Ph == RD1 & (~Covered | Comp))", "induction", "no claim for 16-bit instructions"),
    "more_assumed": ("serv_refine.sv", "assume (~rst | ~mdu.div_ready)", "assume (~(rst | timer_irq) | ~mdu.div_ready)", "list", "an assumption holds in more cycles"),
    "one_more": ("serv_refine.sv", "assign PC4  = SpecPC + 32'd4;", "assign PC4  = SpecPC + 32'd4;\n  always_comb if (timer_irq) env_more: assume (~dbus_ack);", "list", "one more assumption"),
    "around": ("serv_refine.sv", "    env_dack:   assume", "    if (~timer_irq) env_dack: assume", "list", "a condition around an assumption"),
    "less_live": ("serv_refine.sv", "assign Live = ~rst & ~Ended;", "logic Off, Mulhu;\n  assign Mulhu = Ph == RD1 & SInstr[6:0] == 7'h33 & SInstr[25] & SInstr[14:12] == 3'b011;\n  always_ff @(posedge clk) Off <= ~rst & (Off | Mulhu);\n  assign Live = ~rst & ~Ended & ~Off & ~Mulhu;", "induction", "no claim from MULHU on, which the table does not say"),
    "half_memory": ("serv_refine.sv", "T <= AnyT;", "T <= {1'b0, AnyT[30:2]};", "cov_word1", "the tracked word is only in the lower half of memory"),
    "half_loads": ("serv_refine.sv", "SpecMem : AnyW;", "SpecMem : {1'b0, AnyW[30:0]};", "cov_other1", "loads of other words never give bit 31"),
    "model_rs1": ("serv_refine.sv", ".i_mdu_rs1(ext_rs1)", ".i_mdu_rs1(ext_rs2)", "joint", "the model of the MDU gets the second operand twice"),
    "model_rs2": ("serv_refine.sv", ".i_mdu_rs2(ext_rs2)", ".i_mdu_rs2(ext_rs1)", "joint", "the model of the MDU gets the first operand twice"),
    "model_op": ("serv_refine.sv", ".i_mdu_op(ext_funct3)", ".i_mdu_op({ext_funct3[2], ext_funct3[0], ext_funct3[1]})", "joint", "the model of the MDU gets another operation"),
    "model_valid": ("serv_refine.sv", ".i_mdu_valid(mdu_valid)", ".i_mdu_valid(mdu_valid & ~timer_irq)", "joint", "the model of the MDU does not see every request"),
    "model_rst": ("serv_refine.sv", ".i_rst(rst), .i_mdu_rs1", ".i_rst(1'b0), .i_mdu_rs1", "joint", "the model of the MDU gets no reset"),
    "model_clk": ("serv_refine.sv", ".i_clk(clk), .i_rst(rst), .i_mdu_rs1", ".i_clk(~clk), .i_rst(rst), .i_mdu_rs1", "build", "the model of the MDU uses the other edge of the clock"),
    "model_ready": ("serv_refine.sv", ".i_ext_ready(ext_ready)", ".i_ext_ready(ext_ready & ~timer_irq)", "joint", "the core does not see every answer of the model"),
    "model_rd": ("serv_refine.sv", ".i_ext_rd(ext_rd)", ".i_ext_rd({ext_rd[30:0], ext_rd[31]})", "joint", "the result of the model reaches the core rotated by one bit"),
    "rule_a": ("serv_refine.sv", ".A(ext_rs1), .B(ext_rs2), .Rule(MduRule)", ".A(ext_rs2), .B(ext_rs2), .Rule(MduRule)", "joint", "the rule for requests to the MDU does not watch the first operand"),
    "irq_start": ("serv_refine.sv", "Started <= 1'b1;", "Started <= Started | ~timer_irq;", "cov_irqon", "reset lasts at least as long as the first interrupt"),
}


def program(seed: int) -> list[int]:
    """Return instructions, each legal: every kind at least once, in random order, with the sequences that an interrupt, a trap and a return need."""
    r = random.Random(seed)
    wide = seed in WIDE
    reg = lambda: r.randrange(32) if wide and r.randrange(2) else r.choice([0, 1, 5, 6, 8, 9])
    some = lambda: r.randrange(1, 32) if wide and r.randrange(2) else r.choice([1, 5, 6, 8, 9])
    three = lambda: r.randrange(8) if wide else r.randrange(2)  # a register in three bits, x8 to x15
    deck: list[list[int]] = []

    def i_type(op: int, f3: int, imm: int, rs1: int, rd: int) -> int:
        return (imm & 0xFFF) << 20 | rs1 << 15 | f3 << 12 | rd << 7 | op

    def s_type(op: int, f3: int, imm: int, rs1: int, rs2: int) -> int:
        return (imm >> 5 & 127) << 25 | rs2 << 20 | rs1 << 15 | f3 << 12 | (imm & 31) << 7 | op

    for _ in range(6):
        deck.append([r.getrandbits(20) << 12 | some() << 7 | 0x37])  # LUI
        deck.append([i_type(0x13, 0, r.getrandbits(12), some(), some())])  # ADDI
    for f3 in range(8):
        arith = f3 in (1, 5)
        deck.append([i_type(0x13, f3, r.getrandbits(5) if arith else r.getrandbits(12), some(), reg())])
        deck.append([f3 << 12 | some() << 20 | some() << 15 | some() << 7 | 0x33])
        deck.append([0x02000033 | f3 << 12 | some() << 20 | some() << 15 | reg() << 7])  # M
        if f3 in (0, 5):
            deck.append([0x40000033 | f3 << 12 | some() << 20 | some() << 15 | some() << 7])  # SUB, SRA
        if arith:  # a shift by a register with bit 5 set: li x5, 0x21 or more
            deck.append([i_type(0x13, 0, 0x20 | r.getrandbits(5), 0, 5), f3 << 12 | 5 << 20 | some() << 15 | 6 << 7 | 0x33])
        if f3 not in (2, 3):  # branches, also between equal registers after a different comparison
            a = some()
            deck.append([s_type(0x63, f3, r.getrandbits(12), some(), some())])
            deck.append([s_type(0x63, f3, r.getrandbits(12), a, a)])
        if f3 not in (3, 6, 7):  # loads: of any address, and of the word at 0x7fc, which the theorem follows
            deck.append([i_type(0x03, f3, r.getrandbits(12), some(), some())])
            deck.append([i_type(0x03, f3, 0x7FC + r.randrange(4), 0, some())])
        if f3 < 3:
            deck.append([s_type(0x23, f3, r.getrandbits(12), some(), some())])
            deck.append([s_type(0x23, f3, 0x7FC + r.randrange(4), 0, some())])
            deck.append([s_type(0x23, f3, 0x7FC + (2 if f3 == 1 else 0), 0, some())])
    deck += [[r.getrandbits(20) << 12 | reg() << 7 | 0x6F] for _ in range(3)] + [[i_type(0x67, 0, r.getrandbits(12), some(), reg())] for _ in range(3)]
    deck += [[r.getrandbits(20) << 12 | some() << 7 | 0x17], [0x0FF0000F], [0x0000100F], [0x00000073], [0x00000073], [0x00100073], [0x00100073]]
    for csr in (0x300, 0x305, 0x340, 0x341, 0x342, 0x343):
        deck.append([i_type(0x73, r.choice([1, 5]), csr, some(), reg())])
        deck.append([i_type(0x73, r.choice([2, 6]), csr, some(), some())])
        deck.append([i_type(0x73, 3, csr, some(), some())])
    for csr in (0x301, 0x302, 0x303, 0x306, 0x310, 0x344, 0xB00, 0xB02, 0xC02, 0xF11, 0xF12, 0xF14, *(r.getrandbits(12) for _ in range(12))):  # CSRs that SERV does not have, and any
        deck.append([i_type(0x73, r.choice([1, 2, 3, 5, 6, 7]), csr, reg(), reg())])
    deck += [[0x34202073 | some() << 7], [0x30002073 | some() << 7], [r.getrandbits(17) << 15 | some() << 7 | 0xF]]  # csrr of mcause and mstatus, and FENCE with any fields
    for _ in range(12):  # enable the interrupt: li x5, 0x80; csrw mie, x5; csrsi mstatus, 8
        deck.append([0x08000293, 0x30429073, 0x30046073])
    for _ in range(7):  # li x5, 0x100; csrw mepc, x5; csrci or csrsi mstatus, 8; MRET
        deck.append([0x10000293, 0x34129073, r.choice([0x30047073, 0x30046073]), 0x30200073])
    for _ in range(4):  # C.ADDI, C.LI, C.SUB, C.ADD, C.SLLI, C.ADDI4SPN, C.J, C.BEQZ, C.LW, C.SW
        rc, rp = some() << 7, three()
        deck += [[c] for c in (0x8401 | rp << 7 | r.randrange(1, 32) << 2, 0x8001 | rp << 7 | r.randrange(1, 32) << 2)]  # C.SRAI, C.SRLI
        deck += [[0xC002 | r.randrange(16) << 9 | r.choice([1, 2]) << 7 | some() << 2], [0x4002 | r.randrange(8) << 4 | r.randrange(4) << 2 | rc]]  # C.SWSP, C.LWSP
        deck += [[c] for c in (rc | 0x0011, rc | 0x507D, 0x8C05 | rp << 2, rc | 0x9016, rc | 0x000E, 0x0044 | rp << 2, 0xB7FD, 0xC011, 0x4000 | rp << 2, 0xC000 | rp << 2)]
        for _ in range(3):  # C.ADDI16SP with any offset but 0, and C.BNEZ and C.BEQZ with any
            deck.append([0x6101 | r.randrange(1, 32) << 2 | r.randrange(2) << 12])
            deck.append([r.choice([0xC001, 0xE001]) | r.getrandbits(5) << 2 | r.randrange(8) << 10 | rp << 7])
        deck += [[op | three() << 2 | rp << 7] for op in (0x8C21, 0x8C41, 0x8C61)]  # C.XOR, C.OR, C.AND
        deck += [[0x8801 | r.getrandbits(5) << 2 | r.randrange(2) << 12 | rp << 7], [0x2001 | r.getrandbits(11) << 2], [0x8002 | some() << 2 | rc]]  # C.ANDI, C.JAL, C.MV
        deck += [[0x8002 | rc], [0x9002 | rc], [0x9002], [0x6001 | r.randrange(1, 32) << 2 | r.randrange(2) << 12 | r.choice([1, *range(3, 32)]) << 7]]  # C.JR, C.JALR, C.EBREAK, C.LUI
    for f3, op, offsets in ((0, 0x23, range(4)), (1, 0x23, (0, 2)), (0, 0x03, range(4)), (4, 0x03, range(4)), (1, 0x03, (0, 2)), (5, 0x03, (0, 2))):  # stores and loads at every offset
        for offset in offsets:
            value = [r.getrandbits(20) << 12 | 6 << 7 | 0x37, i_type(0x13, 0, r.getrandbits(12), 6, 6)]  # li x6, any value
            deck.append([*value, s_type(op, f3, 0x7FC + offset, 0, 6) if op == 0x23 else i_type(op, f3, 0x7FC + offset, 0, some())])
    r.shuffle(deck)
    # the first two: C.LI x8, 1 and LUI x9 across the words at 0 and 4, for the run that follows the word at 4
    return [0x4405, 0x123454B7, *(word for words in deck for word in words)]


BENCH = """module bench(input clk);
  wire ibus_cyc, dbus_cyc, dbus_we, Done, Undefined, int, trap, mret, div_ready;
  wire [31:0] ibus_adr, dbus_adr, dbus_dat, SpecPC;
  wire [3:0]  dbus_sel;
  reg  started = 0, irq = 0, hit = 0;
  reg  [1:0]  more = 0;                                              // cycles of reset that are left
  reg  [1:0]  iwait = 0, dwait = 0;
  reg  [9:0]  n = 0;
  reg  [31:0] r = 32'h1, mem = @MEM@, ins, data = 32'h80c07f01, res = 32'h80000000;      // r: random bits
  wire [31:0] word;
  wire start = more == 2'd0 & (~started | ((Undefined | hit) & ~div_ready));   // start again where the claim ends, and now and then in any cycle
  wire rst  = start | more != 2'd0;
  wire iack = ibus_cyc & iwait == 2'd0;
  wire dack = dbus_cyc & dwait == 2'd0 & ~rst;
  wire comp = ins[1:0] != 2'b11, second = ibus_adr[31:2] != SpecPC[31:2];
  wire mine = dbus_adr[31:2] == @T@;
  integer b;
  assign word = ibus_adr[31:2] == @T@ ? mem : SpecPC[1] ? (second ? {r[15:0], ins[31:16]} : {ins[15:0], r[15:0]}) : comp ? {r[15:0], ins[15:0]} : ins;
  always @(posedge clk) begin
    started <= 1;
    more    <= start ? r[13:12] : more == 2'd0 ? 2'd0 : more - 2'd1;
    hit     <= @HIT@ | (dbus_cyc & r[3:0] == 4'd9);
    if (r[16:15] == 0) irq <= r[9:8] == 0;
    r       <= {r[30:0], r[31] ^ r[21] ^ r[1] ^ r[0]};
    iwait   <= ~ibus_cyc ? 2'd1 : iwait == 0 ? {1'b1, r[4]} : iwait - 2'd1;
    dwait   <= ~dbus_cyc ? r[6:5] : dwait == 0 ? 2'd1 : dwait - 2'd1;
    if (started & (Done | start)) begin
      n    <= n + 1;
      data <= {r[7:0], r[31:8]};
      res  <= r[18:17] == 0 ? 32'h80000000 : r[18:17] == 1 ? 32'd0 : {r[3:0], r[31:4]};
    end
    if (rst) mem <= @MEM@;
    else if (dack & dbus_we & mine) for (b = 0; b < 4; b = b + 1) if (dbus_sel[b]) mem[8*b+:8] <= dbus_dat[8*b+:8];
    if (started & Undefined) $display("EVENT end");
    if (start & dbus_cyc) $display("EVENT cut");
    if (Done & int) $display("EVENT interrupt");
    if (Done & trap & ~int) $display("EVENT exception");
    if (Done & mret & ~trap) $display("EVENT return");
    if (Done & SpecPC[1]) $display("EVENT half");
    if (Done & ~int & ins[6:0] == 7'h73 & ins[14:12] != 0 & ins[31:20] != 12'h300 & ins[31:20] != 12'h304 & ins[31:20] != 12'h305 & (ins[31:20] < 12'h340 | ins[31:20] > 12'h343))
      $display("EVENT alias");                                                                 // an instruction for a CSR that SERV does not have
    if (start) $display("EVENT reset");
    if (Done) $display("EVENT done");
  end
  always @* case (n)
@ROM@
    default: ins = 32'h00000013;
  endcase
  serv_refine t(.clk(clk), .rst(rst), .timer_irq(irq), .ibus_rdt(word), .dbus_rdt(mine ? mem : data), .ibus_ack(iack), .dbus_ack(dack),
    .AnyT(@T@), .AnyMem(@MEM@), .AnyW(data), .AnyRes(res), .ibus_cyc(ibus_cyc), .ibus_adr(ibus_adr), .dbus_cyc(dbus_cyc), .dbus_we(dbus_we), .dbus_adr(dbus_adr),
    .dbus_dat(dbus_dat), .dbus_sel(dbus_sel), .SpecPC(SpecPC), .Done(Done), .Undefined(Undefined), .\\dut.cpu.new_irq (int), .\\dut.cpu.trap (trap), .\\dut.cpu.mret (mret),
    .\\mdu.div_ready (div_ready));
endmodule
"""
SIGNALS = "ibus_cyc ibus_adr dbus_cyc dbus_we dbus_adr dbus_dat dbus_sel SpecPC Done Undefined dut.cpu.new_irq dut.cpu.trap dut.cpu.mret mdu.div_ready".split()
WANTED = {"done": 500, "interrupt": 10, "exception": 30, "return": 10, "half": 100, "alias": 50, "cut": 5, "reset": 100}  # cut: a reset while a load or store waits


def bench(words: list[int], often: bool = False, short: bool = False) -> str:
    """Return the bench for a program.  often: many resets.  short: follow the word at 4, which the program fetches."""
    rom = "\n".join(f"    10'd{i}: ins = 32'h{word:08x};" for i, word in enumerate(words))
    values = {"ROM": rom, "HIT": "r[5:0] == 6'h15" if often else "r[9:0] == 10'h155", "T": "30'h1" if short else "30'h1ff", "MEM": "32'h00010000 | 16'h1234" if short else "32'd0"}
    return re.sub("@([A-Z]+)@", lambda match: values[match[1]], BENCH)


def runs() -> list[tuple[int, list[int], str]]:
    """Return the number, the instructions and the bench of each run.  0 is the short run that follows the word at 4."""
    return [(0, program(1)[:12], bench(program(1)[:12], short=True))] + [(seed, program(seed)[:999], bench(program(seed)[:999], often=seed in RESETS)) for seed in (*SEEDS, *RESETS, *WIDE)]


def induction(work: pathlib.Path) -> str:
    """Return passes, fails with the first assertion that does, or an error, for the first cycle and the step together."""
    for part in ([], ["-i"]):
        run = subprocess.run(["timeout", "3000", "yosys-smtbmc", "-s", "bitwuzla", "--presat", *part, "-t", "1", work / "refine.smt2"], capture_output=True, text=True)
        log = re.sub(r"[\r\b]", "\n", run.stdout + run.stderr)
        (work / f"induction{len(part)}.log").write_text(log)
        failed = re.findall(r"Assert failed in serv_refine: (\S+)", log)
        if "Status: FAILED" in log and failed:
            return f"fails at {failed[0]}"
        if "Status: PASSED" not in log or run.returncode:
            return f"ERROR: no answer, see {work}"
    return "passes"


def listed(work: pathlib.Path) -> bool:
    """Compare the assumptions of a design with the list."""
    with (work / "list.txt").open("w") as log:
        command = [sys.executable, CORE / "../common/assumptions.py", work / "refine.il", "core", CORE / "../assumptions.txt"]
        return subprocess.run(command, stdout=log, stderr=log).returncode == 0


def units() -> None:
    """Build the designs of ../proof/units, without proofs, for joint.py."""
    subprocess.run([CORE / "../units/check.sh", out / "units"], env={**os.environ, "BUILD_ONLY": "1", "MUTANTS": "0"}, capture_output=True, text=True)


def joint(work: pathlib.Path) -> str:
    """Return the wrong connections of the MDU, or nothing."""
    run = subprocess.run([sys.executable, CORE / "../units/joint.py", work, out / "units"], capture_output=True, text=True)
    return "" if run.returncode == 0 and "ports of the MDU are connected" in run.stdout else (run.stderr.strip().splitlines() or ["ERROR"])[-1].removeprefix("joint.py: ")


def reached(work: pathlib.Path, rtl: pathlib.Path, names: list[str]) -> str:
    """Return reaches, or does not reach, for some covers from reset, or an error."""
    run = subprocess.run([work / "core/cover.sh", work / "cover", "3000", str(DEPTH), rtl, *names], env={**os.environ, "DEFS": ""}, capture_output=True, text=True)
    (work / "cover.txt").write_text(run.stdout + run.stderr)
    if run.returncode == 0 and "PASS covers" in run.stdout:
        return "reaches"
    log = work / "cover/cover.log"
    text = log.read_text() if log.exists() else ""
    return "does not reach" if all(re.search(rf"Unreached cover.*{name}", text) for name in names) and "Status: FAILED" in text else f"ERROR: no answer, see {work}/cover.txt"


def statement(name: str) -> tuple[bool, str]:
    """Build and check one change of the statement."""
    work = out / name
    file, old, new, how, text = STATEMENT[name]
    sim.copy(work)
    error = sim.replace(work / "core" / file, old, new) or sim.build(work, RTL)
    if how == "build":
        good = "ERROR: build" in error and "CLK_POLARITY" in (work / "build.txt").read_text()
        return good, f"{'CAUGHT' if good else 'FAIL'} {name}, in the statement: {'the build refuses it' if good else 'the build: ' + (error or 'passes')} ({text})"
    if error:
        return False, f"FAIL {name}: {error}"
    proof = induction(work) if how == "induction" else "was not run"
    found = "is that of the design" if listed(work) else "is not that of the design"
    cover = f", it {reached(work, RTL, [how])} {how}" if how.startswith("cov_") else ""
    wrong = joint(work) if how == "joint" else ""
    cover += f", joint.py says: {wrong or 'nothing'}" if how == "joint" else ""
    good = {"induction": proof.startswith("fails"), "list": "not that" in found, "joint": " is not " in wrong}.get(how, "does not reach" in cover)
    return good, f"{'CAUGHT' if good else 'FAIL'} {name}, in the statement: the induction {proof}, the list of assumptions {found}{cover} ({text})"


def run(name: str) -> tuple[bool, str]:
    """Build and run one bug, or the control."""
    if name in STATEMENT:
        return statement(name)
    work = out / name
    sim.copy(work)
    shutil.copytree(RTL, work / "rtl")
    error = ""
    if name != "control":
        file, old, new, effect = BUGS[name]
        error = sim.replace(work / "rtl" / file, old, new)
    error = error or sim.build(work, work / "rtl")
    if error:
        return False, f"FAIL {name}: {error}"
    total: dict[str, int] = dict.fromkeys((*WANTED, "end"), 0)
    for seed, words, text in runs():
        failed, log = sim.simulate(work / f"run{seed}", work, text, SIGNALS, 52 * len(words), name != "control")
        for event in total:
            total[event] += len(re.findall(f"EVENT {event}\\b", log))
        if failed != "nothing":
            break
    proof = induction(work)
    if name != "control":
        good = failed.startswith("thm_") and proof.startswith("fails")
        return good, f"{'CAUGHT' if good else 'FAIL'} {name}: {failed} in run {seed}, the induction {proof} ({effect})"
    covers = [how for _, _, _, how, _ in STATEMENT.values() if how.startswith("cov_")]
    cover = reached(work, work / "rtl", covers)
    wrong = joint(work)
    good = failed == "nothing" and proof == "passes" and cover == "reaches" and listed(work) and not wrong and all(total[event] >= least for event, least in WANTED.items())
    return good, f"{'PASS' if good else 'FAIL'} control, the unchanged RTL: {failed} fails, the induction {proof}, it {cover} {' '.join(covers)}, joint.py says: {wrong or 'nothing'}; {total}"


def main() -> None:
    names = sys.argv[3:] or ["control", *BUGS, *STATEMENT]
    if "control" in names or any(STATEMENT.get(name, [""] * 5)[3] == "joint" for name in names):
        units()
    with concurrent.futures.ThreadPoolExecutor(jobs) as pool:
        results = list(pool.map(run, names))
    print("\n".join(text for _, text in results))
    sys.exit(not all(good for good, _ in results))


if __name__ == "__main__":
    main()
