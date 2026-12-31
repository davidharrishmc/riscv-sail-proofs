///////////////////////////////////////////
// mem_sizes.sv
//
// Purpose: The memory sizes that mem_equiv.sv proves.  rom_model.sv and ram_model.sv fail with any other size.
//
// A component of the CORE-V-WALLY configurable RISC-V project.
// https://github.com/openhwgroup/cvw
//
// Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
//
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
////////////////////////////////////////////////////////////////////////////////////////////////

package mem_sizes;
  localparam ROMBITS = 20;     // address bits of each of the two IROM banks
  localparam RAMBITS = 21;     // address bits of the DTIM
  localparam WORD    = 32;     // data bits of both
endpackage
