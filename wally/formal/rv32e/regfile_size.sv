///////////////////////////////////////////
// regfile_size.sv
//
// Purpose: The size of the register file that regfile_equiv.sv proves.  regfile_shim.sv fails with any other size.
//
// A component of the CORE-V-WALLY configurable RISC-V project.
// https://github.com/openhwgroup/cvw
//
// Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
//
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
////////////////////////////////////////////////////////////////////////////////////////////////

package regfile_size;
  localparam XLEN = 32;
  localparam E_SUPPORTED = 1;     // 16 registers
endpackage
