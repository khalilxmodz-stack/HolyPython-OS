# HolyPython OS

**Think Low. Code Native. Run on Metal.**

HolyPython OS is an experimental 16-bit x86 operating-system project. The v0.3 development build boots through the legacy BIOS, enters a Real Mode kernel, initializes VGA Mode 13h and installs a 100 Hz PIT timer plus an interrupt-driven PS/2 keyboard input path.

> **Current status:** v0.3 development foundation. The kernel now uses IRQ0 for timer ticks and IRQ1 for keyboard scan-code collection. HolyC is the planned low-level systems language for the project; its design is separate from the kernel implementation and its compiler is not yet implemented.

## Current kernel features

- 16-bit x86 BIOS boot sector and Real Mode kernel.
- Kernel loaded from a 1.44 MB floppy image using BIOS CHS disk reads, with up to three attempts per sector.
- VGA Mode 13h graphics at 320×200 with a custom 16-color system palette.
- Bounds-checked rectangle drawing and a pixel primitive.
- 8253/8254 PIT channel 0 programmed for approximately 100 timer interrupts per second.
- IRQ0 timer counter with an atomic 32-bit tick read.
- Original BIOS INT 08h timer handler chained at approximately 18.206 Hz to preserve BIOS time-of-day behavior.
- IRQ1 PS/2 keyboard handler using the default legacy PIC/IVT mapping.
- 32-byte keyboard ring buffer, Set-1 scan-code translation, Shift and Caps Lock tracking, Backspace and Enter.
- Shell command input no longer depends on BIOS INT 16h.
- GitHub Actions build for a bootable floppy image and El Torito ISO artifact.
- Structural validation of the floppy boot sector, ISO 9660 descriptor and El Torito boot catalog.

## Shell commands

| Command | Action |
| --- | --- |
| **HELP** | Show available commands |
| **ABOUT** | Show architecture and interrupt information |
| **MEM** | Display BIOS-reported conventional memory |
| **TICKS** | Display the 100 Hz PIT tick counter |
| **CLS** | Redraw the system screen |
| **COLOR** | Cycle the header accent color |
| **REBOOT** | Reboot through BIOS |
| **HALT** | Halt the CPU |

Commands are case-insensitive.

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

The kernel is limited to 56 KiB. The remaining 8 KiB of its 64 KiB load segment is reserved as initial stack headroom.

## Run with QEMU

    qemu-system-i386 -drive format=raw,file=build/HolyPythonOS.img,if=floppy

Or:

    qemu-system-i386 -cdrom build/HolyPythonOS.iso -boot d

Use the **TICKS** command to confirm that the kernel's 100 Hz counter advances. Type on the emulated keyboard to exercise the IRQ1 input path and shell translation.

## Interrupt and hardware model

This milestone keeps the legacy Real Mode PIC mapping: IRQ0 is delivered through INT 08h and IRQ1 through INT 09h. The PIC is not remapped. The timer handler saves and chains the original BIOS timer vector on a fractional schedule so BIOS timekeeping is not accidentally accelerated by the faster PIT rate.

The keyboard IRQ handler consumes scan-code bytes from port 60h and places them in a bounded ring buffer. ASCII translation and modifier handling run in foreground code, not inside the interrupt handler. The keyboard handler owns INT 09h while this driver is active; BIOS INT 16h keyboard services are not used by the shell.

Real Mode does not provide protected-mode privilege rings, process isolation, virtual memory or memory protection. This remains an experimental single-kernel environment.

## HolyC language direction

HolyC is intended to be a project-specific, assembly-oriented systems language. Its syntax will favor Intel-style instructions, explicit registers, labels, memory operands and segment:offset addressing. The programmer chooses memory addresses and data layout; the language will not insert garbage collection, hidden heap allocation or automatic memory management.

See [the HolyC design draft](docs/HOLYC_LANGUAGE.md). HolyC is a custom language design for this project, not the TempleOS HolyC implementation.

## Project layout

    boot/       BIOS boot sector
    kernel/     Real Mode kernel, PIT and keyboard IRQ drivers
    graphics/   VGA mode, palette, drawing and text helpers
    holy/       HolyC language and future compiler
    docs/       Architecture, language and roadmap documents
    scripts/    Image creation and verification tools
    .github/    Continuous integration workflow

## Roadmap

- **v0.1:** BIOS boot, Real Mode kernel, VGA palette and command shell.
- **v0.2:** Safer BIOS reads, bounded graphics primitives and basic system information.
- **v0.3:** PIT timer and interrupt-driven keyboard input.
- **v0.4:** HolyC grammar, tokenizer and parser prototype.
- **v0.5:** Native 16-bit x86 code generation and controlled program execution.
- **v1.0:** Integrated graphical environment and development tools.

## License

The project is released under **The Unlicense**. See [LICENSE](LICENSE).
