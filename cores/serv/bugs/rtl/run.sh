#!/usr/bin/env bash
# run.sh: where the unmodified RTL of SERV does something else than Sail.  Each case has a control next to it, or the value that is right
# usage: run.sh <new output directory>
# Exits 0 if every case still shows what ../README.md says
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
rtl=$here/../../rtl
mkdir "$1" || exit 1
cd "$1" || exit 1
bin=$(command -v iverilog) || bin=$(ls "$(dirname "$(command -v yosys)")"/../oss-cad-suite-*/bin/iverilog)
bin=$(dirname "$bin")
files=$(ls "$rtl"/serv/rtl/*.v | grep -v synth_wrapper)
# shellcheck disable=SC2086
"$bin/iverilog" -g2012 -s tb -o tb.vvp "$here/tb.v" $files "$rtl/mdu/rtl/mdu_top.v" 2> build.log || { cat build.log; exit 1; }
failed=0
check() { # text, program, interrupt (irq or no), pattern that has to be in the output, options of the bench...
  local text=$1 program=$2 irq=$3 want=$4 trig; shift 4
  trig=$(python3 -I "$here/asm.py" "$program")
  [ "$irq" = no ] || set -- "$@" "+trig=$trig"
  "$bin/vvp" -n tb.vvp "$@" 2>&1 | grep -v readmemh > out.txt
  if tr -d '\n' < out.txt | grep -qE "$want"; then echo "SEEN      $text"; else echo "NOT SEEN  $text"; head -12 out.txt; failed=1; fi
}
s() { echo "store \[0000$1\] = $2"; }
check "control: MRET to 0x40 runs 0x40 and 0x42" mret4 no "$(s 1010 00000001).*$(s 1014 00000002)"
check "MRET to 0x42 also runs 0x40 (right: 0 at 0x1010)" mret2 no "$(s 1010 00000001).*$(s 1014 00000002)"
check "control: interrupt at a word address, the instruction before it runs once" irqword irq "$(s 1014 00000030).*$(s 1024 00000002)"
check "interrupt at a halfword address, the instruction before it runs twice (right: 2)" irqhalf irq "$(s 1014 0000002e).*$(s 1024 00000003)"
check "control: interrupt on a NOP, MIE is 1 again after the handler" nop irq "$(s 1010 80000007).*$(s 1020 00001808)"
check "interrupt on CSRR mstatus, MIE stays 0 after the handler (right: 1808)" mstatus irq "$(s 1010 80000007).*$(s 1020 00001800)"
check "interrupt on CSRR mepc jumps to mtval" mepc irq "$(s 1028 00000666)"
check "interrupt on CSRR mtval jumps to mtval" mtval irq "$(s 1028 00000666)"
check "interrupt on MRET jumps to mtval" mretirq irq "$(s 1028 00000666)"
check "interrupt on ECALL gives mcause 8000000f (right: 80000007)" ecall irq "$(s 1010 8000000f)"
check "control: MTIE is set and the interrupt comes" miew irq "$(s 1010 80000007)"
check "CSRR mie returns 0 and clears MTIE, so no interrupt comes" mie irq "$(s 1010 00000000) *$(s 1020 00001808)"
check "trap with MIE = 0, then MRET twice: MIE is 0 (right: 1)" mret_twice no "$(s 1010 00001800)"
check "MPIE cannot be written (right: 1880)" mpie no "$(s 1010 00001800)"
check "FENCE reads the data bus" fence no "bus read"
check "control: reset during a division, the first instruction runs once" reset no "$(s 1010 00000001).*$(s 1010 00000002)" +rstdiv=2
check "reset as the division finishes: wrong start" reset no "reset again.*bus read" +rstdiv=1
check "div_ready is 1 at power-up: the program never ends" reset no "TIMEOUT" +divx=2
check "MIE keeps an old 1 through reset (right: 1800)" mst0 no "$(s 1010 00001808)" +mie0=1
check "control: memory that answers one cycle after the request, CSRW mscratch" scratch no "$(s 1010 ffffffff).*$(s 1014 ffffffff)"
check "memory that answers in the cycle of the request: CSRW mscratch loses bits 31:30 (right: ffffffff)" scratch no "$(s 1010 3fffffff).*$(s 1014 ffffffff)" +fast=1
check "control: 32-bit JAL in the last word of the memory" last32 no "$(s 1010 00000001)" +last=44
check "C.J in the last halfword of the memory: the core also asks for the word after it" last16 no "fetch \[00000042\] *fetch \[00000046\]" +log=1
check "and stops, if nothing answers there" last16 no "TIMEOUT" +last=44
check "interrupt on 0xffffffff jumps to mtval" ones irq "$(s 1028 00000666)"
check "interrupt on SRET jumps to mtval" sret irq "$(s 1028 00000666)"
check "control: CSRR cycle without an interrupt, MIE stays 1" cycle no "$(s 1020 00001808)"
check "interrupt on CSRR cycle, MIE stays 0 after the handler (right: 1808)" cycle irq "$(s 1010 80000007).*$(s 1020 00001800)"
check "control: interrupt on WFI gives mcause 80000007 and the right mepc" wfi irq "^ *$(s 1010 80000007) *$(s 1014 0000002c)"
# the line stays high, and the handler goes on with another task, where the next interrupt has to come
again="$(s 1010 00000001) *handler, MTIE=1 *$(s 1010 00000002)" never="$(s 1010 00000001) *$(s 1024 00000001)"
check "control: interrupt on a NOP, MTIE is 1 in the handler and the next interrupt comes" lost_nop irq "MTIE=1 *$again" +mtie=1
check "control: the same on CSRW mscratch" lost_scratch irq "MTIE=1 *$again" +mtie=1
check "interrupt on CSRW mie, x0: MTIE is 0 in the handler, no other interrupt comes" lost_mie irq "MTIE=0 *$never" +mtie=1
check "interrupt on CSRRW x6, mie, x0: the same" lost_swap irq "MTIE=0 *$never" +mtie=1
check "interrupt on CSRRC x6, mie, x5 with bit 7: the same" lost_clear irq "MTIE=0 *$never" +mtie=1
check "interrupt on CSRR x6, mie: the same, because mie reads 0" lost_read irq "MTIE=0 *$never" +mtie=1
check "CSRRW x6, mie, x0 and later CSRW mie, x6 loses MTIE, also without an interrupt" save no "end, MTIE=0" +mtie=1
# CSRs that SERV does not have.  csr_read and csr_write store the value read, mstatus, mtvec, mscratch, mepc, mcause and mtval at 0x1010 to 0x1028, and the bench prints MTIE
old() { # the value read, then what differs from the values before, as mstatus=..., mtvec=... and so on; "want" is the output for it
  local value=$1 mstatus=00001800 mtvec=00000100 mscratch=22222220 mcause=80000005 mtie=1; shift
  [ $# = 0 ] || local "$@"
  want="$(s 1010 "$value") *$(s 1014 $mstatus) *$(s 1018 $mtvec) *$(s 101c $mscratch) *$(s 1020 33333330) *$(s 1024 $mcause) *$(s 1028 44444440) *end, MTIE=$mtie"
}
csr() { # name, address, value read, then what a write of 1555550b changes
  local name=$1 address=$2 value=$3; shift 3
  old "$value" ${readback:-}; check "CSRR $name gives $value${readback:+, and then $readback}" "csr_read_$address" no "$want" +mtie=1
  old 00000000 "$@"; check "CSRW $name, 1555550b changes $*" "csr_write_$address" no "$want" +mtie=1
}
both="mstatus=00001808 mcause=0000000b"
csr "mscratch (control)" 340 22222220 mscratch=1555550b
csr "misa" 301 00000100 mtvec=1555550b
csr "mideleg" 303 00000100 mtvec=1555550b
csr "mvendorid" f11 00000100 mtvec=1555550b
csr "mimpid" f13 00000100 mtvec=1555550b
csr "mconfigptr" f15 00000100 mtvec=1555550b
csr "time" c01 00000100 mtvec=1555550b
csr "mip" 344 22222220 mscratch=1555550b
csr "mstatush" 310 00001800 mstatus=00001808
csr "mcountinhibit" 320 00001800 mstatus=00001808
csr "pmpcfg0" 3a0 00001800 mstatus=00001808
csr "pmpaddr0" 3b0 00001800 mstatus=00001808
csr "mcycle" b00 00001800 mstatus=00001808
csr "cycle" c00 00001800 mstatus=00001808
# shellcheck disable=SC2086
for c in "medeleg 302" "marchid f12" "minstret b02" "instret c02"; do csr $c 80001805 $both; done
readback=mtie=0 csr "mcounteren" 306 80000005 mcause=0000000b mtie=0
readback=mtie=0 csr "mhartid" f14 00000000 mtie=0
old 0000000b mcause=0000000b; want=${want/0000000b/22222220}
check "control: CSRR mscratch with mcause = 11, as after ECALL: MIE stays 0" csr_cause_340 no "$want" +mtie=1
for c in "marchid f12" "minstret b02" "instret c02"; do
  old 0000180b $both; check "CSRR ${c% *} with mcause = 11, as after ECALL, sets MIE (right: 1800)" "csr_cause_${c#* }" no "$want" +mtie=1
done
check "control: CSRW mscratch, then ECALL: the trap goes to mtvec, 0x100" csr_trap_340 no "^ *$(s 1030 00000100)"
check "CSRW misa, then ECALL: the trap goes to the value written, 0x80 (right: 100)" csr_trap_301 no "^ *$(s 1030 00000080)"
check "a data request stays for the first cycle of reset, and not longer" store no "first cycle of reset: request 1 *later cycle of reset: request 0 *later cycle of reset: request 0" +rstbus=1
exit $failed
