# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
# Second directed program: dret in M-mode (R07), the reserved mtvec modes (R12), mip read while mie is 0 (R40)
  .option norvc
  .globl _start
_start: j main
  .balign 256
vec: csrr t4,mcause
  csrr t3,mepc
  sw t4,0x704(x0)
  sw t3,0x708(x0)
  addi t3,t3,4
  csrw mepc,t3
  mret
main: sw x0,0x71c(x0)
  la t0,vec
  addi t1,t0,2
  csrw mtvec,t1
  csrr t2,mtvec
  sw t2,0x710(x0)
  addi t1,t0,3
  csrw mtvec,t1
  csrr t2,mtvec
  sw t2,0x710(x0)
  csrw mtvec,t0
  csrr t2,mtvec
  sw t2,0x710(x0)
  csrw mie,x0
  li t1,0x80
  sw t1,0x7f0(x0)
  .rept 60
  nop
  .endr
  csrr t2,mip
  sw t2,0x714(x0)
  csrw mie,t1
  csrr t2,mip
  sw t2,0x714(x0)
  csrw mie,x0
  sw x0,0x7f0(x0)
  .word 0x7b200073
  sw t1,0x718(x0)
  lw a4,0x710(x0)
  .word 0x7b200073
  sw t1,0x718(x0)
  sw x0,0x7fc(x0)
  j .
