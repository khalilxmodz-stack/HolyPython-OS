# HolyPython OS

**Think Low. Code Native. Run on Metal.**

HolyPython OS is an experimental 16-bit x86 operating-system project. The first milestone boots through the legacy BIOS, enters a small Real Mode kernel, initializes VGA Mode 13h, installs a deliberately limited 16-color system palette, and provides a keyboard-driven command interface.

> **Current status:** v0.1 foundation. This is a real-mode bootable prototype, not yet a complete operating system or a HolyPython native compiler.

## v0.1 features

- 16-bit x86 BIOS boot sector.
- Kernel loaded from a 1.44 MB floppy image using BIOS CHS disk reads.
- x86 Real Mode execution.
- VGA Mode 13h graphics at 320×200.
- Custom first-16-color VGA DAC palette.
- Rectangle drawing and BIOS text output helpers.
- Interactive BIOS keyboard command shell.
- GitHub Actions build for a bootable floppy image and ISO artifact.

## Commands

| Command | Action |
| --- | --- |
| **HELP** | Show available commands |
| **ABOUT** | Show build and architecture information |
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
- **build/HolyPythonOS.iso** — ISO with a floppy-emulation El Torito boot image.

Build only the raw floppy image:

    make image

## Run with QEMU

Boot the floppy image:

    qemu-system-i386 -drive format=raw,file=build/HolyPythonOS.img,if=floppy

Or boot the ISO:

    qemu-system-i386 -cdrom build/HolyPythonOS.iso -boot d

## Architecture notes

This milestone intentionally uses **Real Mode** to match the retro 16-bit design. Real Mode does not provide protected-mode privilege rings, process isolation, virtual memory, or memory protection. Kernel code therefore runs in an unrestricted environment; this is not a secure multi-user OS.

VGA Mode 13h exposes 256 palette entries. HolyPython OS configures the first 16 entries and restricts its own drawing/UI code to those 16 colors.

## Project layout

    boot/       BIOS boot sector
    kernel/     16-bit kernel entry and command shell
    graphics/   VGA mode, palette, drawing and text helpers
    holy/       HolyPython language work (planned)
    docs/       Architecture and roadmap documents
    scripts/    Image creation and verification tools
    .github/    Continuous integration workflow

## Roadmap

- **v0.1:** BIOS boot, Real Mode kernel, VGA palette, command shell.
- **v0.2:** Keyboard abstraction, timer tick support, structured interrupt handling.
- **v0.3:** More graphics primitives, sprites, bitmap font and double-buffer experiments.
- **v0.4:** HolyPython language specification, tokenizer and parser prototype.
- **v0.5:** Native x86 code generation and controlled execution model.
- **v1.0:** Integrated graphical environment and development tools.

The language/compiler milestones are future work. The current v0.1 image does not claim to compile HolyPython programs yet.

## License

MIT. See LICENSE.
