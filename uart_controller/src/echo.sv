module echo #(
    parameter CLK_FREQ     = 12000000,
    parameter BAUD_RATE    = 115200,
    parameter FRAC_BITS    = 4,
    parameter MESSAGE_BITS = 8
)(
    input logic                    clk,
    input logic                    rx,
    output logic                   tx
);

    typedef enum logic {
        IDLE,
        ECHO_BYTE
    } mode_t;

    typedef struct packed {
        mode_t                   mode;
        logic                    tx_start;
        logic [7:0]              tx_data;
    } state_t;

    state_t state_d, state_q;

    logic       tx_busy;

    logic [7:0] rx_data;
    logic       rx_valid;

    uart_rx #(
        .CLK_FREQ       (CLK_FREQ),
        .BAUD_RATE      (BAUD_RATE),
        .FRAC_BITS      (FRAC_BITS),
        .MESSAGE_BITS   (MESSAGE_BITS)
    ) uart_rx_inst (
        .clk            (clk),
        .rst            (1'b0),
        .rx             (rx),
        .rx_data        (rx_data),
        .rx_valid       (rx_valid),
        .rx_err         ()
    );

    uart_tx #(
        .CLK_FREQ       (CLK_FREQ),
        .BAUD_RATE      (BAUD_RATE),
        .FRAC_BITS      (FRAC_BITS),
        .MESSAGE_BITS   (MESSAGE_BITS)
    ) uart_tx_inst (
        .clk            (clk),
        .rst            (1'b0),
        .start          (state_q.tx_start),
        .tx_data        (state_q.tx_data),
        .tx             (tx),
        .tx_busy        (tx_busy)
    );

    always_comb begin
        state_d = state_q;

        state_d.tx_start = 1'b0;

        case (state_q.mode)
            IDLE: begin
                if (rx_valid) begin
                    state_d.mode     = ECHO_BYTE;
                    if (rx_data >= "a" && rx_data <= "z") begin
                        state_d.tx_data  = rx_data - ("a" - "A");
                    end else begin
                        state_d.tx_data  = rx_data;
                    end
                    state_d.tx_start = 1'b1;
                end
            end
            ECHO_BYTE: begin
                if (~tx_busy) begin
                    state_d.mode = IDLE;
                end
            end
        endcase
                    
    end

    always_ff @(posedge clk) begin
        state_q <= state_d;
    end

endmodule
