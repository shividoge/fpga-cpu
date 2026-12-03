// Self-checking ALU test: corner cases plus random vectors against a reference model.
module tb_alu;
  import cpu_pkg::*;

  alu_op_t         op;
  logic [XLEN-1:0] a, b, y;
  logic            zero;
  int              errors = 0;

  alu dut (.op, .a, .b, .y, .zero);

  function automatic logic [XLEN-1:0] model(alu_op_t o, logic [XLEN-1:0] x, logic [XLEN-1:0] z);
    case (o)
      ALU_ADD: return x + z;
      ALU_SUB: return x - z;
      ALU_MUL: return XLEN'(64'(x) * 64'(z));
      ALU_DOT4: begin
        int acc = 0;
        for (int i = 0; i < 4; i++) acc += int'($signed(x[8*i +: 8])) * int'($signed(z[8*i +: 8]));
        return XLEN'(acc);
      end
      default: return '0;
    endcase
  endfunction

  task automatic check(alu_op_t o, logic [XLEN-1:0] x, logic [XLEN-1:0] z);
    logic [XLEN-1:0] exp;
    op = o; a = x; b = z;
    #1;
    exp = model(o, x, z);
    if (y !== exp || zero !== (exp == '0)) begin
      errors++;
      $display("FAIL %s a=%h b=%h got y=%h zero=%b want %h", o.name(), x, z, y, zero, exp);
    end
  endtask

  task automatic check_lit(logic [XLEN-1:0] x, logic [XLEN-1:0] z, logic [XLEN-1:0] want);
    op = ALU_DOT4; a = x; b = z;
    #1;
    if (y !== want || zero !== (want == '0)) begin
      errors++;
      $display("FAIL DOT4 a=%h b=%h got %h want %h", x, z, y, want);
    end
  endtask

  localparam logic [XLEN-1:0] MAX = '1;
  localparam logic [XLEN-1:0] MIN_S = {1'b1, {(XLEN-1){1'b0}}};

  initial begin
    // Corner cases: wraparound, signed extremes, zero result, negative times negative
    foreach (check_ops[i]) begin
      check(check_ops[i], 0, 0);
      check(check_ops[i], MAX, 1);
      check(check_ops[i], MIN_S, MAX);
      check(check_ops[i], 5, 5);
      check(check_ops[i], -32'sd3, -32'sd7);
      check(check_ops[i], 32'h0001_0000, 32'h0001_0000);
    end
    // DOT4 worked examples (int8 lanes, lane 0 = low byte), expected values computed by hand
    check_lit(32'h0102_0304, 32'h0101_0101, 32'd10);          // 1+2+3+4
    check_lit(32'h8080_8080, 32'h8080_8080, 32'h0001_0000);   // 4 * (-128*-128) = 65536
    check_lit(32'hFFFF_FFFF, 32'h0202_0202, -32'sd8);         // 4 * (-1*2)
    check_lit(32'h7F80_0000, 32'h7F7F_0000, -32'sd127);       // 127*127 + -128*127
    repeat (20000) check(alu_op_t'($urandom_range(0, 3)), $urandom, $urandom);

    if (errors != 0) $fatal(1, "FAIL tb_alu: %0d errors", errors);
    $display("PASS tb_alu");
    $finish;
  end

  alu_op_t check_ops [4] = '{ALU_ADD, ALU_SUB, ALU_MUL, ALU_DOT4};
endmodule
