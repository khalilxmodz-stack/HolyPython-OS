# HolyPython OS Architecture

## v0.1 boot flow

1. BIOS loads the first 512-byte sector at physical address 0x7C00.
2. The boot sector initializes a small stack and remembers the BIOS boot drive.
3. It reads the kernel, one sector at a time, using 1.44 MB floppy CHS geometry.
4. The kernel is loaded at 1000:0000 and entered with a far jump.
5. The kernel initializes segment registers and its stack.
6. The kernel selects VGA Mode 13h, writes the first 16 DAC palette entries and draws the interface.
7. BIOS keyboard services provide input to the command shell.

## Memory model

The kernel is loaded at segment 0x1000, physical address 0x10000. The v0.1 build enforces a maximum kernel size of 64 KiB so that code and data remain inside this segment's 16-bit offset window. The stack is placed near offset 0xFFFE.

This is a deliberately simple Real Mode layout. There is no paging, virtual memory, protected-mode ring separation, or process isolation in v0.1.

## Video

- Mode: VGA 13h
- Resolution: 320×200
- Framebuffer: physical address 0xA0000
- Pixel format: one byte per pixel
- System palette: DAC entries 0 through 15 are initialized by the OS
- Drawing: direct framebuffer rectangle fill
- Text: BIOS teletype output

Although Mode 13h supports 256 palette entries, the initial graphics API uses only color indices 0 through 15.

## Keyboard

The initial shell uses BIOS interrupt INT 16h for blocking keyboard input. This keeps v0.1 small and avoids claiming that a custom IRQ/keyboard driver already exists.

## Known limitations

- BIOS and floppy CHS geometry are assumed during boot.
- No protected mode, paging, heap allocator or user mode.
- No filesystem or USB driver.
- No native HolyPython compiler in this milestone.
- No custom interrupt controller or hardware keyboard driver yet.
