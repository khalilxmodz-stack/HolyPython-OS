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

## v0.6 — Control flow and executable loader
- [x] if / else / endif and while / endwhile
- [x] calc arithmetic expressions and constant folding
- [x] HPX0 standalone executable container
- [x] INT 80h kernel API dispatcher
- [x] BIOS sector loader from reserved floppy slot
- [x] RUN loads an external PROGRAM.HPX instead of an in-kernel demo
- [x] QEMU end-to-end test: boot, RUN, keyboard input and VGA screenshot

## v0.7 — Storage and runtime
- [ ] FAT12 filesystem and multiple named HPX files
- [ ] Directory listing, file selection and program loading
- [ ] Program memory map and safer return/unload path
- [ ] Arithmetic expressions with more than one register operator
- [ ] Signed comparisons and break/continue

## v1.0 — Integrated environment
- [ ] Native editor and syntax highlighting
- [ ] Filesystem and storage driver
- [ ] Expanded device drivers and toolchain
