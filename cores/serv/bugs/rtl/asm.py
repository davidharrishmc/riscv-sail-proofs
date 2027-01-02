# Write prog.hex for one case of run.sh, and print the address at whose fetch the timer interrupt comes
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
import sys
def I(op,f3,rd,rs1,imm): return (imm&0xfff)<<20|rs1<<15|f3<<12|rd<<7|op
addi=lambda rd,rs,i:I(0x13,0,rd,rs,i)
lui=lambda rd,i:(i<<12)|rd<<7|0x37
def sw(rs2,rs1,i): return ((i>>5)&0x7f)<<25|rs2<<20|rs1<<15|2<<12|(i&31)<<7|0x23
csr=dict(mstatus=0x300,mie=0x304,mtvec=0x305,mscratch=0x340,mepc=0x341,mcause=0x342,mtval=0x343)
csrw=lambda c,rs:I(0x73,1,0,rs,csr[c]); csrr=lambda rd,c:I(0x73,2,rd,0,csr[c])
csrsi=lambda c,i:I(0x73,6,0,i,csr[c])
mret=0x30200073; ecall=0x73; nop=0x13
div=lambda rd,a,b:1<<25|b<<20|a<<15|4<<12|rd<<7|0x33
beq=lambda a,b,o:((o>>12)&1)<<31|((o>>5)&63)<<25|b<<20|a<<15|((o>>1)&15)<<8|((o>>11)&1)<<7|0x63
m={}
def put(a,l):
    for i,x in enumerate(l): m[a//4+i]=x
t=sys.argv[1]
# x30 = 0x1000 (irq off, results from 0x1010), x31 = 0x2000 (end)
pre=[lui(30,1),lui(31,2),addi(5,0,0x100),csrw('mtvec',5),addi(5,0,0x200),csrw('mtval',5),addi(5,0,0x80),csrw('mie',5),csrsi('mstatus',8),nop,nop]
handler=[csrr(10,'mcause'),sw(10,30,0x10),csrr(10,'mepc'),sw(10,30,0x14),csrr(10,'mtval'),sw(10,30,0x18),sw(0,30,0),nop,mret]
end=[csrr(7,'mstatus'),sw(7,30,0x20),sw(0,31,0)]
put(0x200,[addi(5,0,0x666),sw(5,30,0x28),sw(0,31,0)])   # landing place: only reached through mtval
T=len(pre)*4
body={'nop':[nop,nop]+end,'mstatus':[csrr(6,'mstatus'),nop]+end,'mepc':[csrr(6,'mepc'),nop]+end,'mtval':[csrr(6,'mtval'),nop]+end,'branch':[beq(0,5,64),nop]+end}
if t in body: put(0,pre+body[t]); put(0x100,handler)
if t=='ecall':
    put(0,pre+[ecall,nop]+end); put(0x100,[csrr(10,'mcause'),sw(10,30,0x10),sw(0,30,0),sw(0,31,0)])
if t=='mretirq':
    put(0,pre+[addi(5,0,0x80),csrw('mepc',5),mret]); put(0x80,end); T+=8; put(0x100,handler)
if t in('mret2','mret4'):
    put(0,[lui(30,1),lui(31,2),addi(5,0,0x42 if t=='mret2' else 0x40),csrw('mepc',5),mret])
    m[0x40//4]=0x4489<<16|0x4405          # 0x40: c.li x8,1   0x42: c.li x9,2
    put(0x44,[sw(8,30,0x10),sw(9,30,0x14),sw(0,31,0)])
if t=='mie':
    put(0,pre[:8]+[csrr(6,'mie'),sw(6,30,0x10)]+[csrsi('mstatus',8)]+[nop]*4+end); T=11*4; put(0x100,handler)
if t=='miew':
    put(0,pre[:8]+[nop,sw(6,30,0x10)]+[csrsi('mstatus',8)]+[nop]*4+end); T=11*4; put(0x100,handler)
if t=='fence': put(0,[lui(31,2),0x0ff0000f,0x8330000f,sw(0,31,0)])
if t=='reset': put(0,[addi(5,5,1),lui(30,1),lui(31,2),sw(5,30,0x10),addi(6,0,7),div(8,6,6),sw(8,30,0x14),sw(0,31,0)])
if t=='mst0': put(0,[csrr(7,'mstatus'),lui(30,1),lui(31,2),sw(7,30,0x10),sw(0,31,0)])
if t in('irqhalf','irqword'):   # x8 counts; the c.addi at T+0 must run once, the interrupt comes before the one at T+2 (or T+4)
    put(0,pre+[0x0405<<16|0x0405,nop,nop,sw(8,30,0x24)]+end); put(0x100,handler); T+=2 if t=='irqhalf' else 4
if t=='fencei': put(0,[lui(31,2),0x0000100f,sw(0,31,0)])
if t=='mret_twice':   # MIE = 0: a trap, and then MRET two times
    put(0,pre[:7]+[lui(30,1),ecall]); put(0x100,[addi(5,0,0x40),csrw('mepc',5),mret])
    put(0x40,[addi(5,0,0x60),csrw('mepc',5),mret]); put(0x60,[csrr(7,'mstatus'),sw(7,30,0x10),sw(0,31,0)])
if t=='scratch': put(0,[lui(30,1),lui(31,2),csrw('mscratch',0),addi(5,0,-1),csrw('mscratch',5),addi(6,0,0),csrr(7,'mscratch'),sw(7,30,0x10),sw(5,30,0x14),sw(0,31,0)])
if t=='mpie': put(0,pre[:2]+[addi(5,0,0x80),csrw('mstatus',5),csrr(7,'mstatus'),sw(7,30,0x10),sw(0,31,0)])
# interrupts on words that SERV does not know.  0x10200073: SRET, 0x00200073: URET of older versions, 0xc0002373: csrr x6, cycle
odd={'ones':0xffffffff,'sret':0x10200073,'uret':0x00200073,'cycle':0xc0002373,'wfi':0x10500073}
if t in odd: put(0,pre+[odd[t],nop]+end); put(0x100,handler)
# The timer line stays high.  The handler counts in x8, and goes on with another task, at 0x80, where the next interrupt has to come
lost={'lost_nop':nop,'lost_scratch':csrw('mscratch',0),'lost_mie':csrw('mie',0),'lost_swap':I(0x73,1,6,0,0x304),'lost_clear':I(0x73,3,6,5,0x304),'lost_read':csrr(6,'mie')}
if t in lost:
    put(0,pre+[lost[t],nop]+end); put(0x100,[addi(8,8,1),sw(8,30,0x10),addi(6,0,2),beq(8,6,16),addi(5,0,0x80),csrw('mepc',5),mret,sw(0,31,0)])
    put(0x80,[nop,nop,nop,nop,sw(8,30,0x24)]+end)
if t=='save': put(0,pre+[I(0x73,1,6,0,0x304),nop,csrw('mie',6),nop]+end); put(0x100,handler)   # save mie, clear it, restore it
# 16-bit instructions in the last word of a memory of 0x44 bytes: C.NOP and C.J to 0x20, or one 32-bit JAL to 0x20
if t in('last16','last32'):
    put(0,[lui(30,1),lui(31,2),0x0380006f]); put(0x20,[addi(5,0,1),sw(5,30,0x10),sw(0,31,0)]); put(0x40,[0xbff90001 if t=='last16' else 0xfe1ff06f])
if t=='store': put(0,[lui(31,2),sw(31,31,4),sw(0,31,0)])
# csr_<read or write>_<address>: every CSR that SERV has gets another value, MIE = 0 and MTIE = 1.  Then one instruction for the CSR at this address, and a look at all of them:
# the value read at 0x1010, and then mstatus, mtvec, mscratch, mepc, mcause and mtval at 0x1014 to 0x1028.  The bench prints MTIE
# csr_cause_<address>: the same read, after an mcause of 11, which is that of ECALL.  csr_trap_<address>: ECALL after a write of 0x80 to the CSR, with mtvec = 0x100
li=lambda rd,v:[lui(rd,(v+0x800>>12)&0xfffff),addi(rd,rd,v)]
if t.startswith('csr_'):
    kind,number=t.split('_')[1:]; number=int(number,16)
    begin=[lui(30,1),lui(31,2),addi(5,0,0x80),csrw('mie',5),csrw('mstatus',0)]
    for c,v in dict(mtvec=0x100,mscratch=0x22222220,mepc=0x33333330,mcause=11 if kind=='cause' else 0x80000005,mtval=0x44444440).items(): begin+=li(5,v)+[csrw(c,5)]
    one=li(5,0x1555550b)+[I(0x73,1,0,5,number)] if kind=='write' else [addi(5,0,0x80),I(0x73,1,0,5,number),ecall] if kind=='trap' else [I(0x73,2,6,0,number)]
    look=[sw(6,30,0x10)]+[x for k,c in enumerate(['mstatus','mtvec','mscratch','mepc','mcause','mtval']) for x in (csrr(7,c),sw(7,30,0x14+4*k))]
    put(0x200,begin+one+look+[sw(0,31,0)]); put(0,[0x2000006f])
    put(0x80,[addi(8,0,0x80),sw(8,30,0x30),sw(0,31,0)]); put(0x100,[addi(8,0,0x100),sw(8,30,0x30),sw(0,31,0)])   # where the trap goes
open('prog.hex','w').write('\n'.join('@%x %08x'%(a,m[a]) for a in sorted(m))+'\n'); print('%x'%T)
