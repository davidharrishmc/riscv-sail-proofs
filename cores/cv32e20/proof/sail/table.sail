// Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Origin: cv32e40p-v1/proof/sail/table.sail, adapted to cve2
// Which extensions are enabled.  extract.py puts this in place of the official currentlyEnabled, whose 150 clauses the export would
// repeat hundreds of times.  Not trusted: enabled_equiv.sv proves it equal to the official function in every state.
function currentlyEnabled(ext : extension) -> bool =
  match ext {
    Ext_M        => misa[M] == 0b1,
    Ext_Zmmul    => misa[M] == 0b1,
    Ext_C        => misa[C] == 0b1,
    Ext_Zca      => misa[C] == 0b1,
    Ext_Zicsr    => true,
    Ext_Zifencei => true,
    Ext_Zvl32b   => true,          // the vector length alone decides these; there are no vector instructions
    Ext_Zvl64b   => true,
    Ext_Zvl128b  => true,
    _            => false,
  }
