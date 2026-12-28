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
- [x] No BIOS INT 10h for graphics or text output
- [x] PS/2 keyboard Caps/Num/Scroll LEDs with ACK/RESEND handling
- [x] Extended-key event API for navigation/function keys
- [x] PIT whole-second uptime API and sleep-by-ticks API
- [ ] QEMU visual and interactive smoke test
- [ ] Full keypad mapping and international layouts

## v0.5 — HolyPython compiler prototype
- [x] First assembly-near grammar and .hp source convention
- [x] Lexer/tokenizer with line and column diagnostics
- [x] Parser for procedures, constants, explicit data, labels and instructions
- [x] NASM-compatible 16-bit source backend
- [x] NASM flat-binary output path for standalone programs
- [x] Kernel API aliases for VGA, PIT and keyboard
- [x] Compile-time linked demo and shell RUN command
- [x] Compiler unit tests and machine-code opcode checks in CI
- [ ] QEMU test of the integrated RUN demo

## v0.6 — Native execution
- [ ] Flat binary layout and explicit load addresses
- [ ] HolyPython program loader
- [ ] Explicit entry-point and memory-map model
- [ ] Controlled kernel/program handoff
- [ ] More complete instruction and expression validation

## v1.0 — Integrated environment
- [ ] HolyPython editor and syntax highlighting
- [ ] Filesystem and storage driver
- [ ] More device drivers and documentation
