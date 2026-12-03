# ASIC flow: RTL to GDSII on SkyWater 130 nm

The registered ALU (`synth/alu_timing_top.sv`) goes through the full open-source ASIC flow
with [LibreLane](https://github.com/librelane/librelane): Yosys synthesis, floorplanning,
placement, clock-tree synthesis, routing with OpenROAD, then DRC, LVS and signoff timing.

The workflow [`asic.yml`](../.github/workflows/asic.yml) runs it whenever the ALU changes and
attaches the layout image, GDS file and metrics to the run as the `asic-results` artifact.
Results will be added here after the first successful run.

Run it locally (needs Docker):

```bash
pip install librelane==3.0.17
librelane --dockerized --run-tag local asic/config.json
python asic/summarize.py asic/runs/local
```
