// Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Origin: cv32e40p-v1/proof/sail/jump.sail, adapted to cve2
// Decode and execute LUI, AUIPC, JAL, JALR or a branch, with the next PC that try_step sets for each size of instruction

val wally_jump : (bits(32), bool) -> bool
function wally_jump(w, compressed) = {
  nextPC = if compressed then PC + 2 else PC + 4;
  match execute(encdec(w)) {
    Retire_Success() => true,
    _                => false,
  }
}
