# apks-lab3-i2c — ЛР №3, варіант 8: I2C Master (Verilog)

Структура: `src/` (i2c_tx, i2c_rx, i2c_master), `tb/` (тестбенч + модель Slave), `docs/` (діаграми), `scripts/`.

## Запуск
    sh scripts/run_sim.sh      # симуляція (Icarus Verilog), створює i2c_master_tb.vcd
    gtkwave i2c_master_tb.vcd  # осцилограми
    sh scripts/run_synth.sh    # синтез iCE40 HX8K + Fmax (Yosys, nextpnr)

## Git
    git init && git checkout -b develop
    git add README.md && git commit -m "init"
    git checkout -b feature/lab3-i2c
    git add src && git commit -m "feat: i2c master tx/rx/top modules"
    git add tb scripts && git commit -m "test: i2c testbench with slave model"
    git add docs && git commit -m "docs: FSM diagram"
    git remote add origin <URL> && git push -u origin develop feature/lab3-i2c
    # PR "lab3/testbench" feature/lab3-i2c -> develop, reviewer: andrii-s-spitzer-lpnu-ua,
    # в опис PR додати скріншоти консолі й осцилограм
