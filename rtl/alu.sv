// Combinational ALU: add, subtract, multiply, and an int8 dot product (DOT4).
// The low XLEN bits of a product are the same for signed and unsigned operands.
// Vivado maps the '*' onto DSP48 slices.
module alu
  import cpu_pkg::*;
(
  input  alu_op_t          op,
  input  logic [XLEN-1:0]  a,
  input  logic [XLEN-1:0]  b,
  output logic [XLEN-1:0]  y,
  output logic             zero
);
  // DOT4: lane i is bits [8i+7:8i]. Max magnitude is 4*128*128 = 2^16, so 18 signed bits hold it.
  logic signed [17:0] dot4;
  always_comb begin
    dot4 = '0;
    for (int i = 0; i < 4; i++)
      dot4 += 18'($signed(a[8*i +: 8]) * $signed(b[8*i +: 8]));
  end

  always_comb begin
    unique case (op)
      ALU_ADD: y = a + b;
      ALU_SUB: y = a - b;
      ALU_MUL: y = a * b;
      ALU_DOT4: y = XLEN'(dot4);
      default: y = '0;
    endcase
  end

  assign zero = (y == '0);
endmodule
