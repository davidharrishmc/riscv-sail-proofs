# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
# Directed program for the planted bugs that only the induction shows.  A store to 0x700 marks a wrong result.
# tb.cpp explains the addresses 0x7f0 to 0x7fc.
# directed.bin was built with: riscv64-unknown-elf-gcc -march=rv32imc_zicsr -mabi=ilp32 -nostdlib -Wl,-Ttext=0 -o directed.elf directed.S
#                              riscv64-unknown-elf-objcopy -O binary directed.elf directed.bin
  .option norvc
  .globl _start
_start: j main
  .balign 256
vec: j handler
  .rept 31
  j badvec
  .endr
badvec: li t3,0xbad1
  sw t3,0x700(x0)
handler: csrr t3,mcause
  bltz t3,isint
  sw t3,0x704(x0)
  csrr t3,mepc
  addi t3,t3,4
  csrw mepc,t3
  mret
isint: csrr t4,mie
  bnez t4,1f
  li t4,0xbad2
  sw t4,0x700(x0)
1: beqz s7,2f
  sw t3,0x704(x0)
  sw x0,0x7f0(x0)
  lw t4,0x7f0(x0)
  addi s6,s6,1
2: mret
good: sw a0,0x708(x0)
  ret
wrong: li t3,0xbad3
  sw t3,0x700(x0)
  ret
main: la t0,vec
  csrw mtvec,t0
  csrw 0x320,x0
  # counter: carry into the high half, ecall not counted
  li t0,-6
  csrw 0xb82,x0
  csrw 0xb02,t0
  nop
  nop
  nop
  nop
  nop
  nop
  nop
  nop
  nop
  nop
  nop
  nop
  csrr t1,0xb82
  csrr t2,0xb02
  sw t1,0x70c(x0)
  sw t2,0x70c(x0)
  csrr t1,0xb02
  ecall
  csrr t2,0xb02
  sub t2,t2,t1
  sw t2,0x70c(x0)
  # load, then jalr to the loaded address, aligned and misaligned
  la s8,good
  sw s8,0x710(x0)
  sw s8,0x719(x0)
  li s2,40
lj: mv a0,s2
  la t1,wrong
  lw t1,0x710(x0)
  jalr t1
  la t1,wrong
  lw t1,0x719(x0)
  jalr t1
  # load followed by bubbles and by a new value of the same register
  sw s2,0x720(x0)
  lw a1,0x720(x0)
  j 3f
  .balign 16
3: nop
  sw a1,0x724(x0)
  lw a2,0x720(x0)
  addi a2,s2,100
  j 4f
  .balign 16
4: sw a2,0x724(x0)
  lw a3,0x720(x0)
  j 5f
  .balign 16
5: addi a3,s2,200
  j 6f
  .balign 16
6: nop
  sw a3,0x724(x0)
  addi s2,s2,-1
  bnez s2,lj
  # MSI and MTI together, vector mode 0
  li s7,1
  li s6,0
  li t0,0x88
  csrw mie,t0
  csrsi mstatus,8
  li s2,20
ip: li s5,0
  addi s5,s6,1
  li t0,0x88
  sw t0,0x7f0(x0)
7: bltu s6,s5,7b
  addi s2,s2,-1
  bnez s2,ip
  # mie cleared while MTI comes and goes
  li s7,0
  csrw mie,x0
  li t0,1
  sw t0,0x7f8(x0)
  li t1,0x80
  li s2,1500
mb: csrw mie,t1
  csrw mie,x0
  sw s2,0x72c(x0)
  addi s2,s2,-1
  bnez s2,mb
  sw x0,0x7f8(x0)
  # sleep, interrupt long after
  csrci mstatus,8
  csrw mie,t1
  li s2,3
sl: sw t1,0x7f4(x0)
  lw t2,0x7f4(x0)
  wfi
  sw x0,0x7f0(x0)
  lw t2,0x7f0(x0)
  sw s2,0x728(x0)
  addi s2,s2,-1
  bnez s2,sl
  sw x0,0x7fc(x0)
8: j 8b
