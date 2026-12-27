# HolyPython OS Architecture

## v0.2 development boot flow

1. BIOS loads the first 512-byte sector at physical address 0x7C00.
2. The boot sector initializes a small stack and remembers the BIOS boot drive.
3. It reads the kernel one sector at a time using 1.44 MB floppy CHS geometry. A failed read triggers a disk reset and up to two retries.
4. The kernel is loaded at 1000:0000 and entered with a far jump.
5. The kernel initializes segment registers and its stack.
6. The kernel selects VGA Mode 13h, writes the first 16 DAC palette entries and draws the interface.
7. BIOS keyboard services provide input to the command shell.
8. The MEM command calls BIOS INT 12h to query conventional memory.

## Memory model

The kernel is loaded at segment 0x1000, physical address 0x10000. The kernel binary is limited to 56 KiB so the final 8 KiB of the 64 KiB segment remains available as initial stack headroom. The stack starts near offset 0xFFFE.

The loader accepts at most 112 sectors (56 KiB) and reads them with standard 1.44 MB floppy geometry. A build-time size check and a runtime image check both reject an empty or oversized kernel.

This is a deliberately simple Real Mode layout. There is no paging, virtual memory, protected-mode ring separation, or process isolation in this milestone.

## Video

- Mode: VGA 13h
- Resolution: 320×200
- Framebuffer: physical address 0xA0000
- Pixel format: one byte per pixel
- System palette: DAC entries 0 through 15 are initialized by the OS
- Drawing: clipped rectangle fill and bounds-checked pixel write
- Text: BIOS teletype output

Although Mode 13h supports 256 palette entries, the initial graphics API uses only color indices 0 through 15. Rectangle drawing clips dimensions against the screen edges, rejects empty/out-of-range origins and masks colors to the system palette.

## Keyboard

The initial shell uses BIOS interrupt INT 16h for blocking keyboard input. This keeps the current build small and avoids claiming that a custom IRQ/keyboard driver already exists. The shell supports uppercase normalization, backspace and a 30-character command buffer.

## System information

The MEM command uses BIOS INT 12h. It reports conventional memory in KiB only; it is not a substitute for an E820 memory map and does not report extended RAM.

## Known limitations

- BIOS and floppy CHS geometry are assumed during boot.
- No protected mode, paging, heap allocator or user mode.
- No filesystem or USB driver.
- No custom programmable interval timer service yet.
- No custom interrupt controller or hardware keyboard driver yet.
- No native HolyPython compiler in this milestone.
