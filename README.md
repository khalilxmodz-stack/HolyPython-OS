# HolyPython OS

**Think Low. Code Native. Run on Metal.**

HolyPython OS is an experimental 16-bit x86 Real Mode operating system. The v0.5-dev build combines a BIOS bootloader and compact kernel with direct VGA hardware control, a 100 Hz PIT timer, an interrupt-driven PS/2 keyboard and the first working HolyPython compiler pipeline.

## Current status

- 16-bit x86 Real Mode kernel with a 56 KiB kernel-size limit.
- VGA Mode 13h configured directly through hardware registers; the kernel renderer does not use BIOS INT 10h.
- Built-in 5×7 font and direct 320×200 framebuffer drawing.
- PIT IRQ0 at approximately 100 Hz with tick, uptime and sleep APIs.
- IRQ1 PS/2 keyboard ring buffer, ASCII/extended-key events and lock LEDs.
- HolyPython v0.5 compiler prototype: Lexer, Parser, NASM source backend and flat x86 binary output.
- HolyPython programs can call explicit kernel VGA, PIT and keyboard APIs.
- The programs/demo.hp sample is compiled into the kernel; enter RUN in the shell to execute it.

## HolyPython compiler

HolyPython is an assembly-near systems language, not Python-compatible. The host compiler is written in Python 3 and uses NASM for final 16-bit x86 instruction encoding.

    # Generate readable NASM source
    python3 -m holy.hpcc programs/demo.hp -o build/demo.asm --require-main

    # Emit a standalone flat 16-bit x86 binary (requires NASM)
    python3 -m holy.hpcc programs/compiler_smoke.hp -o build/smoke.bin --emit bin --require-main

The compiler understands const, explicit data, proc/endproc, labels, a documented 8086-oriented instruction subset and selected NASM directives. It does not insert a prologue, epilogue, stack frame, heap allocation or hidden runtime code. The programmer writes register setup, memory access, CALL, RET and stack operations explicitly.

Kernel API names use hp_vga_*, hp_pit_* and hp_keyboard_*. They use documented register arguments rather than an implicit C ABI. See docs/HOLYPYTHON_LANGUAGE.md and docs/HOLYPYTHON_ABI.md.

The compiler is not self-hosting yet. The integrated demo is compiled at build time and linked into the kernel image; a general filesystem-based program loader is planned for a later milestone.

## Shell commands

| Command | Action |
| --- | --- |
| HELP | Show available commands |
| ABOUT | Show architecture information |
| MEM | BIOS-reported conventional memory |
| TICKS | Show total PIT ticks |
| TIME | Show uptime seconds since timer initialization |
| CLS | Redraw the system screen |
| COLOR | Cycle the header accent color |
| RUN | Execute the HolyPython demo compiled into the kernel |
| REBOOT | Reboot through BIOS |
| HALT | Halt the CPU |

The RUN demonstration draws a rectangle and text through VGA, sleeps via PIT ticks, then waits for one keyboard character and displays it.

## Build

On Debian/Ubuntu:

    sudo apt-get update
    sudo apt-get install -y nasm xorriso make python3
    make clean
    make all
    make check

make check runs the Lexer/Parser/compiler unit tests, builds a standalone x86 machine-code smoke binary, checks selected instruction encodings, and validates the floppy/ISO structure and linked HolyPython demo.

Outputs:

- build/HolyPythonOS.img — 1.44 MB BIOS floppy image.
- build/HolyPythonOS.iso — ISO with an El Torito floppy-emulation boot image.
- build/hp_program.asm — generated NASM source for the integrated program.
- build/compiler-smoke.bin — standalone machine-code smoke test.

## Run with QEMU

    qemu-system-i386 -drive format=raw,file=build/HolyPythonOS.img,if=floppy

Or boot the ISO:

    qemu-system-i386 -cdrom build/HolyPythonOS.iso -boot d

At the shell, type RUN, then press a character when the HolyPython demo asks for keyboard input. QEMU runtime interaction is not yet part of CI; current automated checks verify compilation and image structure, not a completed visual/hardware boot test.

## Architecture notes

The bootloader still uses BIOS INT 13h to load the kernel and prints its initial boot message with BIOS INT 10h. After the kernel starts, VGA mode setup, palette, drawing and text output use direct VGA registers/framebuffer. The keyboard driver owns IRQ1/INT 09h and does not use BIOS INT 16h. The PIT driver owns IRQ0/INT 08h and fractionally chains the BIOS timer handler to retain BIOS clock cadence.

The PIC retains its BIOS legacy mapping. The target keyboard is a legacy PS/2 controller with Set-1-compatible scan codes. This remains a single-kernel Real Mode experiment without protected-mode isolation, paging, filesystem or USB drivers.

## License

The project is released under The Unlicense. See LICENSE.
