///////////////////////////////////////////
// fp_format.sv
//
// Purpose: The numbers of one floating-point format, for the lemmas.  prove.py defines FP_PR (precision) and FP_EW (exponent width)
//
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
////////////////////////////////////////////////////////////////////////////////////////////////

package fp_format;
  typedef struct packed { int NF, NE, BIAS, FMALEN; } format_t;
  localparam format_t P = '{NF: `FP_PR - 1, NE: `FP_EW, BIAS: 2**(`FP_EW - 1) - 1, FMALEN: 3*`FP_PR + 4};
endpackage
