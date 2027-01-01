// Purpose: Prove that table.sail gives the same enabled extensions as the official currentlyEnabled
// Adapted from the rv32imc proof of CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Origin: cv32e40p-v1/proof/sail/enabled_equiv.sv, adapted to cve2

// Combinational: every extension, in every state

module enabled_equiv (
  input t_extension Ext
);
  logic Same;
  `include "sail_state.svh"
  sail_toplevel sail_globals(.arg0(Ext), .sail_return(Same), .*);

  always_comb begin
    known:     assume (Ext <= Ext.last());        // the encoding has unused values
    same:      assert (Same);
    kept:      assert (sail_same);                // asking changes nothing
    cov_m:     cover (Ext == Ext_M);
    cov_h:     cover (Ext == Ext_H);
  end
endmodule
