module uart_tx # (
    parameter CLK_FREQ     = 12000000,
    parameter BAUD_RATE    = 115200,
    parameter FRAC_BITS    = 4,
    parameter MESSAGE_BITS = 8
)(
    input  logic                    clk,
    input  logic                    rst,
    input  logic                    start,
    input  logic [MESSAGE_BITS-1:0] tx_data,
    output logic                    tx,
    output logic                    tx_busy
);

    localparam COUNT_BITS = $clog2(MESSAGE_BITS) + 1;

    typedef enum logic [1:0] {
        IDLE,
        START_BIT,
        DATA_BITS,
        STOP_BIT
    } mode_t;

    typedef struct packed {
        mode_t                   mode;
        logic [COUNT_BITS-1:0]   bit_index;
        logic [MESSAGE_BITS-1:0] tx_shift;
        logic                    tx;
        logic                    tx_busy;
    } state_t;
    
    state_t state_d, state_q;

    logic tick;

    baud_gen #(
        .CLK_FREQ           (CLK_FREQ),
        .BAUD_RATE          (BAUD_RATE),
        .FRAC_BITS          (FRAC_BITS)
    ) baud_gen_inst (
        .clk                (clk),
        .rst                (rst),
        .enable             (state_q.mode != IDLE),
        .tick               (tick),
        .half_offset_tick   ()
    );

    always_comb begin
        state_d = state_q;

        case (state_q.mode)
            IDLE: begin
                if (start) begin
                    state_d.mode     = START_BIT;
                    state_d.tx       = 1'b0;
                    state_d.tx_busy  = 1'b1;
                    state_d.tx_shift = tx_data;
                end
            end
            START_BIT: begin
                if (tick) begin
                    state_d.mode      = DATA_BITS;
                    state_d.bit_index = '0;
                    state_d.tx        = state_q.tx_shift[0];
                    state_d.tx_busy   = 1'b1;
                end
            end
            DATA_BITS: begin
                if (tick) begin
                    if (state_q.bit_index == (MESSAGE_BITS - 1)) begin
                        state_d.mode      = STOP_BIT;
                        state_d.tx        = 1'b1;
                        state_d.tx_busy   = 1'b1;
                    end else begin
                        state_d.mode      = DATA_BITS;
                        state_d.bit_index = state_q.bit_index + 1;
                        state_d.tx        = state_q.tx_shift[state_q.bit_index + 1];
                    end
                end
            end
            STOP_BIT: begin
                if (tick) begin
                    state_d.mode    = IDLE;
                    state_d.tx      = 1'b1;
                    state_d.tx_busy = 1'b0;
                end
            end
        endcase

    end

    always_ff @(posedge clk) begin
        if (rst) begin
            state_q.mode      <= IDLE;
            state_q.bit_index <= '0;
            state_q.tx_shift  <= '0;
            state_q.tx        <= 1'b1;
            state_q.tx_busy   <= 1'b0;
        end else begin
            state_q           <= state_d;
        end
    end

    assign tx      = state_q.tx;
    assign tx_busy = state_q.tx_busy;

endmodule