# HolyPython Kernel API ABI — v0.5

HolyPython v0.5 calls the kernel's existing 16-bit Real Mode routines. Exported hp_ names are direct near-jump aliases: they do not convert arguments, save additional registers, create stack frames or switch segments.

All APIs use a normal 16-bit near CALL and return with RET. The kernel enters the program with CS, DS, ES and SS set to the kernel segment. Keep DS as the kernel data segment.

## VGA

| API | Inputs | Notes |
| --- | --- | --- |
| hp_vga_set_mode | none | Programs the kernel 320×200 VGA Mode 13h directly. |
| hp_vga_set_palette | none | Programs the first 16 DAC palette entries. |
| hp_vga_fill_rect | AX=x, BX=y, CX=width, DX=height, SI=color | Clipped rectangle fill. Preserves AX, BX, CX, DX, SI, DI and ES. |
| hp_vga_put_pixel | AX=x, BX=y, SI=color | Ignores out-of-range coordinates. Preserves AX, BX, DX, DI, ES and SI. |
| hp_vga_print_at | DH=row, DL=column, BL=foreground, DS:SI=NUL-terminated string | Uses the 5×7 font and 8×8 text cells. |

fill_rect and put_pixel use pixel coordinates. print_at uses text-cell coordinates; the screen is 40 columns by 25 rows.

## PIT timer

| API | Inputs | Return / notes |
| --- | --- | --- |
| hp_pit_get_ticks | none | Returns monotonic ticks in DX:AX, approximately 100 ticks per second. |
| hp_pit_get_seconds | none | Returns uptime seconds in DX:AX since timer initialization. |
| hp_pit_sleep_ticks | CX=ticks | Sleeps for CX ticks; zero returns immediately; maximum interval is 65,535 ticks. |

Timer reads are atomic with respect to IRQ0. Uptime is not wall-clock time.

## PS/2 keyboard

| API | Inputs | Return / notes |
| --- | --- | --- |
| hp_keyboard_get_key | none | Blocks until an event. Returns AH=0, AL=ASCII or AH=1, AL=extended-key code. |
| hp_keyboard_get_char | none | Blocks until ASCII is available; returns the character in AL and AH=0. |
| hp_keyboard_set_leds | AL=mask | Bit 0 Scroll Lock, bit 1 Num Lock, bit 2 Caps Lock. Carry clear means ACK success; carry set means failure or timeout. |

hp_keyboard_get_key and hp_keyboard_get_char may block. Extended navigation codes are defined in kernel/keyboard.asm. Function-key events currently return their Set-1 make code in AL when AH=1.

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

The caller owns all register values and stack operations not explicitly performed by an API. This is not a general C calling convention.
