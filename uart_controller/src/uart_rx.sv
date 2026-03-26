module uart_rx #(
    parameter CLK_FREQ     = 12000000,
    parameter BAUD_RATE    = 115200,
    parameter FRAC_BITS    = 4,
    parameter MESSAGE_BITS = 8
)(
    input  logic                    clk,
    input  logic                    rst,
    input  logic                    rx,
    output logic [MESSAGE_BITS-1:0] rx_data,
    output logic                    rx_valid,
    output logic                    rx_err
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
        logic [MESSAGE_BITS-1:0] rx_shift;
        logic                    rx_valid;
        logic                    rx_err;

        logic                    rx_metastable;
        logic                    rx_sync;
    } state_t;

    state_t state_d, state_q;

    logic   half_offset_tick;

    baud_gen #(
        .CLK_FREQ           (CLK_FREQ),
        .BAUD_RATE          (BAUD_RATE),
        .FRAC_BITS          (FRAC_BITS)
    ) baud_gen_inst (
        .clk                (clk),
        .rst                (rst),
        .enable             (state_q.mode != IDLE),
        .tick               (),
        .half_offset_tick   (half_offset_tick)
    );

    always_comb begin
        state_d = state_q;

        state_d.rx_valid = 1'b0;
        state_d.rx_err   = 1'b0;

        state_d.rx_metastable = rx;
        state_d.rx_sync       = state_q.rx_metastable;

        case (state_q.mode)
            IDLE: begin
                if (state_q.rx_sync == 1'b0) begin
                    state_d.mode = START_BIT;
                end
            end
            START_BIT: begin
                if (half_offset_tick) begin
                    if (state_q.rx_sync == 1'b0) begin
                        state_d.mode      = DATA_BITS;
                        state_d.bit_index = '0;
                    end else begin
                        state_d.mode      = IDLE;
                    end
                end
            end
            DATA_BITS: begin
                if (half_offset_tick) begin
                    state_d.rx_shift = {state_q.rx_sync, state_q.rx_shift[MESSAGE_BITS-1:1]};
                    if (state_q.bit_index == (MESSAGE_BITS - 1)) begin
                        state_d.mode      = STOP_BIT;
                    end else begin
                        state_d.bit_index = state_q.bit_index + 1;
                    end
                end
            end
            STOP_BIT: begin
                if (half_offset_tick) begin
                    if (state_q.rx_sync == 1'b1) begin
                        state_d.rx_valid = 1'b1;
                    end else begin
                        state_d.rx_err   = 1'b1;
                    end
                    state_d.mode = IDLE;
                end
            end            
        endcase
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            state_q.mode            <= IDLE;
            state_q.bit_index       <= '0;
            state_q.rx_shift        <= '0;
            state_q.rx_valid        <= 1'b0;
            state_q.rx_err          <= 1'b0;
            state_q.rx_metastable   <= 1'b1;
            state_q.rx_sync         <= 1'b1;
        end else begin
            state_q                 <= state_d;
        end
    end

    assign rx_data  = state_q.rx_shift;
    assign rx_valid = state_q.rx_valid;
    assign rx_err   = state_q.rx_err;

endmodule