`timescale 1ns / 1ps
//==============================================================================
// Файл   : i2c_rx.v
// Модуль : i2c_rx - приймач I2C Master
//
// Призначення:
//   1) синхронізує асинхронну лінію SDA двома тригерами (захист від
//      метастабільності); синхронізоване значення також використовує
//      передавач для читання ACK;
//   2) під час прийому байта (rd_phase = 1) за кожним імпульсом sample
//      зсуває в регістр один біт SDA (MSB first); після восьмого біта
//      записує слово в rx_data і видає імпульс rx_valid.
//
// Окремого автомата приймач не має: його стан визначають сигнал rd_phase
// (від FSM передавача) і лічильник бітів bit_cnt.
//==============================================================================
module i2c_rx (
    input  wire       clk,        // системний тактовий сигнал
    input  wire       rst,        // синхронне скидання, активний рівень 1
    input  wire       sda_in,     // лінія SDA з шини (асинхронна)
    input  wire       sample,     // імпульс зчитування (з i2c_tx)
    input  wire       rd_phase,   // 1 - триває прийом байта даних (з i2c_tx)
    output wire       sda_sync,   // синхронізована лінія SDA
    output reg  [7:0] rx_data,    // прийнятий байт
    output reg        rx_valid    // імпульс (1 такт) - rx_data дійсне
);

    reg       sda_ff1, sda_ff2;   // дворівневий синхронізатор SDA
    reg [2:0] bit_cnt;            // кількість уже прийнятих бітів
    reg [6:0] shift_reg;          // зсувний регістр (перші 7 біт)

    assign sda_sync = sda_ff2;

    always @(posedge clk) begin
        if (rst) begin
            sda_ff1   <= 1'b1;
            sda_ff2   <= 1'b1;
            bit_cnt   <= 3'd0;
            shift_reg <= 7'd0;
            rx_data   <= 8'd0;
            rx_valid  <= 1'b0;
        end else begin
            sda_ff1  <= sda_in;
            sda_ff2  <= sda_ff1;
            rx_valid <= 1'b0;

            if (!rd_phase) begin
                bit_cnt <= 3'd0;                         // поза прийомом лічильник скинуто
            end else if (sample) begin
                if (bit_cnt == 3'd7) begin               // 8-й біт: слово зібрано
                    rx_data  <= {shift_reg, sda_sync};
                    rx_valid <= 1'b1;
                    bit_cnt  <= 3'd0;
                end else begin
                    shift_reg <= {shift_reg[5:0], sda_sync};
                    bit_cnt   <= bit_cnt + 1'b1;
                end
            end
        end
    end

endmodule
