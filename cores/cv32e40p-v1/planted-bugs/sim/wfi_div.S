# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
# Program for sleep_busy, div_zerosign and wb_stall of ../../proof: division by 0, loads next to ALU instructions, and WFI.
# Built like directed.S.
  .globl _start
_start: li sp,0x1000
  li s0,0x800
  li s1,0
  li t0,-5
  li t1,0
  div t2,t0,t1
  sw t2,0(s0)
  rem t2,t0,t1
  sw t2,0(s0)
  li t0,0x80
  csrw mie,t0
  li s2,400
loop:
  sw s1,4(s0)
  addi s1,s1,3
  lw x5,4(s0)
  addi x6,s1,1
  addi x5,s1,7
  sw x5,0(s0)
  sw x6,0(s0)
  lw x7,4(s0)
  addi x8,x7,1
  addi x7,x8,1
  sw x7,0(s0)
  mv s0,s0
  li s0,0x800
  lw x9,4(s0)
  li s1,0
  add s1,x9,x9
  sw s1,0(s0)
  addi s1,x9,3
  wfi
  addi s3,s3,1
  c.addi s3,5
  sw s3,0(s0)
  c.nop
  addi s4,s4,1
  wfi
  sw s4,0(s0)
  addi s2,s2,-1
  bnez s2,loop
  li t0,0x7fc
  sw s3,0(t0)
1: j 1b
