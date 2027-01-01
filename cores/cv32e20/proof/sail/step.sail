// Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Origin: cv32e40p-v1/proof/sail/step.sail, adapted to cve2
// Stand-ins for what other proofs in this directory cover.  Trusted, with extract.py: the only hand-written Sail in the link.

// What fetch() returns is an input: a word, a compressed instruction, or an access fault at the address w_fpc.
// fetch_equiv.sv compares the official fetch() with the specification.
register w_word  : bits(32)
register w_rvc   : bool
register w_ferr  : bool
register w_fpc   : xlenbits

private function fetch() -> FetchResult =
  if w_ferr then F_Error(exception_context(E_Fetch_Access_Fault(), w_fpc)) else if w_rvc then F_RVC(w_word[15 .. 0]) else F_Base(w_word)

// The official function changes the context only with the hypervisor extension, and says so in its first line
private function transform_exception_context(ctx : ExceptionContext, _info : instr_info) -> ExceptionContext = {
  assert(not(currentlyEnabled(Ext_H)));
  ctx
}
