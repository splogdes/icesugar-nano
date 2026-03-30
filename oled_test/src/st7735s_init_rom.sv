// ST7735S initialization ROM for 4-wire SPI (160x80 landscape)
//
// Matches reference: github.com/wuxx/iceZ0mb1e firmware/main/main_st7735.c
//
// 10-bit entries: {LAST, DC, data[7:0]}
//   DC=0: command byte
//   DC=1: data/parameter byte
//   LAST=1: deassert CS# after this byte (end of SPI transaction)
//   LAST=0: keep CS# low, more bytes follow
//
// Pseudo-commands:
//   10'h000: end of program
//   10'h001: delay ~150ms

module st7735s_init_rom (
    input  logic [6:0] address,
    output logic [9:0] data
);

    always_comb begin
        case (address)
            // ---- Hardware reset handled externally by state machine ----

            // SLPOUT (11h) — Sleep out
            0:  data = {1'b1, 1'b0, 8'h11};
            1:  data = 10'h001;               // delay ~150ms

            // FRMCTR1 (B1h) — Frame rate control (normal mode)
            2:  data = {1'b0, 1'b0, 8'hB1};
            3:  data = {1'b0, 1'b1, 8'h05};
            4:  data = {1'b0, 1'b1, 8'h3C};
            5:  data = {1'b1, 1'b1, 8'h3C};

            // FRMCTR2 (B2h) — Frame rate control (idle mode)
            6:  data = {1'b0, 1'b0, 8'hB2};
            7:  data = {1'b0, 1'b1, 8'h05};
            8:  data = {1'b0, 1'b1, 8'h3C};
            9:  data = {1'b1, 1'b1, 8'h3C};

            // FRMCTR3 (B3h) — Frame rate control (partial mode)
            10: data = {1'b0, 1'b0, 8'hB3};
            11: data = {1'b0, 1'b1, 8'h05};
            12: data = {1'b0, 1'b1, 8'h3C};
            13: data = {1'b0, 1'b1, 8'h3C};
            14: data = {1'b0, 1'b1, 8'h05};
            15: data = {1'b0, 1'b1, 8'h3C};
            16: data = {1'b1, 1'b1, 8'h3C};

            // INVCTR (B4h) — Display inversion control
            17: data = {1'b0, 1'b0, 8'hB4};
            18: data = {1'b1, 1'b1, 8'h03};

            // PWCTR1 (C0h) — Power control 1
            19: data = {1'b0, 1'b0, 8'hC0};
            20: data = {1'b0, 1'b1, 8'hAB};
            21: data = {1'b0, 1'b1, 8'h0B};
            22: data = {1'b1, 1'b1, 8'h04};

            // PWCTR2 (C1h) — Power control 2
            23: data = {1'b0, 1'b0, 8'hC1};
            24: data = {1'b1, 1'b1, 8'hC5};

            // PWCTR3 (C2h) — Power control 3 (normal mode)
            25: data = {1'b0, 1'b0, 8'hC2};
            26: data = {1'b0, 1'b1, 8'h0D};
            27: data = {1'b1, 1'b1, 8'h00};

            // PWCTR4 (C3h) — Power control 4 (idle mode)
            28: data = {1'b0, 1'b0, 8'hC3};
            29: data = {1'b0, 1'b1, 8'h8D};
            30: data = {1'b1, 1'b1, 8'h6A};

            // PWCTR5 (C4h) — Power control 5 (partial mode)
            31: data = {1'b0, 1'b0, 8'hC4};
            32: data = {1'b0, 1'b1, 8'h8D};
            33: data = {1'b1, 1'b1, 8'hEE};

            // VMCTR1 (C5h) — VCOM control 1
            34: data = {1'b0, 1'b0, 8'hC5};
            35: data = {1'b1, 1'b1, 8'h0F};

            // GMCTRP1 (E0h) — Positive gamma correction (16 params)
            36: data = {1'b0, 1'b0, 8'hE0};
            37: data = {1'b0, 1'b1, 8'h07};
            38: data = {1'b0, 1'b1, 8'h0E};
            39: data = {1'b0, 1'b1, 8'h08};
            40: data = {1'b0, 1'b1, 8'h07};
            41: data = {1'b0, 1'b1, 8'h10};
            42: data = {1'b0, 1'b1, 8'h07};
            43: data = {1'b0, 1'b1, 8'h02};
            44: data = {1'b0, 1'b1, 8'h07};
            45: data = {1'b0, 1'b1, 8'h09};
            46: data = {1'b0, 1'b1, 8'h0F};
            47: data = {1'b0, 1'b1, 8'h25};
            48: data = {1'b0, 1'b1, 8'h36};
            49: data = {1'b0, 1'b1, 8'h00};
            50: data = {1'b0, 1'b1, 8'h08};
            51: data = {1'b0, 1'b1, 8'h04};
            52: data = {1'b1, 1'b1, 8'h10};

            // GMCTRN1 (E1h) — Negative gamma correction (16 params)
            53: data = {1'b0, 1'b0, 8'hE1};
            54: data = {1'b0, 1'b1, 8'h0A};
            55: data = {1'b0, 1'b1, 8'h0D};
            56: data = {1'b0, 1'b1, 8'h08};
            57: data = {1'b0, 1'b1, 8'h07};
            58: data = {1'b0, 1'b1, 8'h0F};
            59: data = {1'b0, 1'b1, 8'h07};
            60: data = {1'b0, 1'b1, 8'h02};
            61: data = {1'b0, 1'b1, 8'h07};
            62: data = {1'b0, 1'b1, 8'h09};
            63: data = {1'b0, 1'b1, 8'h0F};
            64: data = {1'b0, 1'b1, 8'h25};
            65: data = {1'b0, 1'b1, 8'h35};
            66: data = {1'b0, 1'b1, 8'h00};
            67: data = {1'b0, 1'b1, 8'h09};
            68: data = {1'b0, 1'b1, 8'h04};
            69: data = {1'b1, 1'b1, 8'h10};

            // PWCTR6 (FCh) — Power control 6
            70: data = {1'b0, 1'b0, 8'hFC};
            71: data = {1'b1, 1'b1, 8'h80};

            // COLMOD (3Ah) — Interface pixel format (RGB565)
            72: data = {1'b0, 1'b0, 8'h3A};
            73: data = {1'b1, 1'b1, 8'h05};

            // MADCTL (36h) — Memory data access control
            //   0x78 = MX|MV|ML|BGR — landscape 160x80
            74: data = {1'b0, 1'b0, 8'h36};
            75: data = {1'b1, 1'b1, 8'h78};

            // INVON (21h) — Display inversion on
            76: data = {1'b1, 1'b0, 8'h21};

            // DISPON (29h) — Display on
            77: data = {1'b1, 1'b0, 8'h29};

            // CASET (2Ah) — Column address set
            //   With MADCTL MV=1: maps to short axis (80 pixels)
            //   Offset 26: XS=0x001A, XE=0x0069 (26..105)
            78: data = {1'b0, 1'b0, 8'h2A};
            79: data = {1'b0, 1'b1, 8'h00};
            80: data = {1'b0, 1'b1, 8'h1A};
            81: data = {1'b0, 1'b1, 8'h00};
            82: data = {1'b1, 1'b1, 8'h69};

            // RASET (2Bh) — Row address set
            //   With MADCTL MV=1: maps to long axis (160 pixels)
            //   Offset 1: YS=0x0001, YE=0x00A0 (1..160)
            83: data = {1'b0, 1'b0, 8'h2B};
            84: data = {1'b0, 1'b1, 8'h00};
            85: data = {1'b0, 1'b1, 8'h01};
            86: data = {1'b0, 1'b1, 8'h00};
            87: data = {1'b1, 1'b1, 8'hA0};

            default: data = 10'h000;  // End of program
        endcase
    end

endmodule
