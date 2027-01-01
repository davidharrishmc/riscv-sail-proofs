# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
# ebreak, ecall and an illegal instruction with MIE set (R43): the handler stores mcause, mepc and mstatus
  .option norvc
  .globl _start
_start: j main
  .balign 256
vec: csrr t4,mcause
  csrr t3,mepc
  csrr t5,mstatus
  sw t4,0x704(x0)
  sw t3,0x708(x0)
  sw t5,0x70c(x0)
  addi t3,t3,4
  csrw mepc,t3
  mret
main: la t0,vec
  csrw mtvec,t0
  .rept 3
  csrsi mstatus,8
  ebreak
  csrr t5,mstatus
  sw t5,0x710(x0)
  csrsi mstatus,8
  ecall
  csrsi mstatus,8
  .word 0xffffffff
  csrci mstatus,8
  ebreak
  .endr
  sw x0,0x7fc(x0)
  j .
