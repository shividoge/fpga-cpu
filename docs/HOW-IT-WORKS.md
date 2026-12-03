# How this CPU works, and how it was built

This guide walks through every file, traces real instructions through the hardware,
and explains how the tests and the Vivado flow work. Read it with the code open beside it.
Exercises at the end let you rebuild each idea yourself.

## 1. The big picture

A CPU repeats one loop: **fetch** an instruction, **decode** what it means, **read** its
operands, **compute**, **write the result back**, then move to the next instruction.

This CPU is **single-cycle**: the whole loop happens inside one clock period. Everything
between two clock edges is combinational logic (gates with no memory). Only two things hold
state across clock edges: the **program counter (PC)** and the **register file**.

```
            +---------+     instr     +--------+
  +-------->|  imem   |-------------->| decode |---- op, rd, rs1, rs2, imm
  |         |  (ROM)  |               +--------+
  |         +---------+                    |
  |              ^                         v
  |              | pc            +-------------------+   a   +-------+
+----+           |               |   register file   |------>|       |  y
| PC |-----------+               | 16 x 32-bit       |   b   |  ALU  |-----+
+----+                           |                   |------>|       |     |
  ^  pc + 1                      +-------------------+       +-------+     |
  |                                        ^ wdata                         |
  +-- (stops on HALT)                      |        +-----------------+    |
                                           +--------| write-back mux  |<---+
                                                    | y / LI / LHI    |<-- imm
                                                    +-----------------+
```

On every rising clock edge two things happen at once:
1. The register file stores `wdata` into register `rd` (if the instruction writes).
2. The PC becomes `pc + 1` (unless the instruction is `HALT`).

Between edges, the new PC ripples through the ROM, decoder, register file and ALU, and the
next `wdata` is ready before the next edge. **How long that ripple takes is the critical
path, and it sets the maximum clock speed.** Section 8 covers that.

## 2. SystemVerilog you need for this code

| Construct | Meaning |
|---|---|
| `logic [31:0] x` | A 32-bit signal. `logic` replaces Verilog's `reg`/`wire` in most places. |
| `always_comb` | Combinational logic. Re-evaluates whenever an input changes. Must assign every output on every path, or you get an accidental latch. |
| `always_ff @(posedge clk)` | Flip-flops. Updates only on the rising clock edge. Use `<=` (non-blocking) here. |
| `=` vs `<=` | `=` happens immediately (use in `always_comb`). `<=` schedules all updates for the end of the time step, so every flip-flop sees the *old* values (use in `always_ff`). |
| `package` / `import` | Share constants and types across files. |
| `typedef enum logic [3:0]` | Named values with a fixed bit width, e.g. `OP_ADD = 4'h1`. Waveform viewers show the name. |
| `unique case` | Tells the tools exactly one branch matches. Simulators warn if not. |
| `a[8*i +: 8]` | Indexed part-select: 8 bits starting at bit `8*i`. Lane 0 is `a[7:0]`, lane 1 is `a[15:8]`. |
| `$signed(x)` | Treat `x` as two's-complement signed for this expression. |
| `18'(x)` | Size cast: make `x` 18 bits wide. |
| `{a, b}` | Concatenation. `{{16{imm[15]}}, imm}` repeats the sign bit 16 times: sign extension. |
| `'0`, `'1` | All zeros / all ones at whatever width is needed. |

## 3. File by file

### `rtl/cpu_pkg.sv`: the contract
Defines `XLEN = 32` (datapath width), `NREG = 16`, and two enums:
- `opcode_t`: the 4-bit opcode at the top of each instruction.
- `alu_op_t`: the 2-bit command the decoder sends to the ALU.

Keeping these apart matters: the instruction set (what programmers see) and the ALU's
controls (what the hardware needs) can change independently. `LI` and `LHI` are opcodes
but never reach the ALU.

### `rtl/alu.sv`: the arithmetic
Purely combinational: `y` is a function of `op`, `a` and `b`, with no clock.

- **ADD / SUB**: `a + b` and `a - b`. In two's complement the same adder hardware works for
  signed and unsigned numbers, and subtraction is `a + ~b + 1`. Vivado builds this from
  the CARRY4 chains in the FPGA fabric.
- **MUL**: `a * b` keeps the low 32 bits. Two's complement has a useful property: the
  low N bits of a product are identical whether you treat the inputs as signed or
  unsigned. Only the high half differs. So one multiplier serves both.
  Vivado infers **DSP48** slices for `*`. A DSP48E1 multiplies 25x18 bits, so a 32x32
  multiply takes several DSPs chained together.
- **DOT4**: covered in section 5.
- **zero**: `1` when the result is 0. Nothing uses it yet. A branch instruction (`BEQ`)
  would.

### `rtl/regfile.sv`: 16 registers
- Two **read ports** are combinational: `rdata1 = regs[raddr1]` appears in the same cycle.
- One **write port** is clocked: `regs[waddr] <= wdata` on the rising edge, when `we` is 1.

Because reads happen before the edge and the write lands on the edge,
`ADD r1, r1, r1` reads the old `r1` and writes the new one. No conflict.
On an FPGA this maps to LUTRAM (distributed RAM), which supports asynchronous reads.

### `rtl/cpu.sv`: wiring it together
1. **Instruction memory**: `logic [31:0] imem [256]`, filled from `prog/test.hex` by
   `$readmemh` at time zero. Vivado turns this into a ROM.
2. **Fetch**: `instr = imem[pc]`.
3. **Decode** (slicing bits, no logic):
   ```
    31   28 27  24 23  20 19  16 15              0
   [  op   |  rd  | rs1  | rs2  |       imm       ]
   ```
4. **Control** (`always_comb` with `unique case (op)`): sets `alu_op`, `is_alu`, `is_li`,
   `is_lhi`. Defaults are assigned first, so every path assigns every signal (no latches).
5. **Write enable**: `we = (is_alu || is_li || is_lhi) && !halted`. `NOP` and `HALT` write
   nothing.
6. **Write-back mux**: picks what goes into `rd`:
   - `LI`: `imm` sign-extended to 32 bits
   - `LHI`: `{imm, rs1[15:0]}` (new upper half, keep the lower half)
   - otherwise: the ALU result `y`
7. **PC**: on reset, `pc = 0`. Each cycle `pc + 1`, until `HALT` sets `halted`, which
   freezes the PC and blocks writes.

Reset is **synchronous** (checked inside `always_ff`). That's the usual choice for Xilinx FPGAs.

## 4. Trace one instruction: `35120000`

Split the hex into fields: `3` `5` `1` `2` `0000`.
- op = 3 → `MUL`
- rd = 5, rs1 = 1, rs2 = 2

Assume `r1 = 7` and `r2 = -3` (`0xFFFFFFFD`) from the earlier `LI` instructions.

| When | What happens |
|---|---|
| After the previous edge | PC = 4, so `instr = imem[4] = 35120000` |
| Decode (combinational) | `op = OP_MUL` → `alu_op = ALU_MUL`, `is_alu = 1`, `we = 1` |
| Register read (combinational) | `a = regs[1] = 7`, `b = regs[2] = 0xFFFFFFFD` |
| ALU (combinational) | `y = 7 * 0xFFFFFFFD` = low 32 bits of the product = `0xFFFFFFEB` = -21 |
| Write-back mux | `wdata = y` |
| Rising edge | `regs[5] <= -21`, `pc <= 5` |

**Hand-assembling** is the same steps in reverse. For `SUB r4, r1, r2`: op 2, rd 4, rs1 1,
rs2 2, imm 0 → `24120000`.

## 5. DOT4: the step toward neural networks

### Why
A neural-network layer is mostly dot products: `output = sum(weight[i] * input[i])`.
**Quantized** networks store weights and activations as 8-bit integers (int8) instead of
32-bit floats: 4x less memory and much cheaper multipliers, with little accuracy loss.
Production accelerators (Google's TPU, Arm `SDOT`, Intel VNNI) are built around this
int8 multiply-accumulate.

### What it computes
Each 32-bit register is treated as four signed int8 **lanes**:

```
 rs1 = 0x04030201  ->  lane3=4  lane2=3  lane1=2  lane0=1
 rs2 = 0x08070605  ->  lane3=8  lane2=7  lane1=6  lane0=5

 DOT4 = 1*5 + 2*6 + 3*7 + 4*8 = 5 + 12 + 21 + 32 = 70
```

This is called **SIMD** (single instruction, multiple data): one instruction, four multiplies.

### How the hardware does it (`rtl/alu.sv`)
```systemverilog
logic signed [17:0] dot4;
always_comb begin
  dot4 = '0;
  for (int i = 0; i < 4; i++)
    dot4 += 18'($signed(a[8*i +: 8]) * $signed(b[8*i +: 8]));
end
```
- The `for` loop is not a loop in time. Synthesis **unrolls** it into four multipliers and an
  adder tree, all working in parallel.
- `$signed` is essential. `0xFF` must mean -1, not 255. Without it, `-1 * 2` would come out as
  `510`. The tests include exactly this bug (section 7).
- **Why 18 bits**: the largest magnitude is `4 * (-128 * -128) = 65536 = 2^16`. A positive
  2^16 needs 17 bits plus a sign bit. Picking a width from the worst case, so overflow can't
  happen, is a basic hardware habit.
- `XLEN'(dot4)` sign-extends the result to 32 bits for the register.

### Longer vectors
Eight elements is two `DOT4`s plus an `ADD`. The test program does exactly this:
```
x = [1, 2, 3, 4, -1, -2, -3, -4]
w = [5, 6, 7, 8,  1,  1,  1,  1]
DOT4 r15, r11, r13   -> 70        (first four lanes)
DOT4 r14, r12, r14   -> -10       (last four lanes)
ADD  r15, r15, r14   -> 60
```

### Why `LHI` exists
`LI` only carries a 16-bit immediate, but packed weights are 32 bits. `LHI rd, rs1, imm`
writes `{imm, rs1[15:0]}`, so a constant takes two instructions:
```
LI  r11, 0x0201          -> r11 = 0x00000201
LHI r11, r11, 0x0403     -> r11 = 0x04030201
```
RISC-V does the same thing with `LUI` + `ADDI`. This version avoids RISC-V's sign-extension
quirk because `LHI` keeps the low half instead of adding to it.

## 6. How the program file works
`prog/test.hex` holds one 32-bit instruction per line in hex. `$readmemh` loads line N into
`imem[N]`. The last line (`41000005`, `LI r1, 5`) sits after `HALT` on purpose. The test
checks that `r1` is still 7, which proves `HALT` stops execution.

## 7. How it was tested

### Two test benches, two seams
- **`tb/tb_alu.sv`** tests the ALU alone. It drives `op`, `a` and `b`, waits 1 time unit for the
  combinational logic to settle, and compares `y` with the expected value.
  - **Corner cases**: 0, all-ones, the most negative number (`0x80000000`), negative times
    negative, results that wrap around.
  - **Hand-computed DOT4 examples**: expected values worked out on paper, so the test
    can't share a bug with the design.
  - **20,000 random vectors** checked against a reference model. For `MUL` the model
    computes a 64-bit product and truncates it, a different route from the RTL. For `DOT4`
    it loops over the lanes like the RTL does, so the hand-computed cases above and the
    Python model below are the independent checks for `DOT4`.
- **`tb/tb_cpu.sv`** runs the whole program and then reads the registers through the
  hierarchy (`dut.u_rf.regs[r]`). It also has a timeout: if the CPU never halts, the test
  fails instead of hanging.

### Test-driven development
Each feature followed the same loop:
1. **Red**: write the test first and watch it fail. (`ALU_DOT4` didn't exist yet, so the
   build failed. Then the CPU test failed with `r11 = 00000201`, because `LHI` wasn't decoded.)
2. **Green**: write just enough RTL to pass.
3. **Mutation check**: break the design on purpose and confirm the tests catch it. Making
   `SUB` add, or dropping `$signed` from DOT4, both made tests fail. A test that can't fail
   proves nothing.

### Assertions
`rtl/cpu.sv` ends with two **concurrent assertions**, checked on every clock edge in simulation:
```systemverilog
a_halt_no_write: assert property (@(posedge clk) halted |-> !we);
a_halt_pc_held:  assert property (@(posedge clk) disable iff (rst) halted |=> $stable(pc));
```
- `|->` means "in the same cycle": if halted, then no register write.
- `|=>` means "in the next cycle": if halted now, the PC hasn't changed by the next edge.
- `` `ifndef SYNTHESIS `` keeps them out of the hardware. They exist only to catch bugs.

Test benches check results at the end. Assertions check rules on **every** cycle, so they
catch a bug the moment it happens, even if the final registers happen to look right.

Right now `a_halt_no_write` holds by construction, because `we` already includes `!halted`.
Its job is to guard that rule against future edits: forcing `we` to 1 made it fire at once.
Writing invariants down as assertions, even obvious ones, is normal practice in verification.

### cocotb (Python testbench)
`tb/cocotb/test_alu.py` drives the same ALU from Python. Many verification teams use
cocotb because Python makes reference models and random stimulus quick to write.
The Python model is written independently of the RTL (it computes each int8 lane with
plain integer math), so the two can't share a bug.

### Running it
```bash
make test     # SystemVerilog testbenches + assertions
make cocotb   # Python testbench
```
A failure calls `$fatal`, so `make` exits non-zero and CI turns red.
The Makefile calls **Verilator**, which compiles SystemVerilog to C++ and runs it as a
program. It's fast and free, and `-Wall` makes it a strict linter. Vivado's simulator
(`xsim`) supports the same SystemVerilog, but these test benches haven't been tried in it yet.

## 8. Synthesis and timing (Vivado)

### Why a wrapper
With a fixed program in ROM, synthesis would compute every result at build time and
delete the logic. `synth/alu_timing_top.sv` puts **registers on the ALU's inputs and outputs**
instead. Timing then measures a clean path: register → ALU → register.

### Running it
```bash
vivado -mode batch -source synth/synth.tcl
```
The script runs `synth_design` **out of context**: the module's ports stay, but Vivado adds
no I/O buffers or pin assignments, because the block isn't the top of a real chip design.
It then writes three reports to `build/vivado/`.

These timing numbers are **estimates after synthesis only**. Placement and routing add wire
delay, so the real numbers come from `opt_design`, `place_design` and `route_design`.

### Reading the timing report
- **Clock constraint** (`synth/alu_timing.xdc`): `create_clock -period 10.000` asks for 100 MHz.
- **Slack** = required time - arrival time. Positive means the path meets timing.
- **WNS** (worst negative slack) is the slack of the slowest path. If WNS ≥ 0, the design meets timing.
- **Critical path**: the slowest path, probably through the 32x32 multiplier (several chained
  DSP48s) or the DOT4 adder tree. `report_timing` lists each cell on it with its delay.
- **Fmax** ≈ 1 / (period - WNS). With a 10 ns period and WNS = 2 ns, the path takes 8 ns,
  so Fmax ≈ 125 MHz.

### How to make it faster (the next lessons)
- **Pipeline the multiplier**: add registers inside it (DSP48s have built-in `MREG`/`PREG`
  registers). Each step gets shorter, so the clock gets faster, at the cost of more cycles of latency.
- **Pipeline the CPU**: split fetch, decode, execute and write-back into stages. This is the
  classic 5-stage pipeline, and it brings hazards and forwarding with it.

### Utilization report
Shows LUTs, flip-flops and DSPs used. Expect DSPs for `MUL` and `DOT4`, and LUTs plus CARRY4
chains for `ADD`/`SUB`.

## 9. Exercises (do these yourself)

1. **Hand-assemble**: write the hex for `ADD r3, r3, r1` and `LI r6, -1`. Check your answers by
   adding them to `prog/test.hex` with expected values in `tb_cpu.sv`.
2. **Break it**: delete one `$signed` in `alu.sv`, run `make test`, and read the failures.
   Explain why `0xFF * 0x02` gives `0x1FE`.
3. **Waveforms**: run `make wave`, then `surfer build/wave.vcd`. Add `pc`, `op`, `a`, `b`, `y`
   and `u_rf.regs[15]`. Find the cycle where `r15` becomes 60, and compare with
   `docs/dot4_wave.svg`.
4. **Add a branch**: add `BEQ rs1, rs2, imm` (if equal, `pc <= pc + imm`). Use the ALU's
   `SUB` and `zero` output. Write the test first.
5. **Requantize**: add `RQ rd, rs1, imm`: shift `rs1` right arithmetically by `imm`, then
   clamp to [-128, 127]. This turns a 32-bit dot-product sum back into int8 so one layer
   can feed the next.
6. **Timing**: run `synth.tcl`, note WNS, then lower the period in the `.xdc` until timing
   fails. Find the critical path and explain it.
