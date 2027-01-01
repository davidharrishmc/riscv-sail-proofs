# An error of Sail's SystemVerilog export that this proof repairs

This is an error of Sail 0.20.3, `sail --sv`, not of the core. It is also in the main branch of Sail at 7e51139a (2026-12-30).
The [issue of Sail](https://github.com/rems-project/sail/issues/1913) has a patch that fixes this example.

**Problem.** The generated module can lose an exception. The function `f` in `dut.sail` calls `may_throw`, which throws, and then `check` twice, which never throws but contains an `exit()`.
The exception output of the module `f` is connected to a call of `check`, so nobody sees the exception of `may_throw`.

**Reproduction.** `run.sh` runs `dut.sail` in the interpreter and as SystemVerilog in Verilator. `top(0x00)` should be 0xEE, the value of the `catch`:

    == interpreter
    top(0x00) = 0xEE
    top(0x05) = 0x05
    == SystemVerilog
    top(0x00) = 0x00
    top(0x05) = 0x05

In sail-riscv 0.17.1 the modules `mmio_read` and `translate_vs_stage` have their exception output connected in this way.

**Cause.** A call of a function with an `exit` also writes the exception flag. `get_final_names` in `src/sail_sv_backend/jib_sv.ml` takes the last write of the flag from a topological sort of the data dependencies.
Nothing reads the flag of the first `check`, so it is not ordered against the others and can come out as the last one.

**Repair.** `join` in `proof/common/sail_sv.py` gives the module the OR of its own exception output and of every exception that nothing reads, and stops if one is still lost.
