module baud_gen #(
    parameter CLK_FREQ  = 12000000,
    parameter BAUD_RATE = 115200,
    parameter FRAC_BITS = 4
) (
    input  logic clk,
    input  logic rst,
    input  logic enable,
    output logic tick,
    output logic half_offset_tick
);

    localparam longint INC_VALUE       = (BAUD_RATE << FRAC_BITS);
    localparam longint WRAP_VALUE      = CLK_FREQ << (FRAC_BITS - 1);
    localparam int     ACC_WIDTH       = $clog2(WRAP_VALUE) + 1;

    localparam logic [ACC_WIDTH-1:0] THRESHOLD = ACC_WIDTH'(WRAP_VALUE - INC_VALUE);
    localparam logic [ACC_WIDTH-1:0] INC       = ACC_WIDTH'(INC_VALUE);

    logic [ACC_WIDTH - 1:0] accumulator_d, accumulator_q;
    logic overhalf_tick_d, overhalf_tick_q;

    always_comb begin
        tick             = 1'b0;
        half_offset_tick = 1'b0;
        overhalf_tick_d  = overhalf_tick_q;


        if (accumulator_q >= THRESHOLD) begin
            accumulator_d   = accumulator_q - THRESHOLD;
            overhalf_tick_d = ~overhalf_tick_q;

            if (overhalf_tick_q) begin
                tick = 1'b1;
            end else begin
                half_offset_tick = 1'b1;
            end

        end else begin
            accumulator_d = accumulator_q + INC;
        end

    end

    always_ff @(posedge clk) begin
        if (rst) begin
            accumulator_q   <= '0;
            overhalf_tick_q <= '0;
        end else if (enable) begin
            accumulator_q   <= accumulator_d;
            overhalf_tick_q <= overhalf_tick_d;
        end else begin
            accumulator_q   <= '0;
            overhalf_tick_q <= '0;
        end
    end

endmodule
