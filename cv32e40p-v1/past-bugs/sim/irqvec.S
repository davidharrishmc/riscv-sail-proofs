# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
# R14: where does the core go when it takes an interrupt?  Every word from 0x100 to 0x4ff jumps to "common" and leaves its own address + 4 in t3.
  .option norvc
  .globl _start
_start: j main
  .balign 256
table: .rept 256
  jal t3,common
  .endr
main: li s0,2
  li t0,0x101
  csrw mtvec,t0
  li t1,0x80
  csrw mie,t1
  sw t1,0x7f0(x0)
  csrsi mstatus,8
  j .
common: sw x0,0x7f0(x0)
  addi t3,t3,-4
  sw t3,0x704(x0)          # the address at which the core arrived
  csrr t4,mcause
  sw t4,0x708(x0)
  addi s0,s0,-1
  beqz s0,done
  li t0,0x201
  csrw mtvec,t0
  .rept 100
  nop
  .endr
  sw t1,0x7f0(x0)
  csrsi mstatus,8
  j .
done: sw x0,0x7fc(x0)
  j .
