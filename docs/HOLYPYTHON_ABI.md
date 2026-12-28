# HolyPython Kernel API ABI — v0.7

HolyPython programs are loaded into the kernel's 16-bit Real Mode segment at offset 0x8000. Program code and data therefore share the kernel's DS/CS segment. The stack remains the kernel stack at SS:SP near 1000:FFFE.

Standalone HPX calls use software interrupt INT 80h. DI contains the API ID; other registers carry the API arguments. INT 80h dispatches to the existing driver routines and returns with IRET. DI is reserved for the API ID and must be treated as clobbered. Unknown IDs return with CF set.

| ID | Source API | Arguments | Return / result |
| ---: | --- | --- | --- |
| 1 | hp_vga_set_mode | none | Direct VGA Mode 13h setup |
| 2 | hp_vga_set_palette | none | Programs first 16 VGA DAC colors |
| 3 | hp_vga_fill_rect | AX=x, BX=y, CX=width, DX=height, SI=color | Clipped rectangle fill |
| 4 | hp_vga_put_pixel | AX=x, BX=y, SI=color | Bounded pixel write |
| 5 | hp_vga_print_at | DH=row, DL=column, BL=foreground, DS:SI=NUL-terminated string | Draws 5×7 text in 8×8 cells |
| 6 | hp_pit_get_ticks | none | DX:AX monotonic ticks, approximately 100 Hz |
| 7 | hp_pit_get_seconds | none | DX:AX uptime seconds |
| 8 | hp_pit_sleep_ticks | CX=ticks | Sleeps for CX ticks; 0 returns; max 65535 |
| 9 | hp_keyboard_get_key | none | AH=0/AL=ASCII or AH=1/AL=extended code |
| 10 | hp_keyboard_get_char | none | Blocks until ASCII; returns character in AL |
| 11 | hp_keyboard_set_leds | AL=mask: bit0 Scroll, bit1 Num, bit2 Caps | CF clear on ACK; CF set on failure |

VGA geometry is 320×200 pixels and 40×25 text cells. Text strings passed to hp_vga_print_at are stored in the running program's data area, which shares the kernel segment.

## Calling convention and register effects

The API layer is intentionally thin. It does not marshal arguments, allocate stack frames or switch segments. The program owns all register values except documented return values, DI (system-call number), and any registers clobbered by the called kernel routine.

hp_vga_fill_rect preserves AX, BX, CX, DX, SI, DI and ES. hp_vga_put_pixel preserves AX, BX, DX, DI, ES and SI. hp_vga_print_at uses DS:SI as the string pointer and preserves the caller's general-purpose registers after rendering. PIT read functions return DX:AX; keyboard functions return AX; the LED function reports status in CF.

## Example

    proc main
        mov ax, 30
        mov bx, 40
        mov cx, 100
        mov dx, 30
        mov si, 4
        call hp_vga_fill_rect

        mov cx, 50
        call hp_pit_sleep_ticks
        call hp_keyboard_get_char
        ret
    endproc

## HPX0 disk container

The executable file starts with an 8-byte little-endian header:

| Offset | Width | Meaning |
| ---: | ---: | --- |
| 0 | 4 | ASCII signature HPX0 |
| 4 | 2 | Entry offset relative to load origin |
| 6 | 2 | Code size in bytes |

The FAT12 root directory stores one entry per HPX file. The loader follows the entry's FAT12 cluster chain and reads the complete file to CS:7FF8. This places the HPX0 header at CS:7FF8 and the assembled code at CS:8000. A 0x6000-byte maximum file size keeps the final sector below the reserved stack. Multiple 8.3-named HPX files can exist in the root directory.
