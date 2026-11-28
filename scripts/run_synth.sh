#!/bin/sh
# Синтез і часовий аналіз для Lattice iCE40 HX8K (Yosys + nextpnr)
mkdir -p build
yosys -p "read_verilog src/i2c_tx.v src/i2c_rx.v src/i2c_master.v; synth_ice40 -top i2c_master -json build/i2c.json; stat" | tee build/yosys.log
nextpnr-ice40 --hx8k --package ct256 --json build/i2c.json --freq 100 --pcf-allow-unconstrained 2>&1 | tee build/nextpnr.log
