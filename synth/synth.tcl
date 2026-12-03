# Non-project Vivado run: synthesize the registered ALU and report timing and utilization.
# Usage (from the repo root):  vivado -mode batch -source synth/synth.tcl
# Change PART to your board's device. Default is the Zynq-7020 (PYNQ-Z2 / Zybo Z7-20).
set PART xc7z020clg400-1
file mkdir build/vivado

read_verilog -sv {rtl/cpu_pkg.sv rtl/alu.sv synth/alu_timing_top.sv}
# Out-of-context: no I/O pins are needed for a timing study of the ALU alone.
read_xdc -mode out_of_context synth/alu_timing.xdc

synth_design -top alu_timing_top -part $PART -mode out_of_context

report_timing_summary -file build/vivado/timing_summary.rpt
report_timing -max_paths 5 -file build/vivado/timing_paths.rpt
report_utilization -file build/vivado/utilization.rpt

puts "Reports written to build/vivado/"
