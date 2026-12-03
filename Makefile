RTL := rtl/cpu_pkg.sv rtl/alu.sv rtl/regfile.sv rtl/cpu.sv
VFLAGS := --binary --timing --assert --trace -Wall -Wno-fatal --Mdir build
PYTHON ?= .venv/bin/python

.PHONY: test cocotb wave wave-svg clean
test: build/Vtb_alu build/Vtb_cpu
	./build/Vtb_alu
	./build/Vtb_cpu

# Python testbench (needs: pip install -r tb/cocotb/requirements.txt)
cocotb:
	$(PYTHON) -m pytest -q tb/cocotb

# Dumps build/wave.vcd. Open it with: surfer build/wave.vcd
wave: build/Vtb_cpu
	./build/Vtb_cpu +trace

# Renders the dot-product cycles to docs/dot4_wave.svg (needs: pip install wavedrom)
wave-svg: wave
	$(PYTHON) scripts/wave_svg.py

build/Vtb_%: $(RTL) tb/tb_%.sv
	verilator $(VFLAGS) --top-module tb_$* $(RTL) tb/tb_$*.sv -o Vtb_$*

clean:
	rm -rf build
