// Single-cycle CPU: fetch, decode, register read, ALU, write back, all in one clock.
module cpu
  import cpu_pkg::*;
#(
  parameter int    IMEM_WORDS = 256,
  parameter string PROGRAM    = "prog/test.hex"
) (
  input  logic clk,
  input  logic rst,     // synchronous, active high
  output logic halted
);
  localparam int PCW = $clog2(IMEM_WORDS);

  // Instruction memory (ROM). Vivado infers a block or distributed ROM from $readmemh.
  logic [31:0] imem [IMEM_WORDS];
  initial $readmemh(PROGRAM, imem);

  logic [PCW-1:0] pc;
  logic [31:0]    instr;
  assign instr = imem[pc];

  // Decode
  opcode_t        op;
  logic [3:0]     rd, rs1, rs2;
  logic [15:0]    imm;
  assign op  = opcode_t'(instr[31:28]);
  assign rd  = instr[27:24];
  assign rs1 = instr[23:20];
  assign rs2 = instr[19:16];
  assign imm = instr[15:0];

  alu_op_t alu_op;
  logic    is_alu, is_li, is_lhi, we;
  always_comb begin
    alu_op = ALU_ADD;
    is_alu = 1'b0;
    is_li  = 1'b0;
    is_lhi = 1'b0;
    unique case (op)
      OP_ADD:  begin alu_op = ALU_ADD; is_alu = 1'b1; end
      OP_SUB:  begin alu_op = ALU_SUB; is_alu = 1'b1; end
      OP_MUL:  begin alu_op = ALU_MUL; is_alu = 1'b1; end
      OP_DOT4: begin alu_op = ALU_DOT4; is_alu = 1'b1; end
      OP_LI:   is_li  = 1'b1;
      OP_LHI:  is_lhi = 1'b1;
      default: ;  // NOP, HALT and unused opcodes write nothing
    endcase
  end
  assign we = (is_alu || is_li || is_lhi) && !halted;

  // Register file and ALU
  logic [XLEN-1:0] a, b, y, wdata;

  regfile u_rf (
    .clk, .we, .waddr(rd), .wdata,
    .raddr1(rs1), .raddr2(rs2), .rdata1(a), .rdata2(b)
  );

  // zero is left open on purpose: a future branch instruction (BEQ) will use it.
  /* verilator lint_off PINCONNECTEMPTY */
  alu u_alu (.op(alu_op), .a, .b, .y, .zero());
  /* verilator lint_on PINCONNECTEMPTY */

  always_comb begin
    if      (is_li)  wdata = {{(XLEN-16){imm[15]}}, imm};
    else if (is_lhi) wdata = {imm, a[15:0]};
    else             wdata = y;
  end

  // PC and halt
  always_ff @(posedge clk) begin
    if (rst) begin
      pc     <= '0;
      halted <= 1'b0;
    end else if (!halted) begin
      if (op == OP_HALT) halted <= 1'b1;
      else               pc     <= pc + 1'b1;
    end
  end

`ifndef SYNTHESIS
  // Checked in simulation on every clock edge (Verilator --assert, Vivado xsim).
  // Once halted, the CPU must never write a register or move the PC.
  a_halt_no_write: assert property (@(posedge clk) halted |-> !we)
    else $fatal(1, "register written while halted");
  a_halt_pc_held:  assert property (@(posedge clk) disable iff (rst) halted |=> $stable(pc))
    else $fatal(1, "PC moved while halted");
`endif
endmodule
