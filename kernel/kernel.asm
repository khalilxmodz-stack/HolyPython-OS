BITS 16
ORG 0x0000

; The boot sector enters at 1000:0000.
jmp kernel_start

%include "graphics/vga.asm"
%include "kernel/timer.asm"
%include "kernel/keyboard.asm"
%include "kernel/shell.asm"
%include "kernel/fat12.asm"
%include "kernel/storage.asm"
%include "kernel/editor.asm"
%include "kernel/loader.asm"
%include "kernel/syscall.asm"

kernel_start:
    cli
    mov ax, cs
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0xFFFE
    cld

    mov byte [accent_color], 1

    ; Install both IRQ handlers and program the PIT before enabling IF.
    call timer_init
    call keyboard_init
    call hp_loader_init
    call hp_syscall_init
    sti

    call draw_screen
.main_loop:
    call shell_read_command
    call shell_execute
    jmp .main_loop

draw_screen:
    call set_video_mode
    call set_palette

    ; Full-screen background.
    xor ax, ax
    xor bx, bx
    mov cx, 320
    mov dx, 200
    xor si, si
    call fill_rect

    ; Header and framed content area.
    xor ax, ax
    xor bx, bx
    mov cx, 320
    mov dx, 24
    xor si, si
    mov al, [accent_color]
    mov ah, 0
    mov si, ax
    call fill_rect

    mov ax, 8
    mov bx, 28
    mov cx, 304
    mov dx, 164
    mov si, 7
    call fill_rect

    mov ax, 10
    mov bx, 30
    mov cx, 300
    mov dx, 160
    xor si, si
    call fill_rect

    mov ax, 14
    mov bx, 38
    mov cx, 292
    mov dx, 18
    mov si, 1
    call fill_rect

    mov ax, 14
    mov bx, 60
    mov cx, 292
    mov dx, 1
    mov si, 7
    call fill_rect

    mov dh, 1
    mov dl, 2
    mov bl, 15
    mov si, title_text
    call print_at

    mov dh, 1
    mov dl, 31
    mov bl, 15
    mov si, version_text
    call print_at

    mov dh, 5
    mov dl, 3
    mov bl, 15
    mov si, welcome_text
    call print_at

    mov dh, 7
    mov dl, 3
    mov bl, 10
    mov si, boot_status_text
    call print_at

    mov dh, 8
    mov dl, 3
    mov bl, 15
    mov si, cpu_mode_text
    call print_at

    mov dh, 9
    mov dl, 3
    mov bl, 15
    mov si, video_mode_text
    call print_at

    mov dh, 10
    mov dl, 3
    mov bl, 15
    mov si, palette_text
    call print_at

    mov dh, 11
    mov dl, 3
    mov bl, 10
    mov si, irq_text
    call print_at

    mov dh, 13
    mov dl, 3
    mov bl, 14
    mov si, help_hint_text
    call print_at

    mov dh, 23
    mov dl, 2
    mov bl, 7
    mov si, footer_text
    call print_at
    ret

title_text db "HOLYPYTHON OS", 0
version_text db "v0.8-dev", 0
welcome_text db "WELCOME TO HOLYPYTHON OS", 0
boot_status_text db "BOOT STATUS : OK", 0
cpu_mode_text db "CPU MODE    : 16-BIT X86 REAL MODE", 0
video_mode_text db "DISPLAY     : VGA MODE 13H (320x200)", 0
palette_text db "PALETTE     : 16 SYSTEM COLORS", 0
irq_text db "VGA DIRECT / PIT 100HZ / PS2 IRQ1", 0
help_hint_text db "EDIT .HP SOURCE / CREATE COPY DELETE", 0
footer_text db "REAL MODE / HOLYPYTHON OS", 0
accent_color db 1
