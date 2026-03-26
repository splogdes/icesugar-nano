module clk_div #(
    parameter CLK_FREQ = 12000000,
    parameter SPI_FREQ = 1000000,
    parameter CPOL     = 0,
    parameter CPHA     = 0
)(
    input  logic clk,
    input  logic rst,
    input  logic enable,
    output logic sclk,
    output logic miso_trigger,
    output logic mosi_trigger
);
    
    localparam DIVISOR = CLK_FREQ / (2 * SPI_FREQ);
    localparam COUNT_BITS = $clog2(DIVISOR) + 1;

    typedef struct packed {
        logic [COUNT_BITS-1:0]  count;
        logic                   sclk;
        logic                   miso_trigger;
        logic                   mosi_trigger;
    } state_t;

    state_t state_d, state_q;

    always_comb begin

        state_d = state_q;

        state_d.miso_trigger = 1'b0;
        state_d.mosi_trigger = 1'b0;

        if (state_q.count == DIVISOR - 1) begin
            state_d.count = 0;
            state_d.sclk  = ~state_q.sclk;

            if (state_q.sclk == (CPOL ^ CPHA)) begin
                state_d.miso_trigger = 1'b1;
            end else begin
                state_d.mosi_trigger = 1'b1;
            end

        end else begin
            state_d.count = state_q.count + 1;
        end

    end

    always_ff @(posedge clk) begin
        if (rst) begin
            state_q.count        <= 0;
            state_q.sclk         <= CPOL;
            state_q.miso_trigger <= 1'b0;
            state_q.mosi_trigger <= 1'b0;
        end else if (enable) begin
            state_q              <= state_d;
        end else begin
            state_q.count        <= 0;
            state_q.sclk         <= CPOL;
            state_q.miso_trigger <= 1'b0;
            state_q.mosi_trigger <= 1'b0;
        end
    end

    assign sclk         = state_q.sclk;
    assign miso_trigger = state_q.miso_trigger;
    assign mosi_trigger = state_q.mosi_trigger;

endmodule