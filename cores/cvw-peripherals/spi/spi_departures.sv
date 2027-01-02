// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Directed runs in which the two controllers differ when software does not wait for sckcs and intercs after a hold.  One clock cycle per line that changes a pin.
// Settings: sckdiv 3, cssck 1, sckcs 1, intercs 8, and 8 bits.  CASE 0: a new sckdiv.  1: a new csid.  2: a new csdef for the selected pin.  3: a new csid in OFF, then AUTO.  4: as 1, but software waits
module spi_departures #(parameter CASE = 0) (input logic clk);
  logic        reset = 1, Started = 0, Req = 0, Second = 0, Write = 0, sck, mosi, miso, irq, SckQ = 0;
  logic [7:0]  Offset = 0;
  logic [31:0] Data = 0, Loaded;
  logic [3:0]  cs, CsQ = '1;
  int          Cycle = 0, LastEdge = 0, Edges = 0;
  assign miso = 0;
`ifdef SIFIVE
  logic tl_ok;
  spi_sifive dut(.*);
`else
  spi_wally dut(.*);
`endif
  task automatic wr(input logic [7:0] a, input logic [31:0] d); {Req, Write, Offset, Data} <= {2'b11, a, d}; endtask
  always_ff @(posedge clk) begin
    Cycle <= Cycle + 1; Started <= 1; reset <= Cycle < 3; Second <= Req; Req <= 0; SckQ <= sck; CsQ <= cs;
    case (Cycle)
      10:  wr(8'h2C, 32'h00000008);
      14:  wr(8'h18, CASE == 3 ? 3 : 2);
      18:  wr(8'h48, 8'hA5);
      400: case (CASE)
             0: wr(8'h18, 0);
             2: wr(8'h14, 4'hE);
             default: wr(8'h10, 1);
           endcase
      404: if (CASE inside {1, 3, 4}) wr(8'h18, 0);
      430: if (CASE == 0) wr(8'h00, 9);                    // in intercs
      434, 438: if (CASE == 0) wr(8'h48, 8'h5A);
      408, 412: if (CASE inside {1, 2, 3}) wr(8'h48, 8'h5A);           // in sckcs
      700, 704: if (CASE == 4) wr(8'h48, 8'h5A);
      1200: $finish;
    endcase
    if (Second & Cycle >= 400) $display("%0d: write 0x%h = %0h", Cycle, Offset, Data);
    if (cs != CsQ) $display("%0d: cs %b", Cycle, cs);
    if (sck != SckQ) begin
      LastEdge <= Cycle; Edges <= Cycle == 400 ? 0 : Edges + 1;
      if (Cycle > 400 & (Cycle - LastEdge > 100 | Cycle - LastEdge != 4 & Edges % 16 == 1 | Edges % 16 == 15)) $display("%0d: sck edge %0d of the byte, %0d cycles after the last one", Cycle, Edges % 16 + 1, Cycle - LastEdge);
    end
  end
endmodule
