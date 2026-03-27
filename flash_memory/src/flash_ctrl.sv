module flash_ctrl #(
    parameter CLK_FREQ = 12000000,
    parameter SPI_FREQ = 1000000,
    parameter CPOL     = 0,
    parameter CPHA     = 0
)(
    input  logic clk,
    input  logic rst,
    
    input  logic read_req,
    input  logic write_req,
    input  logic sector_erase_req,
    input  logic block_erase_req,
    input  logic chip_erase_req,

    input  logic [23:0] address,

    input  logic [7:0]  write_data,
    input  logic        write_valid,
    output logic        write_ready,

    output logic [7:0]  read_data,
    output logic        read_valid,

    input  logic [8:0]  length,

    output logic        busy,\
    output logic        done,
    output logic        error,

    output logic        sclk,
    output logic        mosi,
    input  logic        miso,
    output logic        cs_n
);

endmodule