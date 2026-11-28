`timescale 1ns / 1ps
//==============================================================================
// Файл   : tb_i2c_master.v  (тестбенч із самоперевіркою)
//
//   - генерує CLK = 100 МГц (період 10 нс) і RESET;
//   - підтягує SCL/SDA до 1 (tri1 - імітація pull-up резисторів);
//   - CLK_DIV = 25 -> f_scl = 100 МГц / (4*25) = 1 МГц;
//   - виконує 10 транзакцій: 4 записи, 4 читання, 2 звернення за
//     неіснуючою адресою (очікується NACK);
//   - для запису перевіряє, що slave отримав байт; для читання - що master
//     прийняв байт slave; для NACK - що ack_error = 1.
//==============================================================================
module tb_i2c_master;

    localparam CLK_DIV    = 25;
    localparam SLAVE_ADDR = 7'h50;

    reg        clk     = 1'b0;
    reg        rst     = 1'b1;
    reg        start   = 1'b0;
    reg        rw      = 1'b0;
    reg  [6:0] addr    = 7'h00;
    reg  [7:0] tx_data = 8'h00;
    wire       busy, done, ack_error, rx_valid;
    wire [7:0] rx_data;

    tri1 scl;                        // шини з підтяжкою до 1
    tri1 sda;

    reg  [7:0] slave_tx = 8'h00;     // байт, який віддає slave при читанні
    wire [7:0] slave_rx;             // байт, який отримав slave при записі
    wire [6:0] slave_addr_seen;
    wire       slave_rw_seen;

    integer tests  = 0;
    integer errors = 0;

    i2c_master #(.CLK_DIV(CLK_DIV)) dut (
        .clk(clk), .rst(rst), .start(start), .rw(rw), .addr(addr),
        .tx_data(tx_data), .busy(busy), .done(done), .ack_error(ack_error),
        .rx_data(rx_data), .rx_valid(rx_valid), .scl(scl), .sda(sda)
    );

    i2c_slave_model #(.SLAVE_ADDR(SLAVE_ADDR)) slave (
        .scl(scl), .sda(sda), .read_data(slave_tx),
        .received_data(slave_rx), .last_addr(slave_addr_seen),
        .last_rw(slave_rw_seen)
    );

    // Тактовий сигнал 100 МГц
    always #5 clk = ~clk;

    // Запуск транзакції та очікування її завершення
    task run_txn;
        input [6:0] a;
        input       r;
        input [7:0] d;
        begin
            @(posedge clk);
            addr <= a; rw <= r; tx_data <= d; start <= 1'b1;
            @(posedge clk);
            start <= 1'b0;
            @(posedge done);
            repeat (20) @(posedge clk);   // пауза між транзакціями
        end
    endtask

    task do_write;
        input [6:0] a;
        input [7:0] d;
        begin
            tests = tests + 1;
            run_txn(a, 1'b0, d);
            if (ack_error === 1'b0 && slave_rx === d &&
                slave_addr_seen === a && slave_rw_seen === 1'b0)
                $display("[%0t ns] TEST %0d WRITE addr=0x%02h data=0x%02h : PASS",
                         $time, tests, a, d);
            else begin
                errors = errors + 1;
                $display("[%0t ns] TEST %0d WRITE addr=0x%02h data=0x%02h : FAIL (slave got 0x%02h, ack_error=%b)",
                         $time, tests, a, d, slave_rx, ack_error);
            end
        end
    endtask

    task do_read;
        input [6:0] a;
        input [7:0] d;
        begin
            tests = tests + 1;
            slave_tx = d;
            run_txn(a, 1'b1, 8'h00);
            if (ack_error === 1'b0 && rx_data === d)
                $display("[%0t ns] TEST %0d READ  addr=0x%02h data=0x%02h : PASS",
                         $time, tests, a, d);
            else begin
                errors = errors + 1;
                $display("[%0t ns] TEST %0d READ  addr=0x%02h expected=0x%02h got=0x%02h : FAIL",
                         $time, tests, a, d, rx_data);
            end
        end
    endtask

    // Звернення за адресою, якої немає на шині: очікуємо NACK
    task do_nack;
        input [6:0] a;
        input       r;
        begin
            tests = tests + 1;
            run_txn(a, r, 8'h99);
            if (ack_error === 1'b1)
                $display("[%0t ns] TEST %0d %s addr=0x%02h (no slave) : NACK detected, PASS",
                         $time, tests, r ? "READ " : "WRITE", a);
            else begin
                errors = errors + 1;
                $display("[%0t ns] TEST %0d addr=0x%02h : FAIL (NACK expected)", $time, tests, a);
            end
        end
    endtask

    initial begin
        $dumpfile("i2c_master_tb.vcd");
        $dumpvars(0, tb_i2c_master);

        repeat (5) @(posedge clk);
        rst <= 1'b0;
        repeat (10) @(posedge clk);

        do_write(SLAVE_ADDR, 8'hA5);
        do_write(SLAVE_ADDR, 8'h3C);
        do_write(SLAVE_ADDR, 8'hFF);
        do_write(SLAVE_ADDR, 8'h00);
        do_read (SLAVE_ADDR, 8'h5A);
        do_read (SLAVE_ADDR, 8'hC3);
        do_read (SLAVE_ADDR, 8'hFF);
        do_read (SLAVE_ADDR, 8'h81);
        do_nack (7'h2A, 1'b0);
        do_nack (7'h2B, 1'b1);

        if (errors == 0) $display("ALL %0d TESTS PASSED", tests);
        else             $display("%0d OF %0d TESTS FAILED", errors, tests);
        $finish;
    end

    // Сторожовий таймер: захист від зависання симуляції
    initial begin
        #5_000_000;
        $display("TIMEOUT: simulation hung");
        $finish;
    end

endmodule
