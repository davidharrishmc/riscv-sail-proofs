// Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Origin: cv32e40p-v1/proof/sail/data.sail, adapted to cve2
// Stand-in for every other legal instruction that is not in the export: arithmetic, jumps, M, FENCE, FENCE.I, loads and stores.
// jump_equiv.sv, arith_equiv.sv, access_equiv.sv and ../units prove that these write only x1-x31, memory and nextPC, and retire.
// What they write to x1-x31 and memory is left out here.  A load or store may also end in an access fault, at the address w_ftval; access_equiv.sv
// proves that the official LOAD and STORE return exactly this trap.  Its excinst_offset is only for the hypervisor extension, so it is arbitrary.
register w_other : bool
register w_next  : xlenbits
register w_fault : bool
register w_store : bool
register w_ftval : xlenbits
register w_offs  : bits(5)
union clause instruction = W_OTHER : bits(32)
mapping clause encdec = W_OTHER(w) <-> w when w_other
function clause execute W_OTHER(_) =
  if w_fault
  then trap({ exception_context(if w_store then E_SAMO_Access_Fault() else E_Load_Access_Fault(), w_ftval) with excinst_offset = w_offs })
  else { nextPC = w_next; RETIRE_SUCCESS }
union clause instruction = W_COTHER : bits(16)
mapping clause encdec_compressed = W_COTHER(h) <-> h when w_other
function clause execute W_COTHER(_) = ExecuteAs(W_OTHER(zeros()))
