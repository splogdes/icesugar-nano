// 8x8 ASCII bitmap font ROM
// Covers printable ASCII 32-126 (95 characters)
// Each character is 8 rows of 8 pixels, MSB = leftmost pixel

module font_rom (
    input  logic [6:0] char_code,
    input  logic [2:0] row,
    output logic [7:0] pixels
);

    logic [7:0] mem [0:759];   // 95 chars * 8 rows

    wire [6:0] idx  = char_code - 7'd32;
    wire       valid = (char_code >= 7'd32) && (char_code < 7'd127);

    assign pixels = valid ? mem[{idx, row}] : 8'h00;

    initial begin
        $readmemh("src/font8x8.hex", mem);
    end

endmodule
