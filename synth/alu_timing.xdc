# 100 MHz target. Tighten the period to find where the multiplier path fails timing.
create_clock -name clk -period 10.000 [get_ports clk]
