FILENAME   = spi_controller
PCF_FILE   = $(CURDIR)/common/io.pcf
BUILD_DIR  = $(CURDIR)/.build
SRC_DIR    = $(CURDIR)/src

SV_FILES   = $(SRC_DIR)/clk_div.sv \
             $(SRC_DIR)/spi_master.sv  \
			 $(SRC_DIR)/../../uart_controller/src/baud_gen.sv  \
             $(SRC_DIR)/../../uart_controller/src/uart_tx.sv  \
             $(SRC_DIR)/top.sv

.PHONY: build prog_flash clean

build: $(BUILD_DIR)
	yosys -p "synth_ice40 -json $(BUILD_DIR)/$(FILENAME).json -blif $(BUILD_DIR)/$(FILENAME).blif" $(SV_FILES)
	nextpnr-ice40 --lp1k --package cm36 \
		--json $(BUILD_DIR)/$(FILENAME).json \
		--pcf $(PCF_FILE) \
		--asc $(BUILD_DIR)/$(FILENAME).asc \
		--freq 48
	icepack $(BUILD_DIR)/$(FILENAME).asc $(BUILD_DIR)/$(FILENAME).bin

prog_flash:
	icesprog $(BUILD_DIR)/$(FILENAME).bin

$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

clean:
	rm -rf $(BUILD_DIR)