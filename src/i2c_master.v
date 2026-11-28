`timescale 1ns / 1ps
//==============================================================================
// Файл   : i2c_master.v
// Модуль : i2c_master - верхній модуль I2C Master (передавач + приймач)
//
// Підтримує транзакції "запис одного байта" і "читання одного байта"
// для 7-бітної адреси. Лінії scl та sda - відкриті стоки: master лише
// притискає їх до 0 або відпускає (стан Z), підтяжку до 1 забезпечують
// зовнішні резистори (у тестбенчі - net типу tri1).
//
// Керування: виставити rw, addr, tx_data і подати імпульс start (1 такт).
// Завершення: імпульс done; ack_error = 1, якщо slave не підтвердив обмін;
// для читання результат у rx_data (супроводжується імпульсом rx_valid).
//==============================================================================
module i2c_master #(
    parameter CLK_DIV = 250          // тактів clk в чверті періоду SCL (мін. 2)
) (
    input  wire       clk,           // системний тактовий сигнал
    input  wire       rst,           // синхронне скидання, активний рівень 1
    input  wire       start,         // імпульс запуску транзакції (1 такт)
    input  wire       rw,            // 0 - запис, 1 - читання
    input  wire [6:0] addr,          // адреса slave-пристрою
    input  wire [7:0] tx_data,       // байт для запису
    output wire       busy,          // транзакція триває
    output wire       done,          // імпульс: транзакцію завершено
    output wire       ack_error,     // slave відповів NACK
    output wire [7:0] rx_data,       // прочитаний байт
    output wire       rx_valid,      // імпульс: rx_data дійсне
    inout  wire       scl,           // лінія SCL (open-drain)
    inout  wire       sda            // лінія SDA (open-drain)
);

    wire scl_o, sda_o;               // 1 - відпустити лінію, 0 - притиснути до 0
    wire sample, rd_phase, sda_sync;

    // Відкритий стік: або 0, або висока імпеданс (Z)
    assign scl = scl_o ? 1'bz : 1'b0;
    assign sda = sda_o ? 1'bz : 1'b0;

    i2c_tx #(.CLK_DIV(CLK_DIV)) u_tx (
        .clk(clk), .rst(rst), .start(start), .rw(rw), .addr(addr),
        .tx_data(tx_data), .sda_i(sda_sync),
        .scl_o(scl_o), .sda_o(sda_o),
        .busy(busy), .done(done), .ack_error(ack_error),
        .sample(sample), .rd_phase(rd_phase)
    );

    i2c_rx u_rx (
        .clk(clk), .rst(rst), .sda_in(sda),
        .sample(sample), .rd_phase(rd_phase),
        .sda_sync(sda_sync), .rx_data(rx_data), .rx_valid(rx_valid)
    );

endmodule
