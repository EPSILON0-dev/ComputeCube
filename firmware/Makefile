default: all

CONFIG_DIR          := $(shell pwd)/configs
CROSSTOOL_DIR       := $(shell pwd)/crosstool-ng
CROSSTOOL_BIN       := $(shell pwd)/crosstool-ng/ct-ng
TOOLCHAIN_DIR       := $(shell pwd)/toolchain
TOOLCHAIN_PREFIX    := $(TOOLCHAIN_DIR)/bin/riscv64-unknown-linux-musl-
OSBI_DIR            := $(shell pwd)/opensbi
FSBL_DIR            := $(shell pwd)/fsbl
FSBL_OUTPUT_DIR     := $(FSBL_DIR)/build/cv1800b_milkv_duo_sd
FSBL_CROSS_COMPILE  ?= $(TOOLCHAIN_PREFIX)
FSBL_LOADER          = $(OUTPUT_DIR)/u-boot-bl33.bin
FSBL_BLCP_2ND       ?=
OPENSBI_DYNAMIC     := $(OSBI_DIR)/build/platform/generic/firmware/fw_dynamic.bin
UBOOT_DIR           := $(shell pwd)/u-boot
UBOOT_CONFIG		:= $(shell pwd)/configs/uboot-config 
KERNEL_DIR          := $(shell pwd)/linux
KERNEL_CONFIG       := $(shell pwd)/configs/kernel-config
OUTPUT_DIR		:= $(shell pwd)/output

all: fsbl

######################################################################
# Toolchain
######################################################################

$(CROSSTOOL_BIN):
	cd $(CROSSTOOL_DIR) && ./bootstrap
	cd $(CROSSTOOL_DIR) && ./configure --enable-local
	cp $(CONFIG_DIR)/crosstool-config $(CROSSTOOL_DIR)/.config
	make -C $(CROSSTOOL_DIR) -j

toolchain: crosstool
	cd $(CROSSTOOL_DIR) && ./ct-ng build

toolchain-config: crosstool
	cp $(CONFIG_DIR)/crosstool-config $(CROSSTOOL_DIR)/.config
	cd $(CROSSTOOL_DIR) && ./ct-ng menuconfig
	cp $(CROSSTOOL_DIR)/.config $(CONFIG_DIR)/crosstool-config

toolchain-clean: crosstool
	make -C $(CROSSTOOL_DIR) clean

crosstool: $(CROSSTOOL_BIN)

.PHONY: toolchain toolchain-config toolchain-clean

######################################################################
# Uboot Device Tree
######################################################################

uboot-dt:
	mkdir -p $(OUTPUT_DIR)
	cpp -x assembler-with-cpp -nostdlib \
		-I$(UBOOT_DIR)/dts/upstream/src/riscv/sophgo/ \
		-I$(UBOOT_DIR)/dts/upstream/include/ \
		$(CONFIG_DIR)/uboot.dts | \
		dtc -I dts -O dtb -o $(OUTPUT_DIR)/uboot.dtb 

uboot-dt-clean:
	rm $(OUTPUT_DIR)/uboot.dtb

.PHONY: uboot-dt uboot-dt-clean

######################################################################
# Uboot
######################################################################

uboot: uboot-dt
	cp $(UBOOT_CONFIG) $(UBOOT_DIR)/.config
	make -C $(UBOOT_DIR) \
		CROSS_COMPILE=$(TOOLCHAIN_PREFIX) \
		DTB=$(OUTPUT_DIR)/uboot.dtb \
		-j$(shell nproc)
	cp $(UBOOT_DIR)/u-boot.bin $(OUTPUT_DIR)/u-boot.bin
	cp $(CONFIG_DIR)/boot.txt $(OUTPUT_DIR)/boot.txt

uboot-config:
	cp $(UBOOT_CONFIG) $(UBOOT_DIR)/.config
	make -C $(UBOOT_DIR) menuconfig
	cp $(UBOOT_DIR)/.config $(UBOOT_CONFIG)

uboot-clean:
	make -C $(UBOOT_DIR) clean

.PHONY: uboot uboot-config uboot-clean

######################################################################
# OpenSBI
######################################################################

opensbi: uboot
	make -C $(OSBI_DIR) -j$(shell nproc) \
		PLATFORM=generic \
		CROSS_COMPILE=$(TOOLCHAIN_PREFIX) \
		FW_FDT_PATH=$(OUTPUT_DIR)/uboot.dtb
	mkdir -p $(OUTPUT_DIR)
	cp $(OSBI_DIR)/build/platform/generic/firmware/fw_dynamic.bin $(OUTPUT_DIR)/fw_dynamic.bin

opensbi-clean:
	make -C $(OSBI_DIR) clean

.PHONY: opensbi opensbi-clean

######################################################################
# First Stage Bootloader
######################################################################

fsbl: opensbi
	python3 $(shell pwd)/scripts/wrap-uboot.py $(UBOOT_DIR)/u-boot.bin \
		$(FSBL_LOADER) --text-base=$(shell sed -n 's/^CONFIG_TEXT_BASE=//p' $(UBOOT_CONFIG))
	mkdir -p $(FSBL_DIR)/build $(OUTPUT_DIR)
	cp $(CONFIG_DIR)/cvi_board_memmap.h $(FSBL_DIR)/build/cvi_board_memmap.h
	make -C $(FSBL_DIR) -j$(shell nproc) \
		ARCH=riscv \
		BOOT_CPU=riscv \
		CHIP_ARCH=cv180x \
		DDR_CFG=ddr2_1333_x16 \
		STORAGE_TYPE=sd \
		CROSS_COMPILE=$(FSBL_CROSS_COMPILE) \
		O=$(FSBL_OUTPUT_DIR) \
		MONITOR_PATH=$(OPENSBI_DYNAMIC) \
		BLCP_2ND_PATH=$(FSBL_BLCP_2ND) \
		LOADER_2ND_PATH=$(FSBL_LOADER)
	cp $(FSBL_OUTPUT_DIR)/bl2.bin $(OUTPUT_DIR)/bl2.bin
	cp $(FSBL_OUTPUT_DIR)/fip.bin $(OUTPUT_DIR)/fip.bin
	-cp $(OPENSBI_DYNAMIC) $(OUTPUT_DIR)/fw_dynamic.bin
	-cp $(UBOOT_DIR)/u-boot.bin $(OUTPUT_DIR)/u-boot.bin

fsbl-clean:
	make -C $(FSBL_DIR) clean \
		ARCH=riscv \
		BOOT_CPU=riscv \
		CHIP_ARCH=cv180x \
		CROSS_COMPILE=$(FSBL_CROSS_COMPILE) \
		O=$(FSBL_OUTPUT_DIR)

.PHONY: fsbl fsbl-clean

######################################################################
# Kernel Device tree
######################################################################

kernel-dtb:
	mkdir -p $(OUTPUT_DIR)
	cpp -nostdinc \
		-I "$(KERNEL_DIR)/arch/riscv/boot/dts/sophgo" \
		-I "$(KERNEL_DIR)/include" \
		-undef -x assembler-with-cpp \
		$(CONFIG_DIR)/kernel.dts | \
		dtc \
		-I dts \
		-O dtb \
		-o $(OUTPUT_DIR)/kernel.dtb

.PHONY: kernel-dtb

######################################################################
# Linux Kernel
######################################################################

KERNEL_BUILD_OPTS := \
	CROSS_COMPILE=$(TOOLCHAIN_PREFIX) \
	CC=$(TOOLCHAIN_PREFIX)gcc \
	ARCH=riscv

kernel: kernel-dtb
	cp $(CONFIG_DIR)/kernel-config $(KERNEL_DIR)/.config
	make -C $(KERNEL_DIR) $(KERNEL_BUILD_OPTS) olddefconfig
	make -C $(KERNEL_DIR) $(KERNEL_BUILD_OPTS) -j`nproc`
	cp $(KERNEL_DIR)/arch/riscv/boot/Image \
		$(KERNEL_DIR)/arch/riscv/boot/Image.gz \
		$(OUTPUT_DIR)

kernel-config:
	cp $(CONFIG_DIR)/kernel-config $(KERNEL_DIR)/.config
	make -C $(KERNEL_DIR) $(KERNEL_BUILD_OPTS) menuconfig
	cp $(KERNEL_DIR)/.config $(CONFIG_DIR)/kernel-config

kernel-clean:
	make -C $(KERNEL_DIR) clean

.PHONY: kernel kernel-config kernel-clean

######################################################################
# SD Card Image
######################################################################

image: fsbl kernel
	./scripts/build.sh image

.PHONY: image

######################################################################
# Clean
######################################################################

clean: uboot-clean opensbi-clean fsbl-clean
	-rm -r $(OUTPUT_DIR)
all-clean: toolchain-clean clean

######################################################################
# Docker
######################################################################

docker:
	./scripts/build.sh docker

.PHONY: docker
