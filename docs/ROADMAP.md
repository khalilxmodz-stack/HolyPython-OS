# Development Roadmap

## v0.1 — Bootable foundation

- [x] BIOS boot sector and kernel loader
- [x] 16-bit x86 Real Mode kernel
- [x] VGA Mode 13h setup
- [x] 16-color system palette
- [x] Rectangle drawing helper
- [x] BIOS keyboard command shell
- [x] Floppy image and bootable ISO build
- [ ] QEMU visual smoke test on every release

## v0.2 — Hardware basics

- [ ] Centralized BIOS/interrupt service wrappers
- [ ] PIT timer tick abstraction
- [ ] Keyboard input module and key event structure
- [ ] Robust disk-read retries and boot diagnostics
- [ ] Basic memory map documentation

## v0.3 — Graphics engine

- [ ] Pixel and line primitives
- [ ] Bitmap font renderer
- [ ] Blitting and sprite support
- [ ] Clipping and bounds checks
- [ ] Frame pacing and double-buffer experiments

## v0.4 — HolyPython language

- [ ] Language specification and grammar
- [ ] Lexer/tokenizer
- [ ] Parser and diagnostics
- [ ] First interpreter/compiler prototype
- [ ] Standard runtime conventions

## v0.5 — Native execution

- [ ] 16-bit x86 machine-code emitter
- [ ] Object/program format
- [ ] Explicit memory and calling conventions
- [ ] Program loader and safe execution boundaries

## v1.0 — Integrated environment

- [ ] Text/graphics IDE
- [ ] File browser and storage layer
- [ ] Documentation and examples
- [ ] Hardware compatibility test matrix

Milestones are targets, not claims that unfinished features are already implemented.
