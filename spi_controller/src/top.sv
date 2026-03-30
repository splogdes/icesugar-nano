module top #(
    parameter CLK_FREQ     = 12000000,
    parameter SPI_FREQ     = 1000000,
    parameter BAUD_RATE    = 460800,
    parameter CPOL         = 0,
    parameter CPHA         = 0
)(
    input  logic clk,

    input  logic flash_miso,
    output logic flash_mosi,
    output logic flash_sclk,
    output logic flash_cs_n,

    output logic tx,
    output logic led
);

    localparam JEDEC = 8'h9F;
    localparam WAKEUP = 8'hAB;

    typedef enum logic [2:0] {
        INIT_WAIT = 3'b000,
        IDLE = 3'b001,
        SEND_WAKEUP = 3'b010,
        WAIT_WAKEUP = 3'b011,
        START_READ_JEDEC = 3'b100,
        READ_JEDEC = 3'b101,
        SEND_UART = 3'b110,
        DONE = 3'b111
    } mode_t;

    typedef struct packed {
        mode_t                   mode;

        logic [3:0][7:0]         jedec;
        logic [3:0]              jedec_index;

        logic                    first_byte;

        logic [7:0]              flash_tx_data;
        logic                    flash_start;

        logic                    flash_last;

        logic [7:0]              uart_tx_data;
        logic                    uart_start;

        logic [24:0]             done_counter;

    } state_t;

    state_t state_d, state_q;

    logic [7:0] flash_rx_data;
    logic       flash_rx_valid;
    logic       flash_tx_ready;

    spi_master #(
        .CLK_FREQ       (CLK_FREQ),
        .SPI_FREQ       (SPI_FREQ),
        .CPOL           (CPOL),
        .CPHA           (CPHA)
    ) spi_master_inst (
        .clk            (clk),
        .rst            (1'b0),
        .start          (state_q.flash_start),
        .tx_data        (state_q.flash_tx_data),
        .tx_ready       (flash_tx_ready),
        .rx_data        (flash_rx_data),
        .rx_valid       (flash_rx_valid),
        .last           (state_q.flash_last),
        .sclk           (flash_sclk),
        .mosi           (flash_mosi),
        .miso           (flash_miso),
        .cs_n           (flash_cs_n)
    );

    logic   uart_tx_busy;

    uart_tx #(
        .CLK_FREQ       (CLK_FREQ),
        .BAUD_RATE      (BAUD_RATE),
        .FRAC_BITS      (4),
        .MESSAGE_BITS   (8)
    ) uart_tx_inst (
        .clk            (clk),
        .rst            (1'b0),
        .start          (state_q.uart_start),
        .tx_data        (state_q.uart_tx_data),
        .tx             (tx),
        .tx_busy        (uart_tx_busy)
    );

    logic [3:0] jedec_nibble;

    always_comb begin
        state_d = state_q;

        state_d.flash_start = 1'b0;
        state_d.flash_last  = 1'b0;

        state_d.uart_start  = 1'b0;
        state_d.flash_tx_data = '0;

        jedec_nibble = '0;

        case (state_q.mode)
            INIT_WAIT: begin
                state_d.done_counter = state_q.done_counter + 1;
                if (state_q.done_counter == '1) begin
                    state_d.mode = IDLE;
                end
            end
            IDLE: begin
                state_d.flash_tx_data = WAKEUP;
                state_d.flash_start   = 1'b1;
                state_d.flash_last    = 1'b1;
                state_d.mode          = SEND_WAKEUP;
                state_d.jedec_index   = '0;
            end
            SEND_WAKEUP: begin
                if (flash_rx_valid) begin
                    state_d.mode = WAIT_WAKEUP;
                    state_d.done_counter = '0;
                end
            end
            WAIT_WAKEUP: begin
                state_d.done_counter = state_q.done_counter + 1;
                if (state_q.done_counter > 100) begin
                    state_d.mode = START_READ_JEDEC;
                end
            end
            START_READ_JEDEC: begin
                state_d.flash_tx_data = JEDEC;
                state_d.flash_start   = 1'b1;
                state_d.mode          = READ_JEDEC;
                state_d.jedec_index   = '0;
            end
            READ_JEDEC: begin
                if (flash_tx_ready && state_q.jedec_index < 3) begin
                    state_d.flash_start = 1'b1;
                    state_d.flash_last  = (state_q.jedec_index == 2);
                end
                if (flash_rx_valid) begin
                    state_d.jedec_index = state_q.jedec_index + 1;
                    state_d.jedec[state_q.jedec_index] = flash_rx_data;
                    if (state_q.jedec_index == 3) begin
                        state_d.mode        = SEND_UART;
                        state_d.jedec_index = '0;
                    end
                end
            end
            SEND_UART: begin
                if (!uart_tx_busy && !state_q.uart_start) begin
                    state_d.uart_start  = 1'b1;
                    state_d.jedec_index = state_q.jedec_index + 1;

                    case (state_q.jedec_index)
                        4'd0: state_d.uart_tx_data = "0";
                        4'd1: state_d.uart_tx_data = "x";
                        4'd2: jedec_nibble = state_q.jedec[1][7:4];
                        4'd3: jedec_nibble = state_q.jedec[1][3:0];
                        4'd4: jedec_nibble = state_q.jedec[2][7:4];
                        4'd5: jedec_nibble = state_q.jedec[2][3:0];
                        4'd6: jedec_nibble = state_q.jedec[3][7:4];
                        4'd7: jedec_nibble = state_q.jedec[3][3:0];
                        4'd8: state_d.uart_tx_data = 8'h0D; // '\r'
                        4'd9: begin
                            state_d.uart_tx_data = 8'h0A; // '\n'
                            state_d.mode         = DONE;
                            state_d.done_counter = '0;
                        end
                        default: begin
                            state_d.uart_start  = 1'b0;
                            state_d.jedec_index = state_q.jedec_index;
                        end
                    endcase

                    if (state_q.jedec_index >= 4'd2 && state_q.jedec_index <= 4'd7) begin
                        state_d.uart_tx_data = (jedec_nibble < 4'd10) ?
                            ("0" + 8'(jedec_nibble)) : ("A" + 8'(jedec_nibble - 4'd10));
                    end
                end
            end
            DONE: begin
                state_d.done_counter = state_q.done_counter + 1;
                if (state_q.done_counter == '1) begin
                    state_d.mode = START_READ_JEDEC;
                end
            end
        endcase         
    end

    always_ff @(posedge clk) begin
        state_q               <= state_d;
    end

    assign led = (state_q.mode != DONE);

endmodule
