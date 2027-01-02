// Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Origin: cv32e40p-v1/proof/sail/memory.sail, adapted to cve2
// One fetch, load or store through the official fetch(), LOAD, STORE, PMA check and CLINT.  Trusted: the memory below.

// Memory is two arbitrary words, 8 bytes from w_base.  Reading elsewhere fails, so the proof shows that accesses stay in these words.
register w_base  : bits(32)
register w_data  : bits(64)
// The words that the bus answers with an error: one bit for each byte from w_base.  extract.py lets the official functions for memory-mapped
// devices refuse an access that touches such a byte, in the way in which the official CLINT refuses an offset that it does not have.
register w_err   : bits(8)
// What happened.  A misaligned access may take several operations, so the writes add up.
register w_ram   : bool               // memory rather than the CLINT was accessed
register w_strb  : bits(8)            // bytes written, from w_base
register w_write : bits(64)
register w_cause : exc_code
register w_tval  : xlenbits
register w_plain : bool               // every other part of the trap is as step.sail and data.sail have it

private function w_mask(width : int) -> bits(8) =
  if width == 1 then 0x01 else if width == 2 then 0x03 else { assert(width == 4); 0x0F }

private function w_bits(strb : bits(8)) -> bits(64) =
  sail_sign_extend(strb[7 .. 7], 8) @ sail_sign_extend(strb[6 .. 6], 8) @ sail_sign_extend(strb[5 .. 5], 8) @ sail_sign_extend(strb[4 .. 4], 8) @
  sail_sign_extend(strb[3 .. 3], 8) @ sail_sign_extend(strb[2 .. 2], 8) @ sail_sign_extend(strb[1 .. 1], 8) @ sail_sign_extend(strb[0 .. 0], 8)

function w_refused forall 'n, 0 < 'n <= max_mem_access . (Physaddr(addr) : physaddr, width : int('n)) -> bool = {
  let offset = addr[31 .. 0] - w_base;
  assert(unsigned(addr) < 2 ^ 32 & unsigned(offset) + width <= 8);
  ((w_err >> offset[2 .. 0]) & w_mask(width)) != 0x00
}

function w_read_ram forall 'n, 0 < 'n <= max_mem_access . (Physaddr(addr) : physaddr, width : int('n)) -> bits(8 * 'n) = {
  w_ram = true;
  let offset = addr[31 .. 0] - w_base;
  assert(unsigned(addr) < 2 ^ 32 & unsigned(offset) + width <= 8);
  let data = w_data >> (offset[2 .. 0] @ 0b000);
  if      width == 1 then sail_zero_extend(data[7 .. 0], 8 * width)
  else if width == 2 then sail_zero_extend(data[15 .. 0], 8 * width)
  else { assert(width == 4); sail_zero_extend(data[31 .. 0], 8 * width) }
}

function w_write_ram forall 'n, 0 < 'n <= max_mem_access . (Physaddr(addr) : physaddr, width : int('n), data : bits(8 * 'n)) -> bool = {
  let offset = addr[31 .. 0] - w_base;
  assert(unsigned(addr) < 2 ^ 32 & width <= 4 & unsigned(offset) + width <= 8);
  w_ram = true;
  let strb = w_mask(width) << offset[2 .. 0];
  w_strb = w_strb | strb;
  w_write = (w_write & not_vec(w_bits(strb))) | ((sail_zero_extend(data, 64) << (offset[2 .. 0] @ 0b000)) & w_bits(strb));
  true
}
