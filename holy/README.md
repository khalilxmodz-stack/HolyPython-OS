# HolyPython

HolyPython is the assembly-near low-level systems language of HolyPython OS. It targets 16-bit x86 Real Mode and prioritizes explicit registers, memory, segments, I/O and stack control.

The v0.7 toolchain includes:
- Source-position-aware Lexer and structured Parser.
- Nested if/else and while blocks.
- calc arithmetic expressions and constant folding.
- NASM 16-bit x86 backend.
- Standalone HPX0 output with INT 80h kernel API calls.
- FAT12-backed multi-file HPX execution through DIR and RUN NAME.

HolyPython is not Python-compatible and currently uses a host-side Python compiler plus NASM. It has no hidden heap, GC, generated stack frame or implicit return. See:
- docs/HOLYPYTHON_LANGUAGE.md
- docs/HOLYPYTHON_ABI.md
- programs/demo.hp
- programs/hello.hp
