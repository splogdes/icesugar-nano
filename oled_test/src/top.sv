module top #(
    parameter CLK_FREQ   = 12000000,
    parameter SPI_FREQ   = 3000000,

    parameter DISP_WIDTH  = 160,
    parameter DISP_HEIGHT = 80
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
        logic [7:0]              pixel_x;    // 0..DISP_WIDTH-1
        logic [6:0]              pixel_y;    // 0..DISP_HEIGHT-1
        logic                    pixel_hi;   // 1=high byte, 0=low byte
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
    // Checkerboard Pattern (RGB565)
    // ----------------------------------------------------------------
    // 8x8 checkerboard: alternate green-gradient and red-gradient blocks
    wire [15:0] checker_color = (state_q.pixel_x[3] ^ state_q.pixel_y[3]) ?
        {5'b0, state_q.pixel_x[5:0], 5'b0} :   // green channel from x
        {state_q.pixel_y[4:0], 11'b0};           // red channel from y

    // Last pixel byte: final low byte of bottom-right pixel
    wire pixel_last = (state_q.pixel_x == DISP_WIDTH[7:0] - 1) &&
                      (state_q.pixel_y == DISP_HEIGHT[6:0] - 1) &&
                      !state_q.pixel_hi;

    // ----------------------------------------------------------------
    // Combinational next-state
    // ----------------------------------------------------------------
    always_comb begin
        state_d = state_q;
        state_d.spi_start = 1'b0;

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
                    state_d.mode     = WRITE_CMD;
                    state_d.pixel_x  = '0;
                    state_d.pixel_y  = '0;
                    state_d.pixel_hi = 1'b1;
                end else if (rom_is_delay) begin
                    state_d.rom_addr  = state_q.rom_addr + 1;
                    state_d.mode      = INIT_DELAY;
                    state_d.delay_cnt = '0;
                end else if (spi_ready && !state_q.spi_start) begin
                    state_d.dc        = rom_dc;
                    state_d.spi_tx    = rom_byte;
                    state_d.spi_start = 1'b1;
                    state_d.spi_last  = rom_last;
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
                    state_d.spi_last  = 1'b0;     // keep CS# low for pixel data
                    state_d.mode      = WRITE_PIXELS;
                    state_d.pixel_x   = '0;
                    state_d.pixel_y   = '0;
                    state_d.pixel_hi  = 1'b1;
                end
            end

            WRITE_PIXELS: begin
                if (spi_ready && !state_q.spi_start) begin
                    state_d.spi_start = 1'b1;
                    state_d.dc        = 1'b1;
                    state_d.spi_last  = pixel_last;

                    if (state_q.pixel_hi)
                        state_d.spi_tx = checker_color[15:8];
                    else
                        state_d.spi_tx = checker_color[7:0];

                    // Advance pixel position
                    if (state_q.pixel_hi) begin
                        state_d.pixel_hi = 1'b0;
                    end else begin
                        state_d.pixel_hi = 1'b1;
                        if (state_q.pixel_x == DISP_WIDTH[7:0] - 1) begin
                            state_d.pixel_x = '0;
                            state_d.pixel_y = state_q.pixel_y + 1;
                        end else begin
                            state_d.pixel_x = state_q.pixel_x + 1;
                        end
                    end

                    if (pixel_last)
                        state_d.mode = FRAME_DONE;
                end
            end

            FRAME_DONE: begin
                // Static pattern — stay here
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
