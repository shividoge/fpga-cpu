// Synthesis-only wrapper: registers around the ALU so Vivado reports a real
// register-to-register path through the adder and the DSP multiplier.
// (The full CPU with a fixed ROM program would constant-fold away in synthesis.)
module alu_timing_top
  import cpu_pkg::*;
(
  input  logic             clk,
  input  alu_op_t          op_in,
  input  logic [XLEN-1:0]  a_in,
  input  logic [XLEN-1:0]  b_in,
  output logic [XLEN-1:0]  y_out,
  output logic             zero_out
);
  alu_op_t         op;
  logic [XLEN-1:0] a, b, y;
  logic            zero;

  always_ff @(posedge clk) begin
    op <= op_in; a <= a_in; b <= b_in;
    y_out <= y;  zero_out <= zero;
  end

  alu u_alu (.op, .a, .b, .y, .zero);
endmodule
