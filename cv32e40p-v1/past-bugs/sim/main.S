# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
# Directed program for the past bugs that need long runs.  A store to 0x700 marks an error; the other stores before "random" must not depend on the bus timing.
# 0x7f0: irq level, 0x7f4: irq level after 600 cycles, 0x7f8: random machine timer interrupt, 0x7fc: end
  .option norvc
  .globl _start
_start: j main
  .balign 256
vecA: j syncA
  .rept 6
  j badvec
  .endr
  j intA
  .rept 24
  j badvec
  .endr
  .balign 256
vecB: j syncB
  .rept 6
  j badvec
  .endr
  j intB
  .rept 24
  j badvec
  .endr
badvec: li t3,0xbad1
  sw t3,0x700(x0)
  j badvec
# marks: bad1 wrong vector, bad2 handler not at mtvec, bad3 mcause, bad4 mepc, bad5 trap from a wrong place, bad6 interrupt although mie is 0
# the interrupt handler must run at the vector that mtvec holds
intA: la t4,vecA+1
  j int
intB: la t4,vecB+1
int: csrr t3,mtvec
  beq t3,t4,1f
  li t4,0xbad2
  sw t4,0x700(x0)
1: csrr t3,mie             # no interrupt may come when mie is 0
  bnez t3,1f
  li t4,0xbad6
  sw t4,0x700(x0)
1: csrr t3,mcause
  li t4,0x80000007
  beq t3,t4,2f
  li t4,0xbad3
  sw t4,0x700(x0)
2: csrr t3,mepc           # must be an instruction of the main program
  la t4,main
  bltu t3,t4,3f
  la t4,end
  bltu t3,t4,4f
3: li t4,0xbad4
  sw t4,0x700(x0)
  la t3,resume
  csrw mepc,t3
4: beqz s7,5f             # s7: leave the one-jump loop
  addi t3,t3,4
  csrw mepc,t3
  sw x0,0x7f0(x0)
  lw t4,0x7f0(x0)
5: mret
syncA:
syncB: csrr t3,mepc       # a synchronous trap must come from the main program, where s9 holds its address or 0 for "any"
  beqz s9,6f
  beq t3,s9,6f
  li t4,0xbad5
  sw t4,0x700(x0)
6: csrr t4,mcause
  bnez s8,7f
  sw t4,0x704(x0)
  sw t3,0x708(x0)
  csrr t4,mstatus
  sw t4,0x70c(x0)
7: addi t3,t3,4
  csrw mepc,t3
  mret
main: la t0,vecA+1
  csrw mtvec,t0
  csrw 0x320,x0
  li s7,0
  li s8,0
  li s9,0
  li a0,3
  li a1,5
# mul followed by ecall and ebreak
  mul a2,a0,a1
  ecall
  mul a3,a1,a1
  ebreak
  sw a2,0x710(x0)
  sw a3,0x710(x0)
# synchronous traps behind a stalled load, with MIE set and clear
  li s2,12
tl: csrsi mstatus,8
  lw a4,0x710(x0)
  ecall
  sw a4,0x714(x0)
  lw a4,0x710(x0)
  .word 0xffffffff
  sw a4,0x714(x0)
  csrci mstatus,8
  lw a4,0x711(x0)
  ebreak
  sw a4,0x714(x0)
  lw a4,0x710(x0)
  addi a5,a4,1
  ecall
  sw a5,0x714(x0)
  csrw mscratch,s2
  .word 0xffffffff
  csrr a5,mscratch
  sw a5,0x714(x0)
  addi s2,s2,-1
  bnez s2,tl
# minstret around stalled loads, stores, divides, fences, and written behind a stalled load
  li s2,12
cl: lw a4,0x710(x0)
  csrr s3,minstret
  lw a4,0x710(x0)
  csrr s4,minstret
  lw a4,0x711(x0)
  addi a5,a4,1
  csrr s5,minstret
  sub s4,s4,s3
  sub s5,s5,s3
  sw s4,0x718(x0)
  sw s5,0x718(x0)
  li t0,1000
  lw a4,0x710(x0)
  csrw minstret,t0
  csrr s3,minstret
  sw s3,0x718(x0)
  lw a4,0x711(x0)
  csrw minstret,t0
  nop
  csrrs s3,minstret,a0
  csrr s4,minstret
  sw s3,0x718(x0)
  sw s4,0x718(x0)
  lw a4,0x710(x0)
  csrrw s3,minstret,t0
  lw a4,0x710(x0)
  csrrc s4,minstret,a0
  csrr s5,minstret
  sub s3,s3,x0
  sw s4,0x718(x0)
  sw s5,0x718(x0)
  div a5,t0,a0
  csrr s3,minstret
  csrw minstret,t0
  div a5,t0,a1
  csrr s4,instret
  sw s3,0x718(x0)
  sw s4,0x718(x0)
  li t1,4                 # stop and start the counter behind a stalled load
  lw a4,0x710(x0)
  csrw 0x320,t1
  nop
  nop
  csrr s3,minstret
  lw a4,0x711(x0)
  csrw 0x320,x0
  nop
  nop
  csrr s4,minstret
  sw s3,0x718(x0)
  sw s4,0x718(x0)
  lw a4,0x710(x0)
  csrw minstreth,a0
  lw a4,0x710(x0)
  csrr s5,minstreth
  sw s5,0x718(x0)
  csrw minstret,t0        # fence, fence.i and ecall
  lw a4,0x710(x0)
  fence
  csrr s3,minstret
  lw a4,0x710(x0)
  fence.i
  csrr s4,minstret
  sw s3,0x71c(x0)
  sw s4,0x71c(x0)
  addi s2,s2,-1
  bnez s2,cl
# load, taken branch, instruction that depends on the load
  li s2,12
bl: sw s2,0x720(x0)
  li a4,7
  lw a4,0x720(x0)
  bnez s2,1f
  addi a4,a4,100
  addi a4,a4,100
1: lw a5,0x720(x0)
  add a5,a5,a4
  sw a5,0x724(x0)
  addi s2,s2,-1
  bnez s2,bl
# a loop of one jump ends by an interrupt
  li s7,1
  li t1,0x80
  csrw mie,t1
  csrsi mstatus,8
  sw t1,0x7f4(x0)
  j .
  sw s7,0x728(x0)
  li s7,0
random: li s8,1           # from here on with random interrupts
  li t1,1
  sw t1,0x7f8(x0)
  li s2,600
  la s3,vecA+1
  la s4,vecB+1
  li s11,0x80
  li s5,0x4321c           # not in the program
rl: la s9,3f
  csrw mie,x0             # an interrupt that waits may come only right after the first csrw of the pair
  .rept 20
  addi a5,a5,1
  .endr
  csrw mie,s11
  csrw mie,x0
  addi a5,a5,1
  addi a5,a5,1
  csrw mie,s11
  lw a4,0x710(x0)
  csrw mepc,s5
resume: addi a5,a5,1
  lw a4,0x710(x0)
  addi a5,a4,1
  csrw mepc,s5
  addi a5,a5,1
  lw a4,0x711(x0)
  csrw mcause,a0
  addi a5,a5,1
  lw a4,0x710(x0)
  csrw mcause,a0
  addi a5,a5,1
  csrw mie,x0
  addi a5,a5,1
  addi a5,a5,1
  csrw mie,s11
  lw a4,0x710(x0)
  csrw mie,x0
  addi a5,a5,1
  csrw mie,s11
  lw a4,0x710(x0)
  csrw mtvec,s4
  addi a5,a5,1
  lw a4,0x711(x0)
  csrw mtvec,s3
  addi a5,a5,1
  mul a5,a4,a0
  lw a4,0x710(x0)       # the illegal instruction waits in decode while the load waits for its grant or data
3: .word 0xffffffff
  addi a5,a5,1
  la s9,4f
  lw a4,0x711(x0)
  mul a5,a4,a0
4: ecall
  sw s2,0x72c(x0)
  addi s2,s2,-1
  bnez s2,rl
  sw x0,0x7f8(x0)
  sw x0,0x7fc(x0)
  j .
end:
