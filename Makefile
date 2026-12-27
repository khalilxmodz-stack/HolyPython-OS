NASM ?= nasm
PYTHON ?= python3
XORRISO ?= xorriso

BUILD_DIR := build
BOOT_BIN := $(BUILD_DIR)/boot.bin
KERNEL_BIN := $(BUILD_DIR)/kernel.bin
FLOPPY_IMG := $(BUILD_DIR)/HolyPythonOS.img
ISO_IMAGE := $(BUILD_DIR)/HolyPythonOS.iso
ISO_ROOT := $(BUILD_DIR)/iso

.PHONY: all image iso check clean

all: iso

$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

$(KERNEL_BIN): kernel/kernel.asm kernel/timer.asm kernel/keyboard.asm kernel/shell.asm graphics/vga.asm graphics/font5x7.asm | $(BUILD_DIR)
	$(NASM) -f bin -I . -o $@ kernel/kernel.asm

$(BOOT_BIN): boot/boot.asm $(KERNEL_BIN) | $(BUILD_DIR)
	@sectors=$$($(PYTHON) -c 'import os; print((os.path.getsize("$(KERNEL_BIN)") + 511) // 512)'); \
	$(NASM) -f bin -D KERNEL_SECTORS=$$sectors -o $@ boot/boot.asm

$(FLOPPY_IMG): $(BOOT_BIN) $(KERNEL_BIN) scripts/make_image.py
	$(PYTHON) scripts/make_image.py --boot $(BOOT_BIN) --kernel $(KERNEL_BIN) --output $@

image: $(FLOPPY_IMG)

$(ISO_IMAGE): $(FLOPPY_IMG) README.md
	rm -rf $(ISO_ROOT)
	mkdir -p $(ISO_ROOT)/boot
	cp $(FLOPPY_IMG) $(ISO_ROOT)/boot/hpboot.img
	cp README.md $(ISO_ROOT)/README.md
	$(XORRISO) -as mkisofs -o $@ -b boot/hpboot.img -c boot/boot.cat -V HOLYPYTHON_OS -r -J $(ISO_ROOT)

iso: $(ISO_IMAGE)

check: $(ISO_IMAGE)
	$(PYTHON) scripts/verify_image.py

clean:
	rm -rf $(BUILD_DIR)
