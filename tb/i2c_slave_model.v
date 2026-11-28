`timescale 1ns / 1ps
//==============================================================================
// Файл   : i2c_slave_model.v  (тільки для симуляції, не синтезується)
// Модуль : i2c_slave_model - поведінкова модель I2C Slave
//
//   - розпізнає START (спад SDA при SCL=1) та власну адресу SLAVE_ADDR;
//   - на запис: приймає байт, зберігає в received_data, відповідає ACK;
//   - на читання: видає байт read_data (MSB first), ACK на адресу;
//   - на чужу адресу не відповідає (master побачить NACK).
//==============================================================================
module i2c_slave_model #(
    parameter [6:0] SLAVE_ADDR = 7'h50
) (
    input  wire       scl,
    inout  wire       sda,
    input  wire [7:0] read_data,       // байт, який slave віддає при читанні
    output reg  [7:0] received_data,   // останній байт, прийнятий slave
    output reg  [6:0] last_addr,       // остання адреса, на яку slave відповів
    output reg        last_rw          // біт R/W останньої транзакції
);

    reg       sda_low;                 // 1 - slave притискає SDA до 0
    reg [7:0] shreg;
    assign sda = sda_low ? 1'b0 : 1'bz;

    // Прийом 8 біт по фронтах SCL (MSB first)
    task recv_byte;
        output [7:0] b;
        integer k;
        begin
            for (k = 7; k >= 0; k = k - 1) begin
                @(posedge scl);
                b[k] = sda;
            end
        end
    endtask

    // ACK: притиснути SDA на дев'ятий такт; повертається в кінці цього такту
    // (SDA залишається притиснутою - викликач сам відпускає або ставить біт)
    task ack_low;
        begin
            @(negedge scl);
            sda_low = 1'b1;
            @(negedge scl);
        end
    endtask

    // Видати байт на SDA (MSB first), біти змінюються по спаду SCL
    task send_byte;
        input [7:0] d;
        integer k;
        begin
            for (k = 7; k >= 0; k = k - 1) begin
                sda_low = ~d[k];
                @(negedge scl);
            end
            sda_low = 1'b0;
        end
    endtask

    initial begin
        sda_low       = 1'b0;
        received_data = 8'h00;
        last_addr     = 7'h00;
        last_rw       = 1'b0;
        forever begin
            @(negedge sda);
            if (scl === 1'b1) begin                    // умова START
                recv_byte(shreg);
                if (shreg[7:1] == SLAVE_ADDR) begin    // адреса збіглася
                    last_addr = shreg[7:1];
                    last_rw   = shreg[0];
                    ack_low;                           // ACK на адресу
                    if (shreg[0]) begin                // читання: віддати байт
                        send_byte(read_data);
                    end else begin                     // запис: прийняти байт
                        sda_low = 1'b0;
                        recv_byte(shreg);
                        received_data = shreg;
                        ack_low;                       // ACK на байт даних
                        sda_low = 1'b0;
                    end
                end
            end
        end
    end

endmodule
