# HolyPython OS Architecture

## v0.4 development boot flow

1. BIOS loads the first sector at physical address 0x7C00.
2. The bootloader uses legacy BIOS disk services to load the kernel at 1000:0000.
3. The kernel initializes segment registers and its stack with interrupts disabled.
4. The kernel saves/replaces IVT vector 08h, programs PIT channel 0, installs IVT vector 09h and enables interrupts.
5. The direct VGA driver programs the Sequencer, CRTC, Graphics Controller and Attribute Controller for Mode 13h.
6. The VGA DAC receives the first 16 system palette entries.
7. Text is rendered by the built-in 5×7 bitmap font into A000:0000. No BIOS video interrupt is used.
8. IRQ0 advances a monotonic tick counter at approximately 100 Hz and an uptime counter in whole seconds.
9. IRQ1 reads PS/2 scan-code bytes from port 60h and queues them for foreground translation.
10. Foreground code translates ASCII and extended key events. Lock-key LED commands are acknowledged through IRQ1.

## Direct VGA driver

The kernel does not call BIOS INT 10h to select video mode or print text.

- Resolution: 320×200.
- Mode: VGA Mode 13h programmed using indexed ports 3C2h, 3C4h/3C5h, 3D4h/3D5h, 3CEh/3CFh and 3C0h.
- Framebuffer: segment A000h, offset 0000h.
- Pixel format: one byte per pixel.
- Palette: first 16 DAC entries configured through ports 3C8h/3C9h.
- Text: built-in 5×7 column font, rendered as pixels; text cells are 8×8.
- Graphics: clipped rectangle fill and bounded pixel write.

The font table covers ASCII space through uppercase Z. Lowercase input is normalized to uppercase. Unsupported characters render as a question mark.

## PIT timer and API

PIT channel 0 is programmed in mode 3 with divisor 11,932 from an input clock near 1,193,182 Hz. This produces approximately 100 IRQ0 interrupts per second.

- **pit_init:** install IRQ0 and program channel 0.
- **pit_get_ticks:** return monotonic ticks as DX:AX.
- **pit_get_seconds:** return whole uptime seconds as DX:AX.
- **pit_sleep_ticks:** sleep for CX ticks (less than 65,536 ticks).
- **timer_read_centiseconds:** return the current 0..99 sub-second count in AX.

The seconds counter advances after each 100 PIT IRQs. It is uptime, not wall-clock time. The original BIOS INT 08h handler is chained fractionally at approximately 18.206 Hz so BIOS time-of-day is not accelerated by the 100 Hz PIT rate.

## PS/2 keyboard, IRQ1 and LEDs

The driver owns INT 09h and receives IRQ1 using the legacy master PIC mapping.

- IRQ1 reads port 60h and queues scan codes in a 32-byte ring buffer.
- ACK (FAh) and RESEND (FEh) replies are intercepted and signalled to foreground code.
- Foreground translation handles Set-1 make/break codes, left/right Shift, Ctrl and Alt, Caps Lock, Num Lock and Scroll Lock.
- Lock changes call the keyboard LED API, which sends command EDh and the LED bit mask, retrying RESEND up to three times.
- LED acknowledgement waits use IRQ1 plus PIT timeout. The IRQ handler does not busy-wait or call display services.
- keyboard_get_key returns AH=0 and AL=ASCII, or AH=1 and AL=an extended navigation/function key.
- keyboard_get_char filters extended events and returns ASCII to the basic command shell.
- E0 extended prefixes and the Pause sequence are handled separately.

The ring has 31 usable scan-code bytes because one slot distinguishes full from empty. A full queue increments keyboard_dropped.

## PIC and memory

The PIC retains the BIOS legacy mapping: IRQ0 -> INT 08h and IRQ1 -> INT 09h. Only master IRQ0 and IRQ1 are unmasked.

The kernel loads at segment 1000h and is limited to 56 KiB, leaving 8 KiB stack headroom in its 64 KiB segment.

Real Mode has no paging, virtual memory, process isolation or protected-mode privilege separation. This remains a single-kernel experiment.

## Remaining limitations

- Boot-time disk loading still uses BIOS INT 13h and assumes 1.44 MB floppy CHS geometry.
- MEM still uses BIOS INT 12h for conventional-memory reporting.
- Keyboard target is a legacy PS/2 controller with Set-1-compatible scan codes.
- International layouts and all rare scan sequences are not implemented.
- No filesystem, USB driver, scheduler or user mode.
- No native HolyPython compiler yet.
