module spi_master #(
    parameter CLK_FREQ     = 12000000,
    parameter SPI_FREQ     = 1000000,
    parameter DATA_WIDTH   = 8,
    parameter CPOL         = 0,
    parameter CPHA         = 0
)(
    input  logic                    clk,
    input  logic                    rst,

    // Control signals
    input  logic                    start,
    input  logic                    last,
    input  logic [DATA_WIDTH-1:0]   tx_data,
    output logic                    tx_ready,
    output logic [DATA_WIDTH-1:0]   rx_data,
    output logic                    rx_valid,

    // SPI signals
    output logic                    sclk,
    output logic                    mosi,
    input  logic                    miso,
    output logic                    cs_n
);

    localparam COUNT_BITS = $clog2(DATA_WIDTH) + 1;

    typedef enum logic [1:0] {
        IDLE,
        START,
        TRANSFER,
        STOP
    } mode_t;

    typedef struct packed {
        mode_t                   mode;
        logic [COUNT_BITS-1:0]   bit_index;
        
        logic [DATA_WIDTH-1:0]   tx_shift;
        logic                    tx_ready;
        logic [DATA_WIDTH-1:0]   rx_shift;
        logic                    rx_valid;

        logic                    last;

        logic                    miso_metastable;
        logic                    miso_sync;
        
        logic                    mosi;

        logic                    cs;
    } state_t;

    state_t state_d, state_q;

    logic   miso_trigger, mosi_trigger;

    clk_div #(
        .CLK_FREQ       (CLK_FREQ),
        .SPI_FREQ       (SPI_FREQ),
        .CPOL           (CPOL),
        .CPHA           (CPHA)
    ) clk_div_inst (
        .clk            (clk),
        .rst            (rst),
        .enable         (state_q.cs),
        .sclk           (sclk),
        .miso_trigger   (miso_trigger),
        .mosi_trigger   (mosi_trigger)
    );

    always_comb begin
        state_d = state_q;

        state_d.rx_valid = 1'b0;

        state_d.miso_metastable = miso;
        state_d.miso_sync       = state_q.miso_metastable;

        case (state_q.mode)
            IDLE: begin
                state_d.tx_ready = 1'b1;
                if (start) begin
                    state_d.mode     = START;
                    state_d.tx_shift = tx_data;
                    state_d.last     = last;
                    state_d.tx_ready = 1'b0;
                end
            end
            START: begin
                state_d.mode      = TRANSFER;
                state_d.cs        = 1'b1;
                state_d.bit_index = DATA_WIDTH;
                state_d.mosi      = state_q.tx_shift[DATA_WIDTH-1];
                if (CPHA == 0) begin
                    state_d.tx_shift = {state_q.tx_shift[DATA_WIDTH-2:0], 1'b0};
                end
            end
            TRANSFER: begin
                if (miso_trigger) begin
                    state_d.rx_shift  = {state_q.rx_shift[DATA_WIDTH-2:0], state_q.miso_sync};
                    state_d.bit_index = state_q.bit_index - 1;

                    if (state_q.bit_index == 1) begin
                        state_d.mode = STOP;
                        if (!state_q.last) begin
                            state_d.tx_ready = 1'b1;
                        end
                    end
                end

                if (mosi_trigger) begin
                    state_d.tx_shift = {state_q.tx_shift[DATA_WIDTH-2:0], 1'b0};
                    state_d.mosi     = state_q.tx_shift[DATA_WIDTH-1];
                end
            end
            STOP: begin
                if (state_q.last) begin
                    if (mosi_trigger || (CPHA == 1)) begin
                        state_d.cs       = 1'b0;
                        state_d.mode     = IDLE;
                        state_d.rx_valid = 1'b1;
                        state_d.mosi     = 0;
                        state_d.tx_ready = 1'b1;
                    end
                end else begin
                    // Keep CS# low, wait for start with next byte
                    state_d.tx_ready = 1'b1;
                    if (start) begin
                        state_d.mode     = START;
                        state_d.tx_shift = tx_data;
                        state_d.last     = last;
                        state_d.rx_valid = 1'b1;
                        state_d.tx_ready = 1'b0;
                    end
                end
            end
        endcase
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            state_q.mode            <= IDLE;
            state_q.bit_index       <= 0;
            state_q.tx_shift        <= 0;
            state_q.tx_ready        <= 1'b1;
            state_q.rx_shift        <= 0;
            state_q.miso_metastable <= 0;
            state_q.miso_sync       <= 0;
            state_q.mosi            <= 0;
            state_q.cs              <= 1'b0;
        end else begin
            state_q                 <= state_d;
        end
    end

    assign mosi     = state_q.mosi;
    assign cs_n     = ~state_q.cs;
    assign rx_data  = state_q.rx_shift;
    assign rx_valid = state_q.rx_valid;
    assign tx_ready = state_q.tx_ready;

endmodule