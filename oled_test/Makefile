FILENAME   = lcd_test
ROOT       = $(CURDIR)/..
PCF_FILE   = $(ROOT)/board/io.pcf
BUILD_DIR  = $(CURDIR)/.build
SRC_DIR    = $(CURDIR)/src
LIB_DIR    = $(ROOT)/lib

SV_FILES   = $(LIB_DIR)/baud_gen.sv    \
             $(LIB_DIR)/uart_rx.sv     \
             $(LIB_DIR)/clk_div.sv     \
             $(LIB_DIR)/spi_master.sv  \
             $(SRC_DIR)/font_rom.sv    \
             $(SRC_DIR)/st7735s_init_rom.sv \
             $(SRC_DIR)/top.sv

.PHONY: build lint prog_flash clean

lint:
	verilator --lint-only --sv -Wall -Wno-PINCONNECTEMPTY $(SV_FILES)

build: $(BUILD_DIR)
	yosys -p "synth_ice40 -json $(BUILD_DIR)/$(FILENAME).json -blif $(BUILD_DIR)/$(FILENAME).blif; stat" $(SV_FILES)
	nextpnr-ice40 --lp1k --package cm36 \
		--json $(BUILD_DIR)/$(FILENAME).json \
		--pcf $(PCF_FILE) \
		--asc $(BUILD_DIR)/$(FILENAME).asc \
		--freq 48 \
		--report $(BUILD_DIR)/$(FILENAME)_report.json
	icepack $(BUILD_DIR)/$(FILENAME).asc $(BUILD_DIR)/$(FILENAME).bin

prog_flash:
	icesprog $(BUILD_DIR)/$(FILENAME).bin

$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

clean:
	rm -rf $(BUILD_DIR)