// Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// The outcome of an instruction word that is a load or store, and of a fetch

function w_exception(ctx : ExceptionContext) -> unit = {
  w_cause = exceptionType_bits(ctx.trap);
  w_tval = ctx.excinfo;
  let none2 : bool = match ctx.excinfo2 { None() => true, _ => false };
  let none3 : bool = match ctx.excinst { None() => true, _ => false };
  let none4 : bool = match ctx.ext { None() => true, _ => false };
  w_plain = not(ctx.excinfo_is_gva) & ctx.excinst_offset == zeros() & none2 & none3 & none4;
}

// Returns whether the load or store retires
val wally_access : bits(32) -> bool
function wally_access(w) = {
  w_ram = false;
  w_strb = zeros();
  w_write = zeros();
  match execute(encdec(w)) {
    Retire_Success() => true,
    Trap(p, ctx, pc) => { w_exception(ctx); w_plain = w_plain & p == cur_privilege & pc == PC; false },
    _                => { assert(false); false },
  }
}

// Returns whether the fetch succeeds, the instruction, and whether it is a compressed one
register w_instr : bits(32)
register w_rvc   : bool
val wally_fetch : unit -> bool
function wally_fetch() = {
  w_rvc = false;
  match fetch() {
    F_Error(ctx) => { w_exception(ctx); false },
    F_RVC(h)     => { w_instr = zero_extend(h); w_rvc = true; true },
    F_Base(w)    => { w_instr = w; true },
    _            => { assert(false); false },
  }
}
