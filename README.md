# HolyPython OS

**Think Low. Code Native. Run on Metal.**

HolyPython OS is an experimental 16-bit x86 operating-system project. The v0.2 development build boots through the legacy BIOS, enters a small Real Mode kernel, initializes VGA Mode 13h, installs a deliberately limited 16-color system palette, and provides a keyboard-driven command interface.

> **Current status:** v0.2 development foundation. The OS has a bootable BIOS image, basic VGA drawing primitives and a small shell. The HolyPython language specification is being drafted; a native compiler is not implemented yet.

## Current features

- 16-bit x86 BIOS boot sector.
- Kernel loaded from a 1.44 MB floppy image using BIOS CHS disk reads, with up to three attempts per sector.
- x86 Real Mode execution.
- VGA Mode 13h graphics at 320×200.
- Custom first-16-color VGA DAC palette.
- Bounds-checked rectangle drawing and a pixel primitive.
- BIOS text output helpers.
- Interactive BIOS keyboard command shell.
- **MEM** command using BIOS INT 12h to report conventional memory.
- GitHub Actions build for a bootable floppy image and El Torito ISO artifact.
- Structural validation of the floppy boot sector, ISO 9660 descriptor and El Torito boot catalog.

## Commands

| Command | Action |
| --- | --- |
| **HELP** | Show available commands |
| **ABOUT** | Show build and architecture information |
| **MEM** | Display BIOS-reported conventional memory |
| **CLS** | Redraw the system screen |
| **COLOR** | Cycle the header accent color |
| **REBOOT** | Reboot through BIOS |
| **HALT** | Halt the CPU |

Commands are case-insensitive.

## Build requirements

On Debian/Ubuntu, install NASM, xorriso, make and Python 3:

    sudo apt-get update
    sudo apt-get install -y nasm xorriso make python3

Build both images:

    make clean
    make all
    make check

Output files:

- **build/HolyPythonOS.img** — 1.44 MB BIOS floppy image.
- **build/HolyPythonOS.iso** — ISO with an El Torito floppy-emulation boot image.

Build only the raw floppy image:

    make image

The kernel is limited to 56 KiB. Its load segment is 64 KiB, and the remaining 8 KiB is reserved as initial stack headroom so that the kernel cannot grow into the stack region unnoticed.

## Run with QEMU

Boot the floppy image:

    qemu-system-i386 -drive format=raw,file=build/HolyPythonOS.img,if=floppy

Or boot the ISO:

    qemu-system-i386 -cdrom build/HolyPythonOS.iso -boot d

## Architecture notes

This milestone intentionally uses **Real Mode** to match the retro 16-bit design. Real Mode does not provide protected-mode privilege rings, process isolation, virtual memory, or memory protection. Kernel code therefore runs in an unrestricted environment; this is not a secure multi-user OS.

VGA Mode 13h exposes 256 palette entries. HolyPython OS configures the first 16 entries and restricts its own drawing/UI code to those 16 colors.

The **MEM** command reports conventional memory through BIOS INT 12h. It is not a complete physical-memory map and does not detect extended memory.

## Project layout

    boot/       BIOS boot sector
    kernel/     16-bit kernel entry and command shell
    graphics/   VGA mode, palette, drawing and text helpers
    holy/       HolyPython language design and future compiler
    docs/       Architecture, language and roadmap documents
    scripts/    Image creation and verification tools
    .github/    Continuous integration workflow

## Roadmap

- **v0.1:** BIOS boot, Real Mode kernel, VGA palette, command shell.
- **v0.2:** Safer BIOS reads, bounded graphics primitives and basic system information.
- **v0.3:** Keyboard abstraction, timer tick support, bitmap font and sprite routines.
- **v0.4:** HolyPython language specification, tokenizer and parser prototype.
- **v0.5:** Native x86 code generation and controlled program execution.
- **v1.0:** Integrated graphical environment and development tools.

The language/compiler milestones are future work. The current OS image does not claim to compile HolyPython programs.

## License

The project is released under **The Unlicense**. See [LICENSE](LICENSE).
