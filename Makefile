NASM ?= nasm
PYTHON ?= python3
XORRISO ?= xorriso
QEMU ?= qemu-system-i386

BUILD_DIR := build
BOOT_BIN := $(BUILD_DIR)/boot.bin
KERNEL_BIN := $(BUILD_DIR)/kernel.bin
HP_SMOKE_BIN := $(BUILD_DIR)/compiler-smoke.bin
HP_SOURCES := $(filter-out programs/compiler_smoke.hp,$(wildcard programs/*.hp))
HPX_FILES := $(patsubst programs/%.hp,$(BUILD_DIR)/programs/%.HPX,$(HP_SOURCES))
FLOPPY_IMG := $(BUILD_DIR)/HolyPythonOS.img
ISO_IMAGE := $(BUILD_DIR)/HolyPythonOS.iso
ISO_ROOT := $(BUILD_DIR)/iso

.PHONY: all image iso check clean compiler-test qemu-test

all: iso

$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

$(BUILD_DIR)/programs:
	mkdir -p $@

$(BUILD_DIR)/programs/%.HPX: programs/%.hp holy/__init__.py holy/lexer.py holy/parser.py holy/compiler.py holy/hpcc.py | $(BUILD_DIR)/programs
	$(PYTHON) -m holy.hpcc $< -o $@ --emit hpx --require-main --nasm $(NASM)

$(KERNEL_BIN): kernel/kernel.asm kernel/timer.asm kernel/keyboard.asm kernel/shell.asm kernel/fat12.asm kernel/loader.asm kernel/storage.asm kernel/editor.asm kernel/syscall.asm graphics/vga.asm graphics/font5x7.asm | $(BUILD_DIR)
	$(NASM) -f bin -I . -l $(BUILD_DIR)/kernel.lst -o $@ kernel/kernel.asm

$(BOOT_BIN): boot/boot.asm $(KERNEL_BIN) | $(BUILD_DIR)
	@sectors=$$($(PYTHON) -c 'import os; print((os.path.getsize("$(KERNEL_BIN)") + 511) // 512)'); \
	$(NASM) -f bin -D KERNEL_SECTORS=$$sectors -o $@ boot/boot.asm

$(FLOPPY_IMG): $(BOOT_BIN) $(KERNEL_BIN) $(HPX_FILES) scripts/make_image.py
	$(PYTHON) scripts/make_image.py --boot $(BOOT_BIN) --kernel $(KERNEL_BIN) $(foreach program,$(HPX_FILES),--program $(program)) --output $@

image: $(FLOPPY_IMG)

$(ISO_IMAGE): $(FLOPPY_IMG) README.md
	rm -rf $(ISO_ROOT)
	mkdir -p $(ISO_ROOT)/boot
	cp $(FLOPPY_IMG) $(ISO_ROOT)/boot/hpboot.img
	cp README.md $(ISO_ROOT)/README.md
	$(XORRISO) -as mkisofs -o $@ -b boot/hpboot.img -c boot/boot.cat -V HOLYPYTHON_OS -r -J $(ISO_ROOT)

iso: $(ISO_IMAGE)

$(HP_SMOKE_BIN): programs/compiler_smoke.hp holy/__init__.py holy/lexer.py holy/parser.py holy/compiler.py holy/hpcc.py | $(BUILD_DIR)
	$(PYTHON) -m holy.hpcc $< -o $@ --emit bin --require-main --nasm $(NASM)

compiler-test: $(HP_SMOKE_BIN)
	$(PYTHON) -m unittest discover -s holy/tests -v
	$(PYTHON) scripts/verify_compiler.py $(HP_SMOKE_BIN)

qemu-test: $(FLOPPY_IMG)
	$(PYTHON) scripts/qemu_smoke.py --image $(FLOPPY_IMG) --qemu $(QEMU)

check: $(ISO_IMAGE) compiler-test qemu-test
	$(PYTHON) scripts/verify_image.py

clean:
	rm -rf $(BUILD_DIR)
