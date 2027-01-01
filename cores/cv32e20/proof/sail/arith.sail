// Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Origin: cv32e40p-v1/proof/sail/arith.sail, adapted to cve2
// Decode and execute an integer or M instruction or FENCE, with the next PC that try_step sets for each size of instruction.
// extract.py replaces the decoder by copies of its single clauses, tried in order.

val wally_arith : (bits(32), bool) -> bool
function wally_arith(w, compressed) = {
  nextPC = if compressed then PC + 2 else PC + 4;
  match execute(encdec(w)) {
    Retire_Success() => true,
    _                => false,
  }
}
