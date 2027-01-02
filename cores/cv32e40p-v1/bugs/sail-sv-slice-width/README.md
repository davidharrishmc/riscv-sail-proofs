# An error of Sail's SystemVerilog export that this proof repairs

This is an error of Sail 0.20.3, `sail --sv`, not of the core. The main branch of Sail at 7e51139a (2026-12-30) gives the right result, so there is no issue for it.

**Problem.** `data[hi .. lo] = v` should keep the width of `data`. When the bounds are not constants, the generated SystemVerilog gives the result the width of the
slice, `hi - lo + 1`. The bits are right, but whatever uses the width later is wrong, for example `length` or a sign extension.

**Reproduction.** `run.sh` runs `slice.sail` in the interpreter and as SystemVerilog in Verilator:

    == interpreter
    top(0x84, true) = 16
    == SystemVerilog
    top(0x84, true) = 8

In sail-riscv 0.17.1 this makes a misaligned `lh` sign-extend from bit 7 of the loaded halfword, because `checked_mem_read` collects the bytes in such a vector.

**Cause.** The new `sail_bits` value is written as `'{{hi - lo + 1}[8:0], (data.sb_bits & ~mask) | ...}`. Its first field should be `data.sb_size`.

**Repair.** `proof/common/sail_sv.py` puts `data.sb_size` there in the generated text, and stops if such an update is left.
