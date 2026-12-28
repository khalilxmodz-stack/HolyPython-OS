# HolyPython OS Architecture

## v0.5-dev boot and program flow

1. BIOS loads the first sector at physical address 0x7C00.
2. The bootloader uses legacy BIOS disk services to load the kernel at 1000:0000.
3. A HolyPython .hp source file is compiled on the host into NASM-compatible 16-bit source.
4. NASM assembles the kernel and generated HolyPython program together into one flat binary.
5. The kernel initializes segment registers and its stack with interrupts disabled.
6. The kernel installs IRQ0 and IRQ1 handlers, programs the PIT and enables interrupts.
7. The direct VGA driver programs Mode 13h and the DAC palette. The custom font is rendered into A000:0000.
8. The shell accepts RUN and calls hp_program_entry, the entry alias generated for proc main.
9. The compiled demo uses the HolyPython VGA and PIT APIs, waits for a keyboard character through the keyboard API, then returns to the shell.

The compiled demo is linked into the kernel at build time. It is not loaded from disk at runtime.

## HolyPython compiler pipeline

- holy/lexer.py tokenizes identifiers, registers, integer/string/character literals and punctuation, with line/column locations.
- holy/parser.py validates procedure boundaries, constants, explicit data, labels, instruction vocabulary and balanced memory operands.
- holy/compiler.py emits NASM source while preserving source instruction order and visible stack operations.
- NASM produces the final 16-bit x86 machine code. There is no bytecode VM or hidden runtime.

The host compiler is Python 3 based and is not self-hosted. The parser handles a deliberately small syntax subset; NASM performs final operand validation and encoding. See docs/HOLYPYTHON_LANGUAGE.md.

## Kernel API layer

kernel/holy_api.asm exposes stable aliases for existing driver routines. They are near jumps, not wrappers that marshal parameters. HolyPython therefore uses the exact documented register contract. VGA, PIT and PS/2 keyboard signatures are listed in docs/HOLYPYTHON_ABI.md.

## Direct VGA driver

The kernel does not call BIOS INT 10h to select video mode or print text.

- Resolution: 320×200.
- Mode: VGA Mode 13h programmed using indexed ports 3C2h, 3C4h/3C5h, 3D4h/3D5h, 3CEh/3CFh and 3C0h.
- Framebuffer: segment A000h, offset 0000h.
- Pixel format: one byte per pixel.
- Palette: first 16 DAC entries configured through ports 3C8h/3C9h.
- Text: built-in 5×7 bitmap font, rendered as pixels; text cells are 8×8.
- Graphics: clipped rectangle fill and bounded pixel write.

## PIT timer and API

PIT channel 0 is programmed in mode 3 with divisor 11,932 from an input clock near 1,193,182 Hz. This produces approximately 100 IRQ0 interrupts per second.

- pit_init: install IRQ0 and program channel 0.
- pit_get_ticks: return monotonic ticks as DX:AX.
- pit_get_seconds: return whole uptime seconds as DX:AX.
- pit_sleep_ticks: sleep for CX ticks (less than 65,536 ticks).
- timer_read_centiseconds: return the current 0..99 sub-second count in AX.

The seconds counter advances after each 100 PIT IRQs. It is uptime, not wall-clock time. The original BIOS INT 08h handler is chained fractionally at approximately 18.206 Hz.

## PS/2 keyboard, IRQ1 and LEDs

The driver owns INT 09h and receives IRQ1 using the legacy master PIC mapping. IRQ1 reads PS/2 scan codes into a 32-byte ring buffer. Foreground translation handles Set-1 make/break codes, Shift, Ctrl, Alt, lock keys, extended navigation keys and LED ACK/RESEND responses. keyboard_get_key returns ASCII or extended events; keyboard_get_char filters to ASCII. HolyPython exposes those routines as hp_keyboard_* APIs.

## PIC and memory

The PIC retains the BIOS legacy mapping: IRQ0 -> INT 08h and IRQ1 -> INT 09h. Only master IRQ0 and IRQ1 are unmasked. The kernel loads at segment 1000h and is limited to 56 KiB, leaving 8 KiB stack headroom in its 64 KiB segment.

Real Mode has no paging, virtual memory, process isolation or protected-mode privilege separation. This remains a single-kernel experiment.

## Remaining limitations

- Boot-time disk loading still uses BIOS INT 13h and assumes 1.44 MB floppy CHS geometry.
- MEM still uses BIOS INT 12h for conventional-memory reporting.
- The HolyPython compiler is a host tool, not self-hosted; it does not yet provide a general object linker or disk program loader.
- Runtime QEMU/physical-hardware interaction has not yet been verified by CI.
- Keyboard target is legacy PS/2 with Set-1-compatible scan codes; international layouts and complete keypad mapping are not implemented.
- No filesystem, USB driver, scheduler or user mode.
