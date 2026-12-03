// Two asynchronous read ports, one synchronous write port.
module regfile
  import cpu_pkg::*;
(
  input  logic                    clk,
  input  logic                    we,
  input  logic [$clog2(NREG)-1:0] waddr,
  input  logic [XLEN-1:0]         wdata,
  input  logic [$clog2(NREG)-1:0] raddr1,
  input  logic [$clog2(NREG)-1:0] raddr2,
  output logic [XLEN-1:0]         rdata1,
  output logic [XLEN-1:0]         rdata2
);
  logic [XLEN-1:0] regs [NREG];

  initial for (int i = 0; i < NREG; i++) regs[i] = '0;

  always_ff @(posedge clk)
    if (we) regs[waddr] <= wdata;

  assign rdata1 = regs[raddr1];
  assign rdata2 = regs[raddr2];
endmodule
