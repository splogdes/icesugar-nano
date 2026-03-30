module top #(
    parameter CLK_FREQ    = 12000000,
    parameter SPI_FREQ    = 3000000,
    parameter BAUD_RATE   = 460800,

    parameter DISP_WIDTH  = 160,
    parameter DISP_HEIGHT = 80,
    parameter CHAR_W      = 8,
    parameter CHAR_H      = 8,
    parameter TEXT_COLS    = DISP_WIDTH  / CHAR_W,   // 20
    parameter TEXT_ROWS    = DISP_HEIGHT / CHAR_H    // 10
)(
    input  logic clk,
    input  logic rx,

    output logic oled_din,
    output logic oled_clk,
    output logic oled_cs_n,
    output logic oled_dc,
    output logic oled_rst,

    output logic led
);
    // ----------------------------------------------------------------
    // Timing
    // ----------------------------------------------------------------
    localparam DELAY_BITS  = 21;
    localparam DELAY_COUNT = CLK_FREQ / 7;

    // Colors (RGB565)
    localparam FG_COLOR = 16'hFFFF;   // white
    localparam BG_COLOR = 16'h0000;   // black

    // ----------------------------------------------------------------
    // State machine
    // ----------------------------------------------------------------
    typedef enum logic [3:0] {
        RESET_LOW,
        RESET_HIGH,
        INIT,
        INIT_DELAY,
        SET_WINDOW_FULL,
        CLEAR_PIXELS,
        IDLE,
        SET_WINDOW,
        CHAR_PIXELS,
        ADVANCE_CURSOR
    } mode_t;

    typedef struct packed {
        mode_t                   mode;
        logic [6:0]              rom_addr;
        logic [DELAY_BITS-1:0]   delay_cnt;
        // Pixel counters (reused for clear + char rendering)
        logic [7:0]              pixel_x;
        logic [6:0]              pixel_y;
        logic                    pixel_hi;
        // Text cursor
        logic [4:0]              cursor_col;
        logic [3:0]              cursor_row;
        // Current character being rendered
        logic [6:0]              char_code;
        logic                    no_advance;  // skip cursor advance (backspace)
        // Window-setup byte counter (0..10)
        logic [3:0]              win_cnt;
        // SPI
        logic                    dc;
        logic                    rst;
        logic [7:0]              spi_tx;
        logic                    spi_start;
        logic                    spi_last;
    } state_t;

    state_t state_d, state_q;

    // ----------------------------------------------------------------
    // UART RX
    // ----------------------------------------------------------------
    logic [7:0] uart_data;
    logic       uart_valid;

    uart_rx #(
        .CLK_FREQ    (CLK_FREQ),
        .BAUD_RATE   (BAUD_RATE)
    ) uart_rx_inst (
        .clk         (clk),
        .rst         (1'b0),
        .rx          (rx),
        .rx_data     (uart_data),
        .rx_valid    (uart_valid),
        .rx_err      ()
    );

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
    // Font ROM
    // ----------------------------------------------------------------
    logic [7:0] font_row;
    font_rom font (
        .char_code(state_q.char_code),
        .row(state_q.pixel_y[2:0]),
        .pixels(font_row)
    );

    // Current pixel foreground/background from font bitmap
    wire font_pixel = font_row[3'd7 - state_q.pixel_x[2:0]];
    wire [15:0] pixel_color = font_pixel ? FG_COLOR : BG_COLOR;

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
    // Window-setup address calculation
    // ----------------------------------------------------------------
    // With MADCTL=0x78: CASET→X (width, offset +1), RASET→Y (height, offset +26)
    wire [7:0] win_col_start = {state_q.cursor_col, 3'b0} + 8'd1;
    wire [7:0] win_col_end   = win_col_start + 8'd7;
    wire [7:0] win_row_start = {1'b0, state_q.cursor_row, 3'b0} + 8'd26;
    wire [7:0] win_row_end   = win_row_start + 8'd7;

    // 11-byte window-setup sequence: CASET(5) + RASET(5) + RAMWR(1)
    logic [7:0] win_byte;
    logic       win_dc;
    logic       win_last;

    always_comb begin
        case (state_q.win_cnt)
            4'd0:  begin win_byte = 8'h2A; win_dc = 1'b0; win_last = 1'b0; end // CASET cmd
            4'd1:  begin win_byte = 8'h00; win_dc = 1'b1; win_last = 1'b0; end
            4'd2:  begin win_byte = win_col_start; win_dc = 1'b1; win_last = 1'b0; end
            4'd3:  begin win_byte = 8'h00; win_dc = 1'b1; win_last = 1'b0; end
            4'd4:  begin win_byte = win_col_end;   win_dc = 1'b1; win_last = 1'b1; end // end CASET
            4'd5:  begin win_byte = 8'h2B; win_dc = 1'b0; win_last = 1'b0; end // RASET cmd
            4'd6:  begin win_byte = 8'h00; win_dc = 1'b1; win_last = 1'b0; end
            4'd7:  begin win_byte = win_row_start; win_dc = 1'b1; win_last = 1'b0; end
            4'd8:  begin win_byte = 8'h00; win_dc = 1'b1; win_last = 1'b0; end
            4'd9:  begin win_byte = win_row_end;   win_dc = 1'b1; win_last = 1'b1; end // end RASET
            4'd10: begin win_byte = 8'h2C; win_dc = 1'b0; win_last = 1'b0; end // RAMWR
            default: begin win_byte = 8'h00; win_dc = 1'b0; win_last = 1'b0; end
        endcase
    end

    
    // ----------------------------------------------------------------
    // Full-screen window-setup sequence (used for clear)
    // ----------------------------------------------------------------

    localparam [7:0] FULL_COL_START = 8'd1;
    localparam [7:0] FULL_COL_END   = 8'd160; // 1 + 160 - 1
    localparam [7:0] FULL_ROW_START = 8'd26;
    localparam [7:0] FULL_ROW_END   = 8'd105; // 26 + 80 - 1

    logic [7:0] full_win_byte;
    logic       full_win_dc;
    logic       full_win_last;

    always_comb begin
        case (state_q.win_cnt)
            // --- Column Address Set (CASET) ---
            4'd0:  begin full_win_byte = 8'h2A; full_win_dc = 1'b0; full_win_last = 1'b0; end
            4'd1:  begin full_win_byte = 8'h00; full_win_dc = 1'b1; full_win_last = 1'b0; end // Start High
            4'd2:  begin full_win_byte = FULL_COL_START; full_win_dc = 1'b1; full_win_last = 1'b0; end // Start Low
            4'd3:  begin full_win_byte = 8'h00; full_win_dc = 1'b1; full_win_last = 1'b0; end // End High
            4'd4:  begin full_win_byte = FULL_COL_END;   full_win_dc = 1'b1; full_win_last = 1'b1; end // End Low
            
            // --- Row Address Set (RASET) ---
            4'd5:  begin full_win_byte = 8'h2B; full_win_dc = 1'b0; full_win_last = 1'b0; end
            4'd6:  begin full_win_byte = 8'h00; full_win_dc = 1'b1; full_win_last = 1'b0; end // Start High
            4'd7:  begin full_win_byte = FULL_ROW_START; full_win_dc = 1'b1; full_win_last = 1'b0; end // Start Low
            4'd8:  begin full_win_byte = 8'h00; full_win_dc = 1'b1; full_win_last = 1'b0; end // End High
            4'd9:  begin full_win_byte = FULL_ROW_END;   full_win_dc = 1'b1; full_win_last = 1'b1; end // End Low
            
            // --- Memory Write (RAMWR) ---
            4'd10: begin full_win_byte = 8'h2C; full_win_dc = 1'b0; full_win_last = 1'b0; end
            default: begin full_win_byte = 8'h00; full_win_dc = 1'b0; full_win_last = 1'b0; end
        endcase
    end

    // ----------------------------------------------------------------
    // Clear-screen done detection
    // ----------------------------------------------------------------
    wire clear_last = (state_q.pixel_x == DISP_WIDTH[7:0] - 1) &&
                      (state_q.pixel_y == DISP_HEIGHT[6:0] - 1) &&
                      !state_q.pixel_hi;

    // Char-cell done detection (8x8 pixel block)
    wire char_last = (state_q.pixel_x[2:0] == 3'd7) &&
                     (state_q.pixel_y[2:0] == 3'd7) &&
                     !state_q.pixel_hi;

    // ----------------------------------------------------------------
    // Combinational next-state
    // ----------------------------------------------------------------
    always_comb begin
        state_d = state_q;
        state_d.spi_start = 1'b0;

        case (state_q.mode)

            // --- Display init sequence ---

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
                    state_d.mode     = SET_WINDOW_FULL;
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

            // --- Clear screen (black) ---

            SET_WINDOW_FULL: begin
                if (spi_ready && !state_q.spi_start) begin
                    state_d.dc        = full_win_dc;
                    state_d.spi_tx    = full_win_byte; 
                    state_d.spi_start = 1'b1;
                    state_d.spi_last  = full_win_last;

                    if (state_q.win_cnt == 4'd10) begin
                        state_d.mode     = CLEAR_PIXELS; // Move directly to clearing
                        state_d.pixel_x  = '0;
                        state_d.pixel_y  = '0;
                        state_d.pixel_hi = 1'b1;
                        state_d.win_cnt  = '0;
                    end else begin
                        state_d.win_cnt = state_q.win_cnt + 1;
                    end
                end
            end

            CLEAR_PIXELS: begin
                if (spi_ready && !state_q.spi_start) begin
                    state_d.spi_start = 1'b1;
                    state_d.dc        = 1'b1;
                    state_d.spi_tx    = 8'h00;   // black
                    state_d.spi_last  = clear_last;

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

                    if (clear_last) begin
                        state_d.mode       = IDLE;
                        state_d.cursor_col = '0;
                        state_d.cursor_row = '0;
                    end
                end
            end

            // --- Wait for UART character ---

            IDLE: begin
                if (uart_valid) begin
                    if (uart_data == 8'h0A || uart_data == 8'h0D) begin
                        // Newline: advance row, reset column
                        state_d.cursor_col = '0;
                        if (state_q.cursor_row == TEXT_ROWS[3:0] - 1)
                            state_d.cursor_row = '0;
                        else
                            state_d.cursor_row = state_q.cursor_row + 1;
                    end else if (uart_data == 8'h08 || uart_data == 8'h7F) begin
                        // Backspace: move cursor back, overwrite with space
                        if (state_q.cursor_col != 0) begin
                            state_d.cursor_col = state_q.cursor_col - 1;
                        end else begin
                            state_d.cursor_col = TEXT_COLS[4:0] - 1;
                            if (state_q.cursor_row != 0)
                                state_d.cursor_row = state_q.cursor_row - 1;
                            else
                                state_d.cursor_row = TEXT_ROWS[3:0] - 1;
                        end
                        state_d.char_code  = 7'd32;  // space
                        state_d.no_advance = 1'b1;
                        state_d.win_cnt    = '0;
                        state_d.mode       = SET_WINDOW;
                    end else if (uart_data >= 8'h20 && uart_data < 8'h7F) begin
                        // Printable character
                        state_d.char_code  = uart_data[6:0];
                        state_d.no_advance = 1'b0;
                        state_d.win_cnt    = '0;
                        state_d.mode       = SET_WINDOW;
                    end
                end
            end

            // --- Set address window for character cell ---

            SET_WINDOW: begin
                if (spi_ready && !state_q.spi_start) begin
                    state_d.dc        = win_dc;
                    state_d.spi_tx    = win_byte;
                    state_d.spi_start = 1'b1;
                    state_d.spi_last  = win_last;

                    if (state_q.win_cnt == 4'd10) begin
                        // RAMWR sent, now write pixels
                        state_d.mode     = CHAR_PIXELS;
                        state_d.pixel_x  = '0;
                        state_d.pixel_y  = '0;
                        state_d.pixel_hi = 1'b1;
                    end else begin
                        state_d.win_cnt = state_q.win_cnt + 1;
                    end
                end
            end

            // --- Render 8x8 character pixels ---

            CHAR_PIXELS: begin
                if (spi_ready && !state_q.spi_start) begin
                    state_d.spi_start = 1'b1;
                    state_d.dc        = 1'b1;
                    state_d.spi_last  = char_last;

                    if (state_q.pixel_hi)
                        state_d.spi_tx = pixel_color[15:8];
                    else
                        state_d.spi_tx = pixel_color[7:0];

                    if (state_q.pixel_hi) begin
                        state_d.pixel_hi = 1'b0;
                    end else begin
                        state_d.pixel_hi = 1'b1;
                        if (state_q.pixel_x[2:0] == 3'd7) begin
                            state_d.pixel_x = '0;
                            state_d.pixel_y = state_q.pixel_y + 1;
                        end else begin
                            state_d.pixel_x = state_q.pixel_x + 1;
                        end
                    end

                    if (char_last)
                        state_d.mode = state_q.no_advance ? IDLE : ADVANCE_CURSOR;
                end
            end

            // --- Move cursor after character ---

            ADVANCE_CURSOR: begin
                if (state_q.cursor_col == TEXT_COLS[4:0] - 1) begin
                    state_d.cursor_col = '0;
                    if (state_q.cursor_row == TEXT_ROWS[3:0] - 1)
                        state_d.cursor_row = '0;
                    else
                        state_d.cursor_row = state_q.cursor_row + 1;
                end else begin
                    state_d.cursor_col = state_q.cursor_col + 1;
                end
                state_d.mode = IDLE;
            end

            default: begin
                state_d.mode = IDLE;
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
    assign led      = (state_q.mode != IDLE);

endmodule
