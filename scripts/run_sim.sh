#!/bin/sh
# Симуляція: Icarus Verilog (+ GTKWave для осцилограм)
mkdir -p build
iverilog -g2005 -o build/sim.vvp src/i2c_tx.v src/i2c_rx.v src/i2c_master.v tb/i2c_slave_model.v tb/tb_i2c_master.v
vvp build/sim.vvp | tee build/sim.log
echo "Осцилограми: gtkwave i2c_master_tb.vcd"
