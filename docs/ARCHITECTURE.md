# HolyPython OS Architecture

## v0.3 Real Mode boot and interrupt flow

1. BIOS loads the first 512-byte sector at physical address 0x7C00.
2. The boot sector initializes a small stack and remembers the BIOS boot drive.
3. It reads the kernel using 1.44 MB floppy CHS geometry, with disk reset and retry on a failed sector.
4. The kernel is loaded at 1000:0000 and entered with a far jump.
5. The kernel initializes DS, ES, SS and SP while interrupts remain disabled.
6. The kernel saves and replaces IVT vector 08h, programs PIT channel 0, installs IVT vector 09h, then enables interrupts.
7. VGA Mode 13h and the 16-color palette are initialized.
8. IRQ0 updates a 32-bit monotonic tick counter at approximately 100 Hz.
9. IRQ1 collects raw PS/2 Set-1 scan codes into a keyboard ring buffer.
10. Foreground code translates scan codes and feeds the command shell.

## PIT timer and IRQ0

The 8253/8254 PIT input clock is approximately 1,193,182 Hz. Channel 0 is programmed in mode 3 (square-wave generator) with divisor 11,932, producing approximately 100 interrupts per second.

The 32-bit timer counter is stored as two 16-bit words. IRQ0 increments the low word and carries into the high word. The timer read routine disables maskable interrupts only long enough to take an atomic DX:AX snapshot, then restores the caller's FLAGS.

The legacy BIOS timer vector is saved before INT 08h is replaced. At 100 Hz, calling the BIOS handler for every IRQ would make BIOS timekeeping run roughly 5.5 times too quickly. A fractional phase accumulator therefore chains the original BIOS INT 08h handler at approximately 18.206 Hz. On ticks that are not chained, the custom handler sends the master PIC its EOI directly. On chained ticks, the BIOS handler owns the EOI.

This implementation leaves the 8259 PIC in its BIOS legacy mapping. It does not remap IRQ vectors.

## PS/2 keyboard and IRQ1

The keyboard driver installs its handler at IVT vector 09h, the standard legacy IRQ1 vector. The handler reads port 60h, stores the scan-code byte in a 32-entry ring buffer, increments a drop counter if the buffer is full, sends EOI to the master PIC and returns with IRET.

The interrupt handler deliberately does not translate keys, print text or call BIOS functions. Foreground code consumes the queue and translates Set-1 scan codes to ASCII. The current translation layer handles:

- Alphabetic keys, digits and common punctuation.
- Left and right Shift make/break state.
- Caps Lock toggling without repeated toggles while the key is held.
- Enter and Backspace.
- E0 extended-key prefixes and the multi-byte Pause sequence are ignored safely.

The shell no longer calls BIOS INT 16h. The custom driver owns INT 09h while active, so BIOS keyboard-buffer services are not expected to receive the keystrokes.

The queue uses one empty slot to distinguish full from empty, so its usable capacity is 31 scan-code bytes. Its producer is the IRQ1 handler and its consumer is foreground code.

## PIC and interrupt policy

The kernel retains the PC/XT-compatible master-PIC vector mapping used by the BIOS: IRQ0 -> INT 08h and IRQ1 -> INT 09h. Initialization unmasks IRQ0 and IRQ1 while preserving the other master-PIC mask bits. No slave-PIC lines are enabled by this milestone.

Kernel initialization installs both vectors and programs the PIT while IF=0. STI is executed only after the handlers and queues are ready.

## Memory model

The kernel is loaded at segment 0x1000, physical address 0x10000. The binary is limited to 56 KiB, leaving the final 8 KiB of the 64 KiB segment as initial stack headroom. The stack starts near offset 0xFFFE.

This remains a deliberately simple Real Mode environment. There is no paging, virtual memory, protected-mode privilege separation, process isolation, heap allocator or user mode.

## Video

- Mode: VGA 13h
- Resolution: 320×200
- Framebuffer: physical address 0xA0000
- Pixel format: one byte per pixel
- System palette: DAC entries 0 through 15
- Drawing: clipped rectangle fill and bounds-checked pixel write
- Text: BIOS teletype output

## Known limitations

- BIOS and 1.44 MB floppy CHS geometry are assumed during boot.
- The keyboard driver targets the legacy PC/AT PS/2 controller and Set-1-compatible scan codes.
- No protected mode, paging, heap allocator, filesystem or USB driver.
- No custom PIT channel 1/2 services or scheduler.
- No keyboard LED control, international layout or full extended-key mapping yet.
- No native HolyC compiler in this milestone.
