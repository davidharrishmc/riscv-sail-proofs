///////////////////////////////////////////
// mem_sizes.sv
//
// Purpose: The sizes of the memories.  mem_joint.sv fails if the core asks for any other.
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
