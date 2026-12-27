# Development Roadmap

## v0.1 — Bootable foundation

- [x] BIOS boot sector and kernel loader
- [x] 16-bit x86 Real Mode kernel
- [x] VGA Mode 13h setup and 16-color palette
- [x] Rectangle drawing helper and BIOS text
- [x] BIOS keyboard command shell
- [x] Floppy image and bootable ISO build

## v0.2 — Safer kernel foundation

- [x] BIOS disk-read retry and drive reset
- [x] Kernel/stack size boundary
- [x] Clipped rectangle drawing and bounded pixel write
- [x] Conventional-memory query through BIOS INT 12h
- [x] ISO 9660 and El Torito image validation

## v0.3 — Hardware interrupts

- [x] PIT channel 0 programmed for approximately 100 Hz
- [x] IRQ0 timer interrupt handler
- [x] Atomic 32-bit timer tick read
- [x] Preserve BIOS timekeeping by fractional IRQ0 chaining
- [x] IRQ1 PS/2 keyboard interrupt handler
- [x] Bounded keyboard scan-code ring buffer
- [x] Set-1 ASCII translation, Shift, Caps Lock, Enter and Backspace
- [x] Shell input moved from BIOS INT 16h to the custom keyboard driver
- [ ] QEMU/physical-machine interactive smoke test
- [ ] Keyboard LED and complete extended-key support
- [ ] Centralized IRQ/PIC service abstraction

## v0.4 — HolyC language

- [ ] Finalize assembly-oriented grammar and instruction model
- [ ] Define memory operands, labels, sections and data directives
- [ ] Define register and flag semantics
- [ ] Host-side lexer/tokenizer
- [ ] Parser and diagnostics
- [ ] Assembly-text backend prototype

## v0.5 — Native execution

- [ ] Define near/far calling conventions
- [ ] Native 16-bit x86 code emitter
- [ ] Program/object format
- [ ] Loader and explicit memory layout
- [ ] Example HolyC programs for VGA, keyboard and PIT

## v1.0 — Integrated environment

- [ ] HolyC editor and assembler-like syntax highlighting
- [ ] File browser and storage layer
- [ ] Graphics and input APIs
- [ ] Documentation and hardware compatibility matrix

Milestones are targets, not claims that unfinished features are already implemented.
