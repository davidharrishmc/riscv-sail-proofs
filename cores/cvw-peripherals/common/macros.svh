// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Statements that Verilator checks at each clock edge, and the solver in every step.  Included in a module that has clk and Live, which is 1 when the comparison runs
`ifdef SIMULATION
  `define WHEN always_ff @(posedge clk)
  `define OWN always_ff @(posedge clk)
  `define ASSUME assert
  int Hits [string];
  function automatic void hit(string name); if (!Hits.exists(name)) begin $display("reached %s", name); $fflush; end Hits[name]++; endfunction
  // A cover counts when the conditions still hold 8 cycles later: a condition may stop a run just after the access
  `define COV(name, e) logic [7:0] name``Q = 0; always_ff @(posedge clk) begin name``Q <= Live ? {name``Q[6:0], (e)} : 8'd0; if (name``Q[7]) hit($sformatf("%m.%s", `"name`")); end initial $display("cover %m.%s", `"name`");
`else
  `define WHEN always_comb
  `define OWN always_comb
  `define ASSUME assume
  `define COV(name, e) logic [7:0] name``Q = 0; always_ff @(posedge clk) name``Q <= Live ? {name``Q[6:0], (e)} : 8'd0; always_comb name: cover (name``Q[7]);
`endif
