`timescale 1ns / 1ps
//==============================================================================
// Файл   : i2c_tx.v
// Модуль : i2c_tx - передавач (керуючий автомат) I2C Master
//
// Призначення:
//   Формує на лініях SCL та SDA повну транзакцію I2C-майстра:
//     START -> [ADDR(7) + R/W] -> ACK slave -> (байт даних -> ACK slave)
//     або (байт даних від slave -> NACK від master) -> STOP.
//   Шини SCL і SDA є відкритими стоками (open-drain): модуль лише керує
//   сигналами "відпустити лінію" (1) або "притиснути лінію до 0" (0).
//   Підтяжку до лог. 1 забезпечують зовнішні резистори (pull-up).
//
// Тактування:
//   Один період SCL ділиться на 4 чверті (Q0..Q3), тривалість чверті -
//   CLK_DIV тактів clk. Частота SCL: f_scl = f_clk / (4 * CLK_DIV).
//   Приклад: f_clk = 100 МГц, CLK_DIV = 250 -> 100 кГц (Standard-mode);
//            CLK_DIV = 25 -> 1 МГц (Fast-mode Plus).
//   Q0: SCL=0, SDA змінюється;  Q1: SCL=1 (початок);  Q2: SCL=1;  Q3: SCL=0.
//   Імпульс sample видається в кінці Q1 (SDA гарантовано стабільна) -
//   за ним читається ACK або біт даних.
//
// FSM (9 станів):
//   S_IDLE  - шина вільна (SCL=1, SDA=1), очікування start;
//   S_START - умова START: SDA 1->0 при SCL=1;
//   S_ADDR  - передача 7 біт адреси і біта R/W (MSB first);
//   S_ACK_A - читання ACK від slave після адреси;
//   S_WDATA - передача байта даних (режим запису);
//   S_ACK_D - читання ACK від slave після байта даних;
//   S_RDATA - прийом байта даних від slave (SDA відпущена);
//   S_MNACK - master видає NACK (SDA=1) після останнього прийнятого байта;
//   S_STOP  - умова STOP: SDA 0->1 при SCL=1, імпульс done.
//
// Обмеження: розтягування такту (clock stretching) slave-пристроєм не
// підтримується; мінімальне значення CLK_DIV = 2.
//==============================================================================
module i2c_tx #(
    parameter CLK_DIV = 250          // тактів clk в одній чверті періоду SCL (мін. 2)
) (
    input  wire       clk,           // системний тактовий сигнал
    input  wire       rst,           // синхронне скидання, активний рівень 1
    input  wire       start,         // імпульс запуску транзакції (1 такт)
    input  wire       rw,            // 0 - запис у slave, 1 - читання зі slave
    input  wire [6:0] addr,          // 7-бітна адреса slave-пристрою
    input  wire [7:0] tx_data,       // байт для запису
    input  wire       sda_i,         // синхронізована лінія SDA (з i2c_rx)
    output reg        scl_o,         // 1 - відпустити SCL, 0 - притиснути до 0
    output reg        sda_o,         // 1 - відпустити SDA, 0 - притиснути до 0
    output reg        busy,          // 1 - транзакція триває
    output reg        done,          // імпульс (1 такт) - транзакцію завершено
    output reg        ack_error,     // 1 - slave не підтвердив (NACK) в останній транзакції
    output reg        sample,        // імпульс (1 такт) - момент зчитування SDA
    output wire       rd_phase       // 1 - триває прийом байта даних (для i2c_rx)
);

    // Розрядність лічильника дільника частоти
    localparam DIV_W = (CLK_DIV > 1) ? $clog2(CLK_DIV) : 1;

    // Кодування станів FSM
    localparam [3:0] S_IDLE  = 4'd0,
                     S_START = 4'd1,
                     S_ADDR  = 4'd2,
                     S_ACK_A = 4'd3,
                     S_WDATA = 4'd4,
                     S_ACK_D = 4'd5,
                     S_RDATA = 4'd6,
                     S_MNACK = 4'd7,
                     S_STOP  = 4'd8;

    reg [3:0]       state;           // поточний стан FSM
    reg [1:0]       ph;              // номер поточної чверті періоду SCL (0..3)
    reg [2:0]       bit_cnt;         // номер біта, що передається/приймається
    reg [7:0]       shift_reg;       // зсувний регістр передачі (MSB first)
    reg [7:0]       wr_byte;         // збережений байт даних для запису
    reg             is_read;         // збережений біт R/W
    reg             ack_bit;         // останній прочитаний ACK-біт (0 = ACK)
    reg [DIV_W-1:0] div_cnt;         // лічильник дільника частоти

    // tick = 1, коли минула одна чверть періоду SCL (CLK_DIV тактів clk)
    wire tick = (div_cnt == CLK_DIV - 1);

    assign rd_phase = (state == S_RDATA);

    always @(posedge clk) begin
        if (rst) begin
            state     <= S_IDLE;
            ph        <= 2'd0;
            bit_cnt   <= 3'd0;
            shift_reg <= 8'd0;
            wr_byte   <= 8'd0;
            is_read   <= 1'b0;
            ack_bit   <= 1'b1;
            div_cnt   <= {DIV_W{1'b0}};
            scl_o     <= 1'b1;
            sda_o     <= 1'b1;
            busy      <= 1'b0;
            done      <= 1'b0;
            ack_error <= 1'b0;
            sample    <= 1'b0;
        end else begin
            // Одноразові імпульси за замовчуванням скидаються
            done   <= 1'b0;
            sample <= 1'b0;

            // Дільник частоти: у стані IDLE стоїть, інакше рахує до CLK_DIV-1
            if (state == S_IDLE || tick) div_cnt <= {DIV_W{1'b0}};
            else                         div_cnt <= div_cnt + 1'b1;

            // Імпульс зчитування: у кінці чверті Q1 (середина високого рівня SCL)
            if (tick && state != S_IDLE && ph == 2'd1) sample <= 1'b1;

            // Фіксація ACK-біта від slave
            if (sample && (state == S_ACK_A || state == S_ACK_D))
                ack_bit <= sda_i;

            case (state)
                //----------------------------------------------------------
                S_IDLE: begin
                    scl_o <= 1'b1;
                    sda_o <= 1'b1;
                    if (start) begin
                        shift_reg <= {addr, rw};   // адреса + біт R/W
                        wr_byte   <= tx_data;
                        is_read   <= rw;
                        ack_error <= 1'b0;
                        busy      <= 1'b1;
                        ph        <= 2'd0;
                        state     <= S_START;
                    end
                end
                //----------------------------------------------------------
                S_START: if (tick) begin
                    case (ph)
                        2'd0: begin sda_o <= 1'b0; ph <= 2'd1; end  // SDA 1->0 при SCL=1
                        2'd1: begin scl_o <= 1'b0; ph <= 2'd2; end  // SCL опускається
                        default: begin                              // виставити 1-й біт
                            sda_o   <= shift_reg[7];
                            bit_cnt <= 3'd0;
                            ph      <= 2'd0;
                            state   <= S_ADDR;
                        end
                    endcase
                end
                //----------------------------------------------------------
                // Передача 8 біт: адреса+R/W (S_ADDR) або даних (S_WDATA)
                S_ADDR, S_WDATA: if (tick) begin
                    case (ph)
                        2'd0: begin scl_o <= 1'b1; ph <= 2'd1; end
                        2'd1: ph <= 2'd2;
                        2'd2: begin scl_o <= 1'b0; ph <= 2'd3; end
                        default: begin
                            ph <= 2'd0;
                            if (bit_cnt == 3'd7) begin      // 8-й біт передано
                                sda_o   <= 1'b1;            // відпустити SDA для ACK
                                bit_cnt <= 3'd0;
                                state   <= (state == S_ADDR) ? S_ACK_A : S_ACK_D;
                            end else begin                  // наступний біт
                                shift_reg <= {shift_reg[6:0], 1'b0};
                                sda_o     <= shift_reg[6];
                                bit_cnt   <= bit_cnt + 1'b1;
                            end
                        end
                    endcase
                end
                //----------------------------------------------------------
                // Дев'ятий такт SCL / прийом даних / NACK master
                S_ACK_A, S_ACK_D, S_RDATA, S_MNACK: if (tick) begin
                    case (ph)
                        2'd0: begin scl_o <= 1'b1; ph <= 2'd1; end
                        2'd1: ph <= 2'd2;
                        2'd2: begin scl_o <= 1'b0; ph <= 2'd3; end
                        default: begin
                            ph <= 2'd0;
                            case (state)
                                S_ACK_A:
                                    if (ack_bit) begin          // NACK на адресу
                                        ack_error <= 1'b1;
                                        sda_o     <= 1'b0;     // підготовка до STOP
                                        state     <= S_STOP;
                                    end else if (is_read) begin // ACK, режим читання
                                        bit_cnt <= 3'd0;        // SDA залишається відпущеною
                                        state   <= S_RDATA;
                                    end else begin              // ACK, режим запису
                                        shift_reg <= wr_byte;
                                        sda_o     <= wr_byte[7];
                                        bit_cnt   <= 3'd0;
                                        state     <= S_WDATA;
                                    end
                                S_ACK_D: begin
                                    if (ack_bit) ack_error <= 1'b1;
                                    sda_o <= 1'b0;              // підготовка до STOP
                                    state <= S_STOP;
                                end
                                S_RDATA:
                                    if (bit_cnt == 3'd7) begin  // прийнято 8 біт
                                        bit_cnt <= 3'd0;
                                        state   <= S_MNACK;     // SDA=1 -> NACK
                                    end else begin
                                        bit_cnt <= bit_cnt + 1'b1;
                                    end
                                default: begin                  // S_MNACK
                                    sda_o <= 1'b0;              // підготовка до STOP
                                    state <= S_STOP;
                                end
                            endcase
                        end
                    endcase
                end
                //----------------------------------------------------------
                S_STOP: if (tick) begin
                    case (ph)
                        2'd0: begin scl_o <= 1'b1; ph <= 2'd1; end  // SCL піднімається
                        2'd1: begin sda_o <= 1'b1; ph <= 2'd2; end  // SDA 0->1 при SCL=1
                        default: begin
                            ph    <= 2'd0;
                            busy  <= 1'b0;
                            done  <= 1'b1;
                            state <= S_IDLE;
                        end
                    endcase
                end
                //----------------------------------------------------------
                default: state <= S_IDLE;
            endcase
        end
    end

endmodule
