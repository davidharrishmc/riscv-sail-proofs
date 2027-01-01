// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
default Order dec
$include <prelude.sail>

union exception = { E : unit }

val may_throw : bits(8) -> bits(8)
function may_throw(x) = { if x == 0x00 then throw(E()); x }

// Never throws, but Sail counts exit as a possible exception
val check : bits(8) -> unit
function check(x) = if x == 0xff then exit()

val f : bits(8) -> bits(8)
function f(x) = { let y = may_throw(x); check(x); check(x); y }

// 0xEE if f throws
val top : bits(8) -> bits(8)
function top(x) = try f(x) catch { E() => 0xEE }

val main : unit -> unit
function main() = { print_bits("top(0x00) = ", top(0x00)); print_bits("top(0x05) = ", top(0x05)) }
