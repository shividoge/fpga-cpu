# ASIC flow: RTL to GDSII on SkyWater 130 nm

The registered ALU (`synth/alu_timing_top.sv`) goes through the full open-source ASIC flow
with [LibreLane](https://github.com/librelane/librelane): Yosys synthesis, floorplanning,
placement, clock-tree synthesis, routing with OpenROAD, then DRC, LVS and signoff timing.

The workflow [`asic.yml`](../.github/workflows/asic.yml) runs it whenever the ALU changes and
attaches the layout image, GDS file and metrics to the run as the `asic-results` artifact.

## Results (first run, 50 MHz target)

![Routed SKY130 layout of the registered ALU](layout.png)

| Metric | Value |
|---|---|
| Die size | 361 x 372 um (0.134 mm²) |
| Standard cells | 7,208 |
| Core utilization | 47% |
| DRC errors (Magic) | 0 |
| LVS errors | 0 |
| Hold violations | 0 |
| Total power | 22 mW |

**Timing at a 20 ns clock (50 MHz), worst setup slack per PVT corner:**

| Corner | Process, temperature, voltage | Worst setup slack |
|---|---|---|
| Fast | ff, -40 °C, 1.95 V | +12.4 ns |
| Typical | tt, 25 °C, 1.80 V | +8.0 ns (meets ~83 MHz) |
| Slow | ss, 100 °C, 1.60 V | **-3.3 ns** (needs ~23.3 ns, about 43 MHz) |

The design meets 50 MHz at typical conditions but not at the slow corner. A chip has to
work at its worst corner, so the honest sign-off frequency is about 43 MHz. The likely
critical path is the single-cycle 32 x 32 multiplier, the deepest logic in the ALU (the next
step is to confirm it in the STA report). Pipelining the multiplier, the same fix as on the
FPGA, is the way to reach 50 MHz at every corner.

The GDS file and full metrics are in the `asic-results` artifact of the
[asic workflow run](https://github.com/shividoge/fpga-cpu/actions/runs/47057059097).

Run it locally (needs Docker):

```bash
pip install librelane==3.0.17
librelane --dockerized --run-tag local asic/config.json
python asic/summarize.py asic/runs/local
```
