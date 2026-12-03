# fpga-cpu

[![test](https://github.com/shividoge/fpga-cpu/actions/workflows/test.yml/badge.svg)](https://github.com/shividoge/fpga-cpu/actions/workflows/test.yml)
[![asic](https://github.com/shividoge/fpga-cpu/actions/workflows/asic.yml/badge.svg)](https://github.com/shividoge/fpga-cpu/actions/workflows/asic.yml)

A 32-bit single-cycle CPU in SystemVerilog. Its ALU adds, subtracts, multiplies, and
computes **int8 dot products** (`DOT4`), the core operation of quantized neural-network
inference. It is the RTL foundation for a quantized NN inference accelerator in the
Smart Systems Lab at the University of Florida.

- **Verified** with self-checking SystemVerilog testbenches, a Python **cocotb** testbench,
  and SystemVerilog **assertions**, run by GitHub Actions on every push.
- **Taken to silicon layout**: a GitHub Actions workflow takes the ALU through the open-source
  RTL-to-GDSII flow (LibreLane) on the SkyWater 130 nm PDK: 7,208 cells, 0.134 mm², clean DRC
  and LVS, about 83 MHz at the typical corner and 43 MHz at the worst. See [asic/](asic/).
- **FPGA**: a Vivado script reports timing and utilization (results to come from a lab machine).
- **Documented**: [docs/HOW-IT-WORKS.md](docs/HOW-IT-WORKS.md) walks through every file.

![Waveform: DOT4, DOT4, ADD computing an 8-element int8 dot product](docs/dot4_wave.svg)

*The last cycles of the test program: two `DOT4` instructions and an `ADD` compute
[1,2,3,4,-1,-2,-3,-4] · [5,6,7,8,1,1,1,1] = 60.*

## Layout

| File | What it is |
|---|---|
| `rtl/cpu_pkg.sv` | Widths (32-bit datapath, 16 registers) and opcodes |
| `rtl/alu.sv` | Combinational ALU: `ADD`, `SUB`, `MUL` (low 32 bits), `DOT4` (int8), `zero` flag |
| `rtl/regfile.sv` | 16 x 32 register file, 2 read ports, 1 write port |
| `rtl/cpu.sv` | Single-cycle datapath: PC, instruction ROM, decode, regfile, ALU, write back, assertions |
| `prog/test.hex` | Test program, one 32-bit instruction per line; ends with an 8-element int8 dot product |
| `tb/tb_alu.sv` | ALU corner cases, hand-computed DOT4 cases, 20,000 random vectors against a reference model |
| `tb/tb_cpu.sv` | Runs `prog/test.hex` and checks every register |
| `tb/cocotb/test_alu.py` | Python testbench: hand-computed DOT4 cases + 10,000 random vectors |
| `synth/` | Vivado batch script for synthesis, timing and utilization of the ALU |
| `asic/` | LibreLane config for the SKY130 RTL-to-GDSII flow |
| `scripts/wave_svg.py` | Renders the waveform above from the simulation's VCD |

## Instruction format

```
 31    28 27   24 23   20 19   16 15                0
+--------+-------+-------+-------+-------------------+
|   op   |  rd   |  rs1  |  rs2  |        imm        |
+--------+-------+-------+-------+-------------------+
```

| op | Mnemonic | Effect |
|---|---|---|
| `0` | `NOP`  | nothing |
| `1` | `ADD`  | `rd = rs1 + rs2` |
| `2` | `SUB`  | `rd = rs1 - rs2` |
| `3` | `MUL`  | `rd = rs1 * rs2` (low 32 bits, same for signed and unsigned) |
| `4` | `LI`   | `rd = sign-extended imm` |
| `5` | `DOT4` | `rd = sum of rs1[i] * rs2[i]` over four signed int8 lanes (lane 0 = bits 7:0) |
| `6` | `LHI`  | `rd = {imm, rs1[15:0]}`: after `LI`, sets the upper half of a 32-bit constant |
| `F` | `HALT` | stop the PC |

Example: `35120000` is `MUL r5, r1, r2`.

A dot product longer than 4 is `DOT4` per group of four lanes, then `ADD` to accumulate.
`DOT4` never overflows: the largest result is 4 x (-128 x -128) = 65536.

## Run it

Needs [Verilator](https://verilator.org) 5.036 or newer.

```bash
make test            # SystemVerilog testbenches (with assertions)
```

```bash
python3 -m venv .venv && .venv/bin/pip install -r tb/cocotb/requirements.txt
make cocotb          # Python testbench
```

```bash
make wave            # writes build/wave.vcd; open it with Surfer or GTKWave
```

## Synthesize and check timing (Vivado)

```bash
vivado -mode batch -source synth/synth.tcl
```

Reports land in `build/vivado/`. Set `PART` in `synth/synth.tcl` to your board.
The script synthesizes `synth/alu_timing_top.sv`, which puts registers around the ALU
so the timing report shows the real path through the DSP48 multiplier. Lower the clock
period in `synth/alu_timing.xdc` to see where that path stops meeting timing.
