// Runs prog/test.hex on the CPU and checks every register it writes.
module tb_cpu;
  import cpu_pkg::*;

  logic clk = 0, rst = 1, halted;
  int   errors = 0;

  cpu #(.PROGRAM("prog/test.hex")) dut (.clk, .rst, .halted);

  always #5 clk = ~clk;

  task automatic expect_reg(int r, logic [XLEN-1:0] want);
    logic [XLEN-1:0] got = dut.u_rf.regs[r];
    if (got !== want) begin
      errors++;
      $display("FAIL r%0d = %h (%0d), want %h (%0d)", r, got, $signed(got), want, $signed(want));
    end
  endtask

  initial begin
    if ($test$plusargs("trace")) begin  // make wave
      $dumpfile("build/wave.vcd");
      $dumpvars(0, tb_cpu);
    end
    repeat (2) @(posedge clk);
    rst = 0;
    fork
      wait (halted);
      begin repeat (100) @(posedge clk); $fatal(1, "FAIL tb_cpu: never halted"); end
    join_any
    repeat (3) @(posedge clk);  // stay halted a few cycles so the halt assertions get checked

    expect_reg(1,  7);             // LI  r1, 7
    expect_reg(2,  -3);            // LI  r2, -3 (sign-extended)
    expect_reg(3,  4);             // ADD r3 = 7 + -3
    expect_reg(4,  10);            // SUB r4 = 7 - -3
    expect_reg(5,  -21);           // MUL r5 = 7 * -3
    expect_reg(6,  441);           // MUL r6 = -21 * -21
    expect_reg(7,  -10);           // SUB r7 = -3 - 7
    expect_reg(8,  32'h0000_7FFF); // LI  r8, 0x7FFF
    expect_reg(9,  32'h3FFF_0001); // MUL r9 = 0x7FFF^2
    expect_reg(10, 32'h7FFE_0002); // ADD r10 = r9 + r9
    // 8-element int8 dot product: x = [1,2,3,4,-1,-2,-3,-4], w = [5,6,7,8,1,1,1,1]
    expect_reg(11, 32'h0403_0201); // LI + LHI: packed x[0..3]
    expect_reg(12, 32'hFCFD_FEFF); // LI + LHI: packed x[4..7]
    expect_reg(13, 32'h0807_0605); // LI + LHI: packed w[0..3]
    expect_reg(14, -10);           // DOT4 r14 = x[4..7] . [1,1,1,1] = -1-2-3-4
    expect_reg(15, 60);            // DOT4 r15 = 5+12+21+32 = 70, then ADD r15 += r14
    expect_reg(1,  7);             // instruction after HALT must not run
    if (dut.pc !== 22) begin errors++; $display("FAIL pc=%0d, want 22 (HALT)", dut.pc); end

    if (errors != 0) $fatal(1, "FAIL tb_cpu: %0d errors", errors);
    $display("PASS tb_cpu");
    $finish;
  end
endmodule
