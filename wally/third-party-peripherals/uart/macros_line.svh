// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// The rules are checked at each clock edge in simulation, and in every step by the solver
`ifndef WHEN
  `ifdef SIMULATION
    `define WHEN always_ff @(posedge clk)
  `else
    `define WHEN always_comb
  `endif
`endif
