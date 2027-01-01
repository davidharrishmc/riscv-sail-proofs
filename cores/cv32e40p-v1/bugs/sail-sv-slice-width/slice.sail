// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
default Order dec
$include <prelude.sail>

// The vector is 16 bits wide if wide is set, and 8 otherwise.  Its top byte becomes x.  Returns its width in bits.
val top : (bits(8), bool) -> range(0, 16)
function top(x, wide) = {
  let n : {1, 2} = if wide then 2 else 1;
  var data = sail_zeros(8 * n);
  data[8 * n - 1 .. 8 * (n - 1)] = x;
  length(data)
}

val main : unit -> unit
function main() = print_int("top(0x84, true) = ", top(0x84, true))
