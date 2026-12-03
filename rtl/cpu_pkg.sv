// Shared widths and opcodes for the CPU.
package cpu_pkg;
  localparam int XLEN = 32;  // datapath width
  localparam int NREG = 16;  // register count (4-bit register fields)

  // Instruction: [31:28] op | [27:24] rd | [23:20] rs1 | [19:16] rs2 | [15:0] imm
  typedef enum logic [3:0] {
    OP_NOP  = 4'h0,
    OP_ADD  = 4'h1,  // rd = rs1 + rs2
    OP_SUB  = 4'h2,  // rd = rs1 - rs2
    OP_MUL  = 4'h3,  // rd = low XLEN bits of rs1 * rs2
    OP_LI   = 4'h4,  // rd = sign-extended imm
    OP_DOT4 = 4'h5,  // rd = sum of the four signed int8 lane products of rs1 and rs2
    OP_LHI  = 4'h6,  // rd = {imm, rs1[15:0]}: with LI, builds a full 32-bit constant
    OP_HALT = 4'hF
  } opcode_t;

  typedef enum logic [1:0] {
    ALU_ADD = 2'd0,
    ALU_SUB = 2'd1,
    ALU_MUL  = 2'd2,
    ALU_DOT4 = 2'd3   // sum of four signed int8 lane products
  } alu_op_t;
endpackage
