# HolyPython OS

**Think Low. Code Native. Run on Metal.**

HolyPython OS is an experimental 16-bit x86 operating-system project. The v0.4 development build uses a BIOS bootloader, then takes direct control of VGA hardware, the PIT timer and the PS/2 keyboard through x86 I/O ports and interrupt handlers.

> **Current status:** v0.4 development foundation. VGA Mode 13h setup and text rendering are performed by the kernel without BIOS video interrupts. IRQ0 provides a 100 Hz timebase, and IRQ1 provides buffered PS/2 keyboard input with lock LEDs and extended-key events.

## Kernel features

- 16-bit x86 BIOS boot sector and Real Mode kernel.
- Kernel loaded from a 1.44 MB floppy image using BIOS CHS reads, with up to three attempts per sector.
- VGA Mode 13h programmed directly through Sequencer, CRTC, Graphics Controller and Attribute Controller registers.
- Direct 320×200 framebuffer at A000:0000.
- Built-in 5×7 font; text output does not call BIOS INT 10h.
- 16-color system palette programmed through the VGA DAC.
- Bounds-checked pixel writes and clipped rectangle drawing.
- 8253/8254 PIT channel 0 at approximately 100 Hz.
- IRQ0 monotonic 32-bit tick counter and whole-second uptime counter.
- PIT API: **pit_init**, **pit_get_ticks**, **pit_get_seconds**, **pit_sleep_ticks**.
- Original BIOS INT 08h timer handler chained at its original rate to preserve BIOS timekeeping.
- IRQ1 PS/2 Set-1 keyboard input with a 32-byte ring buffer.
- Shift, Ctrl, Alt, Caps Lock, Num Lock and Scroll Lock state.
- PS/2 keyboard LEDs updated with command 0xED and IRQ-driven ACK/RESEND handling.
- Extended-key events for arrows, Home, End, Insert, Delete, Page Up/Down and function keys.
- Shell no longer uses BIOS INT 16h or BIOS INT 10h for keyboard and text I/O.
- Structural validation of floppy, ISO 9660 and El Torito images.

## Shell commands

| Command | Action |
| --- | --- |
| **HELP** | Show available commands |
| **ABOUT** | Show architecture information |
| **MEM** | BIOS-reported conventional memory |
| **TICKS** | Show total PIT ticks |
| **TIME** | Show whole seconds since timer initialization |
| **CLS** | Redraw the system screen |
| **COLOR** | Cycle the header accent color |
| **REBOOT** | Reboot through BIOS |
| **HALT** | Halt the CPU |

## Build

On Debian/Ubuntu:

    sudo apt-get update
    sudo apt-get install -y nasm xorriso make python3
    make clean
    make all
    make check

Output:

- **build/HolyPythonOS.img** — 1.44 MB BIOS floppy image.
- **build/HolyPythonOS.iso** — ISO with an El Torito floppy-emulation boot image.

The kernel is limited to 56 KiB, leaving 8 KiB initial stack headroom.

## Run with QEMU

    qemu-system-i386 -drive format=raw,file=build/HolyPythonOS.img,if=floppy

Or:

    qemu-system-i386 -cdrom build/HolyPythonOS.iso -boot d

Use **TIME** and **TICKS** to inspect the PIT API. Press Caps Lock, Num Lock or Scroll Lock to update keyboard LEDs. Arrow and navigation keys are exposed as extended events by keyboard_get_key; the basic shell currently consumes ASCII through keyboard_get_char.

## Hardware ownership

The bootloader still uses legacy BIOS disk services to load the kernel. Once the kernel starts, VGA setup, palette, drawing and text rendering use direct VGA registers and framebuffer memory. The keyboard driver owns IRQ1/INT 09h and does not use BIOS INT 16h. The timer driver owns IRQ0/INT 08h and chains the original BIOS handler fractionally to retain BIOS clock cadence.

The PIC remains in its BIOS legacy mapping. The target keyboard is a legacy PS/2 controller with Set-1-compatible scan codes. This remains an experimental Real Mode single-kernel system without paging, protected-mode isolation, a filesystem or USB drivers.

## HolyPython language direction

**HolyPython** is the planned low-level systems language for the project. Its syntax should be close to Intel Assembly, but with a small set of consistent language constructs and its own grammar. The programmer has complete explicit control over memory addresses, data widths, segments, registers and stack behavior.

HolyPython will not insert garbage collection, hidden heap allocations, automatic pointer relocation, implicit bounds checks on raw memory operations or hidden stack frames. The compiler must preserve explicit memory operations and make generated machine code inspectable.

Read the HolyPython language design in **docs/HOLYPYTHON_LANGUAGE.md**. No HolyPython compiler is implemented yet.

## Project layout

    boot/       BIOS boot sector
    kernel/     Real Mode kernel, PIT and keyboard IRQ drivers
    graphics/   Direct VGA driver and built-in bitmap font
    holy/       HolyPython language and future compiler
    docs/       Architecture, language and roadmap documents
    scripts/    Image creation and verification tools
    .github/    Continuous integration workflow

## Roadmap

- **v0.1:** BIOS boot, Real Mode kernel and VGA shell.
- **v0.2:** Safer boot, clipped graphics and system information.
- **v0.3:** PIT timer and interrupt-driven keyboard input.
- **v0.4:** Direct VGA, keyboard LEDs/extended keys and PIT uptime API.
- **v0.5:** HolyPython lexer/parser and inspectable 16-bit x86 assembly backend.
- **v1.0:** HolyPython program loader, graphical tools and expanded device drivers.

## License

The project is released under **The Unlicense**. See LICENSE.
