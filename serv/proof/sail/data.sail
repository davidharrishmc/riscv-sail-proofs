// Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Stand-in for every other legal instruction that is not in the export: arithmetic, jumps, M, FENCE, FENCE.I, loads and stores.
// jump_equiv.sv, arith_equiv.sv, access_equiv.sv and ../units prove that these write only x1-x31, memory and nextPC, and retire, or trap because of a misaligned address.
// What they write to x1-x31 and memory is left out here.
register w_other : bool
register w_next  : xlenbits
register w_trap  : bool          // a misaligned load or store; access_equiv.sv proves that the official functions return exactly this
register w_store : bool
register w_adr   : xlenbits
union clause instruction = W_OTHER : bits(32)
mapping clause encdec = W_OTHER(w) <-> w when w_other
function clause execute W_OTHER(_) =
  if w_trap then trap(exception_context(if w_store then E_SAMO_Addr_Align() else E_Load_Addr_Align(), w_adr))
  else { nextPC = w_next; RETIRE_SUCCESS }
union clause instruction = W_COTHER : bits(16)
mapping clause encdec_compressed = W_COTHER(h) <-> h when w_other
function clause execute W_COTHER(_) = ExecuteAs(W_OTHER(zeros()))
