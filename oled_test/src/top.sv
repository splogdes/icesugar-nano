module top #(
    parameter CLK_FREQ   = 36000000,
    parameter SPI_FREQ   = 12000000,

    parameter DISP_WIDTH  = 128,
    parameter DISP_HEIGHT = 160,
    parameter COL_OFFSET  = 0, 
    parameter ROW_OFFSET  = 0  
)(
    input  logic clk,

    output logic oled_din,   // SDA  (MOSI)
    output logic oled_clk,   // SCL  (SCLK)
    output logic oled_cs_n,  // CSX  (active low)
    output logic oled_dc,    // D/CX (0=command, 1=data)
    output logic oled_rst,   // RESX (active low)

    output logic led
);
    // ----------------------------------------------------------------
    // Timing
    // ----------------------------------------------------------------
    localparam DELAY_BITS  = 21;
    localparam DELAY_COUNT = CLK_FREQ / 7;  // ~150ms

    localparam PIXEL_BYTES = DISP_WIDTH * DISP_HEIGHT * 2;

    // ----------------------------------------------------------------
    // State machine
    // ----------------------------------------------------------------
    typedef enum logic [2:0] {
        RESET_LOW,
        RESET_HIGH,
        INIT,
        INIT_DELAY,
        WRITE_CMD,
        WRITE_PIXELS,
        FRAME_DONE
    } mode_t;

    typedef struct packed {
        mode_t                   mode;
        logic [6:0]              rom_addr;
        logic [DELAY_BITS-1:0]   delay_cnt;
        logic [16:0]             pixel_cnt;
        logic [31:0]             frame;
        logic                    dc;
        logic                    rst;
        logic [7:0]              spi_tx;
        logic                    spi_start;
        logic                    spi_last;
    } state_t;

    state_t state_d, state_q;

    // ----------------------------------------------------------------
    // Init ROM
    // ----------------------------------------------------------------
    logic [9:0] rom_data;
    st7735s_init_rom rom (
        .address(state_q.rom_addr),
        .data(rom_data)
    );

    wire rom_is_end   = (rom_data == 10'h000);
    wire rom_is_delay = (rom_data == 10'h001);
    wire rom_dc       = rom_data[8];
    wire rom_last     = rom_data[9];
    wire [7:0] rom_byte = rom_data[7:0];

    // ----------------------------------------------------------------
    // SPI master
    // ----------------------------------------------------------------
    logic spi_ready;
    spi_master #(
        .CLK_FREQ  (CLK_FREQ),
        .SPI_FREQ  (SPI_FREQ),
        .CPOL      (0),
        .CPHA      (0)
    ) spi_inst (
        .clk     (clk),
        .rst     (1'b0),
        .start   (state_q.spi_start),
        .last    (state_q.spi_last),
        .tx_data (state_q.spi_tx),
        .tx_ready(spi_ready),
        .rx_data (),
        .rx_valid(),
        .sclk    (oled_clk),
        .mosi    (oled_din),
        .miso    (1'b0),
        .cs_n    (oled_cs_n)
    );

    // ----------------------------------------------------------------
    // Color Cycling Logic (RGB565)
    // ----------------------------------------------------------------
    logic [15:0] active_color;
    logic [1:0]  color_idx;
    
    // Use bits [5:4] of the frame counter to hold each color for 16 frames
    assign color_idx = state_q.frame[5:4];

    always_comb begin
        case(color_idx)
            2'd0: active_color = 16'hF800; // Red
            2'd1: active_color = 16'h07E0; // Green
            2'd2: active_color = 16'h001F; // Blue
            2'd3: active_color = 16'hF800; // Red (wraparound safe state)
            default: active_color = 16'h0000;
        endcase
    end

    // ----------------------------------------------------------------
    // Combinational next-state
    // ----------------------------------------------------------------
    always_comb begin
        state_d = state_q;
        state_d.spi_start = 1'b0; // Default to 0 so we only pulse it for 1 cycle

        case (state_q.mode)

            RESET_LOW: begin
                state_d.rst = 1'b0;
                state_d.delay_cnt = state_q.delay_cnt + 1;
                if (state_q.delay_cnt == DELAY_COUNT[DELAY_BITS-1:0]) begin
                    state_d.mode      = RESET_HIGH;
                    state_d.delay_cnt = '0;
                end
            end

            RESET_HIGH: begin
                state_d.rst = 1'b1;
                state_d.delay_cnt = state_q.delay_cnt + 1;
                if (state_q.delay_cnt == DELAY_COUNT[DELAY_BITS-1:0]) begin
                    state_d.mode      = INIT;
                    state_d.delay_cnt = '0;
                    state_d.rom_addr  = 7'd0;
                end
            end

            INIT: begin
                if (rom_is_end) begin
                    state_d.mode      = WRITE_CMD;
                    state_d.pixel_cnt = '0;
                end else if (rom_is_delay) begin
                    state_d.rom_addr  = state_q.rom_addr + 1;
                    state_d.mode      = INIT_DELAY;
                    state_d.delay_cnt = '0;
                end else if (spi_ready && !state_q.spi_start) begin
                    state_d.dc        = rom_dc;
                    state_d.spi_tx    = rom_byte;
                    state_d.spi_start = 1'b1;
                    state_d.spi_last  = 1'b1;
                    state_d.rom_addr  = state_q.rom_addr + 1;
                end
            end

            INIT_DELAY: begin
                state_d.delay_cnt = state_q.delay_cnt + 1;
                if (state_q.delay_cnt == DELAY_COUNT[DELAY_BITS-1:0]) begin
                    state_d.mode      = INIT;
                    state_d.delay_cnt = '0;
                end
            end

            WRITE_CMD: begin
                if (spi_ready && !state_q.spi_start) begin
                    state_d.dc        = 1'b0;     // command
                    state_d.spi_tx    = 8'h2C;    // RAMWR
                    state_d.spi_start = 1'b1;
                    state_d.spi_last  = 1'b1;     // release CS#
                    state_d.mode      = WRITE_PIXELS;
                    state_d.pixel_cnt = '0;
                end
            end

            WRITE_PIXELS: begin
                if (spi_ready && !state_q.spi_start) begin
                    state_d.spi_start = 1'b1;
                    state_d.dc        = 1'b1;     // data
                    state_d.spi_last  = 1'b1;     

                    // Push the High Byte then Low Byte based on active_color
                    if (state_q.pixel_cnt[0] == 1'b0)
                        state_d.spi_tx = active_color[15:8]; 
                    else
                        state_d.spi_tx = active_color[7:0];  

                    state_d.pixel_cnt = state_q.pixel_cnt + 1;

                    if (state_q.pixel_cnt == PIXEL_BYTES[16:0] - 1) begin
                        state_d.mode = FRAME_DONE;
                    end
                end
            end

            FRAME_DONE: begin
                state_d.frame = state_q.frame + 1;
                // BUGFIX: Loop back to WRITE_CMD (RAMWR) to avoid re-initializing
                state_d.mode  = WRITE_CMD; 
            end
        endcase
    end

    // ----------------------------------------------------------------
    // Sequential
    // ----------------------------------------------------------------
    always_ff @(posedge clk) begin
        state_q <= state_d;
    end

    assign oled_dc  = state_q.dc;
    assign oled_rst = state_q.rst;
    assign led      = (state_q.mode == WRITE_PIXELS);

endmodule