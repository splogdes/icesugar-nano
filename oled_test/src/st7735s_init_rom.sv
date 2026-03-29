// ST7735S initialization ROM for 4-wire SPI
//
// 10-bit entries: {LAST, DC, data[7:0]}
//   DC=0: command byte
//   DC=1: data/parameter byte
//   LAST=1: deassert CS# after this byte (end of SPI transaction)
//   LAST=0: keep CS# low, more bytes follow
//
// Pseudo-commands (top bits all zero, data[7:0] encodes type):
//   10'h000: end of program
//   10'h001: delay ~150ms (used after SWRESET / SLPOUT)
//
// Target: ST7735S, 128x160, RGB565, 4-wire SPI
//
// If your display is 128x128, change RASET end address from 9Fh to 7Fh
// and you may need column/row offsets (commonly col+2, row+1 or row+3).
// See comments at CASET/RASET entries below.

module st7735s_init_rom (
    input  logic [6:0] address,
    output logic [9:0] data
);

    always_comb begin
        case (address)
            // ---- Hardware reset handled externally by state machine ----

            // SWRESET (01h) — Software reset
            0:  data = {1'b1, 1'b0, 8'h01};  // cmd 01h, LAST=1
            1:  data = 10'h001;               // pseudo: delay ~150ms

            // SLPOUT (11h) — Sleep out
            2:  data = {1'b1, 1'b0, 8'h11};  // cmd 11h, LAST=1
            3:  data = 10'h001;               // pseudo: delay ~150ms

            // FRMCTR1 (B1h) — Frame rate control (normal mode)
            //   RTNA=01h, FPA=2Ch, BPA=2Dh
            4:  data = {1'b0, 1'b0, 8'hB1};
            5:  data = {1'b0, 1'b1, 8'h01};
            6:  data = {1'b0, 1'b1, 8'h2C};
            7:  data = {1'b1, 1'b1, 8'h2D};

            // FRMCTR2 (B2h) — Frame rate control (idle mode)
            8:  data = {1'b0, 1'b0, 8'hB2};
            9:  data = {1'b0, 1'b1, 8'h01};
            10: data = {1'b0, 1'b1, 8'h2C};
            11: data = {1'b1, 1'b1, 8'h2D};

            // FRMCTR3 (B3h) — Frame rate control (partial mode)
            12: data = {1'b0, 1'b0, 8'hB3};
            13: data = {1'b0, 1'b1, 8'h01};
            14: data = {1'b0, 1'b1, 8'h2C};
            15: data = {1'b0, 1'b1, 8'h2D};
            16: data = {1'b0, 1'b1, 8'h01};
            17: data = {1'b0, 1'b1, 8'h2C};
            18: data = {1'b1, 1'b1, 8'h2D};

            // INVCTR (B4h) — Display inversion control
            19: data = {1'b0, 1'b0, 8'hB4};
            20: data = {1'b1, 1'b1, 8'h07};

            // PWCTR1 (C0h) — Power control 1
            21: data = {1'b0, 1'b0, 8'hC0};
            22: data = {1'b0, 1'b1, 8'hA2};
            23: data = {1'b0, 1'b1, 8'h02};
            24: data = {1'b1, 1'b1, 8'h84};

            // PWCTR2 (C1h) — Power control 2
            25: data = {1'b0, 1'b0, 8'hC1};
            26: data = {1'b1, 1'b1, 8'hC5};

            // PWCTR3 (C2h) — Power control 3 (normal mode)
            27: data = {1'b0, 1'b0, 8'hC2};
            28: data = {1'b0, 1'b1, 8'h0A};
            29: data = {1'b1, 1'b1, 8'h00};

            // PWCTR4 (C3h) — Power control 4 (idle mode)
            30: data = {1'b0, 1'b0, 8'hC3};
            31: data = {1'b0, 1'b1, 8'h8A};
            32: data = {1'b1, 1'b1, 8'h2A};

            // PWCTR5 (C4h) — Power control 5 (partial mode)
            33: data = {1'b0, 1'b0, 8'hC4};
            34: data = {1'b0, 1'b1, 8'h8A};
            35: data = {1'b1, 1'b1, 8'hEE};

            // VMCTR1 (C5h) — VCOM control 1
            36: data = {1'b0, 1'b0, 8'hC5};
            37: data = {1'b1, 1'b1, 8'h0E};

            // INVOFF (20h) — Display inversion off
            38: data = {1'b1, 1'b0, 8'h20};

            // MADCTL (36h) — Memory data access control
            //   0x00 = Normal (top-left origin, RGB order)
            //   0xC0 = MY|MX (bottom-right origin, useful for some 128x128 modules)
            //   0xC8 = MY|MX|BGR (if colours look wrong, try toggling bit 3)
            39: data = {1'b0, 1'b0, 8'h36};
            40: data = {1'b1, 1'b1, 8'h00};

            // COLMOD (3Ah) — Interface pixel format
            //   05h = 16-bit/pixel (RGB565)
            41: data = {1'b0, 1'b0, 8'h3A};
            42: data = {1'b1, 1'b1, 8'h05};

            // CASET (2Ah) — Column address set
            //   For 128x160 native: XS=0x0000, XE=0x007F (0..127)
            //   For 128x128 with offset 2: XS=0x0002, XE=0x0081
            43: data = {1'b0, 1'b0, 8'h2A};
            44: data = {1'b0, 1'b1, 8'h00};  // XS[15:8]
            45: data = {1'b0, 1'b1, 8'h00};  // XS[7:0]  — change to 02h for 128x128 w/ offset
            46: data = {1'b0, 1'b1, 8'h00};  // XE[15:8]
            47: data = {1'b1, 1'b1, 8'h7F};  // XE[7:0]  — change to 81h for 128x128 w/ offset

            // RASET (2Bh) — Row address set
            //   For 128x160 native: YS=0x0000, YE=0x009F (0..159)
            //   For 128x128 with offset 1: YS=0x0001, YE=0x0080
            //   For 128x128 with offset 3: YS=0x0003, YE=0x0082
            48: data = {1'b0, 1'b0, 8'h2B};
            49: data = {1'b0, 1'b1, 8'h00};  // YS[15:8]
            50: data = {1'b0, 1'b1, 8'h00};  // YS[7:0]  — change for 128x128 w/ offset
            51: data = {1'b0, 1'b1, 8'h00};  // YE[15:8]
            52: data = {1'b1, 1'b1, 8'h9F};  // YE[7:0]  — change to 80h/82h for 128x128

            // GMCTRP1 (E0h) — Positive gamma correction (16 params)
            53: data = {1'b0, 1'b0, 8'hE0};
            54: data = {1'b0, 1'b1, 8'h02};
            55: data = {1'b0, 1'b1, 8'h1C};
            56: data = {1'b0, 1'b1, 8'h07};
            57: data = {1'b0, 1'b1, 8'h12};
            58: data = {1'b0, 1'b1, 8'h37};
            59: data = {1'b0, 1'b1, 8'h32};
            60: data = {1'b0, 1'b1, 8'h29};
            61: data = {1'b0, 1'b1, 8'h2D};
            62: data = {1'b0, 1'b1, 8'h29};
            63: data = {1'b0, 1'b1, 8'h25};
            64: data = {1'b0, 1'b1, 8'h2B};
            65: data = {1'b0, 1'b1, 8'h39};
            66: data = {1'b0, 1'b1, 8'h00};
            67: data = {1'b0, 1'b1, 8'h01};
            68: data = {1'b0, 1'b1, 8'h03};
            69: data = {1'b1, 1'b1, 8'h10};

            // GMCTRN1 (E1h) — Negative gamma correction (16 params)
            70: data = {1'b0, 1'b0, 8'hE1};
            71: data = {1'b0, 1'b1, 8'h03};
            72: data = {1'b0, 1'b1, 8'h1D};
            73: data = {1'b0, 1'b1, 8'h07};
            74: data = {1'b0, 1'b1, 8'h06};
            75: data = {1'b0, 1'b1, 8'h2E};
            76: data = {1'b0, 1'b1, 8'h2C};
            77: data = {1'b0, 1'b1, 8'h29};
            78: data = {1'b0, 1'b1, 8'h2D};
            79: data = {1'b0, 1'b1, 8'h2E};
            80: data = {1'b0, 1'b1, 8'h2E};
            81: data = {1'b0, 1'b1, 8'h37};
            82: data = {1'b0, 1'b1, 8'h3F};
            83: data = {1'b0, 1'b1, 8'h00};
            84: data = {1'b0, 1'b1, 8'h00};
            85: data = {1'b0, 1'b1, 8'h02};
            86: data = {1'b1, 1'b1, 8'h10};

            // NORON (13h) — Normal display mode on
            87: data = {1'b1, 1'b0, 8'h13};

            // DISPON (29h) — Display on
            88: data = {1'b1, 1'b0, 8'h29};

            default: data = 10'h000;  // End of program
        endcase
    end

endmodule