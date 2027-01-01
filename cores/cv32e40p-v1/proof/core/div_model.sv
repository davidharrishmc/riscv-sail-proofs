// Model of cv32e40p_alu_div: the same handshake and duration, any result.  units/ proves the handshake and the result of the RTL.
// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1

module cv32e40p_alu_div #(parameter C_WIDTH = 32, parameter C_LOG_WIDTH = 6) (
  input  logic                   Clk_CI, Rst_RBI,
  input  logic [C_WIDTH-1:0]     OpA_DI, OpB_DI,
  input  logic [C_LOG_WIDTH-1:0] OpBShift_DI,
  input  logic                   OpBIsZero_SI, OpBSign_SI,
  input  logic [1:0]             OpCode_SI,
  input  logic                   InVld_SI, OutRdy_SI,
  output logic                   OutVld_SO,
  output logic [C_WIDTH-1:0]     Res_DO
);
  logic [1:0]             State;         // 0 idle, 1 divide, 2 finish
  logic [C_LOG_WIDTH-1:0] Cnt;
  logic [31:0]            AnyResult;     // free every cycle; the refinement binds it when it is used
  fv_any #(32) pick(.Y(AnyResult));
  assign Res_DO    = AnyResult;
  assign OutVld_SO = State == 2'd2 | (State == 2'd0 & ~InVld_SI);
  always_ff @(posedge Clk_CI, negedge Rst_RBI)
    if (~Rst_RBI) {State, Cnt} <= '0;
    else
      case (State)
        2'd0: if (InVld_SI) begin State <= 2'd1; Cnt <= OpBShift_DI; end
        2'd1: if (Cnt == 0) State <= 2'd2; else Cnt <= Cnt - 1'b1;
        2'd2: if (OutRdy_SI) State <= 2'd0;
        default: ;
      endcase
endmodule
