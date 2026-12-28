# Development Roadmap

## v0.1 — Bootable foundation
- [x] BIOS boot sector and kernel loader
- [x] 16-bit x86 Real Mode kernel
- [x] Initial VGA palette and shell

## v0.2 — Safer kernel foundation
- [x] BIOS disk-read retry and drive reset
- [x] Kernel/stack boundary
- [x] Clipped rectangles and bounded pixel write
- [x] Image structure validation

## v0.3 — Interrupt foundation
- [x] PIT channel 0 near 100 Hz
- [x] IRQ0 tick counter and BIOS time chaining
- [x] IRQ1 keyboard queue
- [x] Basic Set-1 ASCII translation

## v0.4 — Hardware ownership
- [x] Direct VGA Mode 13h register programming
- [x] Direct framebuffer text renderer with built-in 5x7 font
- [x] PS/2 keyboard lock LEDs and extended-key events
- [x] PIT whole-second uptime and sleep API

## v0.5 — HolyPython compiler prototype
- [x] Assembly-near grammar, Lexer, Parser and NASM backend
- [x] Compiler unit tests and real 16-bit x86 opcode checks
- [x] VGA/PIT/keyboard integration

## v0.6 — Control flow and HPX executable loader
- [x] if / else / endif and while / endwhile
- [x] calc arithmetic expressions and constant folding
- [x] HPX0 standalone executable container
- [x] INT 80h kernel API dispatcher
- [x] QEMU test: boot, RUN, keyboard and VGA output

## v0.7 — FAT12 storage and multi-program runtime
- [x] FAT12 BPB and 1.44 MiB floppy layout
- [x] Two FAT copies, root directory and data-cluster writer
- [x] FAT12 root-directory reader and 8.3 filename matching
- [x] FAT12 packed 12-bit cluster-chain loader
- [x] DIR lists multiple HPX programs
- [x] RUN NAME / RUN NAME.HPX selects a disk program
- [x] QEMU end-to-end test with multiple files and a multi-cluster HPX file

## v0.8 — Writable storage and resident source editor
- [x] FAT12 create and overwrite with free-cluster allocation
- [x] FAT12 copy to an independent cluster chain
- [x] FAT12 delete with cluster-chain release
- [x] Keep FAT1/FAT2 mirrored and root directory persisted
- [x] Resident .HP editor with cursor editing and Ctrl+S save
- [ ] Native self-hosted HolyPython compiler (.HP to .HPX)
- [ ] FAT12 subdirectories and long filenames
- [ ] Program memory map and safer return/unload path
- [ ] Arithmetic expressions with multiple register operators
- [ ] Signed comparisons and break/continue

## v1.0 — Integrated environment
- [ ] Native compiler parity with the host HolyPython compiler
- [ ] Syntax highlighting and project/file browser
- [ ] Expanded device drivers and toolchain
