# Development Roadmap

## v0.1 — Bootable foundation

- [x] BIOS boot sector and kernel loader
- [x] 16-bit x86 Real Mode kernel
- [x] VGA Mode 13h setup
- [x] 16-color system palette
- [x] Rectangle drawing helper
- [x] BIOS keyboard command shell
- [x] Floppy image and bootable ISO build
- [x] GitHub Actions image build

## v0.2 — Safer kernel foundation

- [x] BIOS disk-read retry and drive reset
- [x] Kernel/stack size boundary
- [x] Clipped rectangle drawing
- [x] Bounds-checked pixel primitive
- [x] Conventional-memory query through BIOS INT 12h
- [x] ISO 9660 and El Torito image validation
- [ ] QEMU visual smoke test on every release
- [ ] Centralized BIOS service wrappers

## v0.3 — Hardware and graphics

- [ ] PIT timer tick abstraction
- [ ] Keyboard input module and key event structure
- [ ] Basic memory map documentation
- [ ] Horizontal/vertical line primitives
- [ ] Bitmap font renderer
- [ ] Blitting and sprite support
- [ ] Frame pacing and double-buffer experiments

## v0.4 — HolyPython language

- [x] Initial language design draft
- [ ] Finalize language specification and grammar
- [ ] Lexer/tokenizer
- [ ] Parser and diagnostics
- [ ] First interpreter/compiler prototype
- [ ] Standard runtime conventions

## v0.5 — Native execution

- [ ] 16-bit x86 machine-code emitter
- [ ] Object/program format
- [ ] Explicit memory and calling conventions
- [ ] Program loader and controlled execution boundaries

## v1.0 — Integrated environment

- [ ] Text/graphics IDE
- [ ] File browser and storage layer
- [ ] Documentation and examples
- [ ] Hardware compatibility test matrix

Milestones are targets, not claims that unfinished features are already implemented.
