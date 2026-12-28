; HolyPython software interrupt API, INT 80h.
; DI contains the API number; all other documented API arguments remain in registers.
; The caller and kernel share the current Real Mode code/data segment.

HP_SYS_VGA_SET_MODE equ 1
HP_SYS_VGA_SET_PALETTE equ 2
HP_SYS_VGA_FILL_RECT equ 3
HP_SYS_VGA_PUT_PIXEL equ 4
HP_SYS_VGA_PRINT_AT equ 5
HP_SYS_PIT_GET_TICKS equ 6
HP_SYS_PIT_GET_SECONDS equ 7
HP_SYS_PIT_SLEEP_TICKS equ 8
HP_SYS_KEYBOARD_GET_KEY equ 9
HP_SYS_KEYBOARD_GET_CHAR equ 10
HP_SYS_KEYBOARD_SET_LEDS equ 11

hp_syscall_init:
    push ax
    push es
    xor ax, ax
    mov es, ax
    mov ax, hp_syscall_handler
    mov [es:0x0200], ax
    mov ax, cs
    mov [es:0x0202], ax

    ; Diagnostic: dump INT 80h IVT offset/segment bytes to QEMU debug port E9h.
    push ax
    push dx
    mov dx, 0x00E9
    mov ax, [es:0x0200]
    out dx, al
    mov al, ah
    out dx, al
    mov ax, [es:0x0202]
    out dx, al
    mov al, ah
    out dx, al
    pop dx
    pop ax
    push ax
    push dx
    mov dx, 0x00E9
    mov al, 'T'
    out dx, al
    pop dx
    pop ax
    pop es
    pop ax
    ret

hp_syscall_handler:
    push bp
    mov bp, sp
    push ax
    push dx
    mov dx, 0x00E9
    mov al, 'I'
    out dx, al
    pop dx
    pop ax

    cmp di, HP_SYS_VGA_SET_MODE
    je .vga_set_mode
    cmp di, HP_SYS_VGA_SET_PALETTE
    je .vga_set_palette
    cmp di, HP_SYS_VGA_FILL_RECT
    je .vga_fill_rect
    cmp di, HP_SYS_VGA_PUT_PIXEL
    je .vga_put_pixel
    cmp di, HP_SYS_VGA_PRINT_AT
    je .vga_print_at
    cmp di, HP_SYS_PIT_GET_TICKS
    je .pit_get_ticks
    cmp di, HP_SYS_PIT_GET_SECONDS
    je .pit_get_seconds
    cmp di, HP_SYS_PIT_SLEEP_TICKS
    je .pit_sleep_ticks
    cmp di, HP_SYS_KEYBOARD_GET_KEY
    je .keyboard_get_key
    cmp di, HP_SYS_KEYBOARD_GET_CHAR
    je .keyboard_get_char
    cmp di, HP_SYS_KEYBOARD_SET_LEDS
    je .keyboard_set_leds

    ; Unknown API: set CF in the saved FLAGS word, then return to the program.
    or word [ss:bp + 8], 1
    pop bp
    iret

.vga_set_mode:
    call set_video_mode
    jmp .return
.vga_set_palette:
    call set_palette
    jmp .return
.vga_fill_rect:
    push ax
    push dx
    mov dx, 0x00E9
    mov al, 'F'
    out dx, al
    pop dx
    pop ax
    call fill_rect
    push ax
    push dx
    mov dx, 0x00E9
    mov al, 'G'
    out dx, al
    pop dx
    pop ax
    jmp .return
.vga_put_pixel:
    call put_pixel
    jmp .return
.vga_print_at:
    call print_at
    jmp .return
.pit_get_ticks:
    call pit_get_ticks
    jmp .return
.pit_get_seconds:
    call pit_get_seconds
    jmp .return
.pit_sleep_ticks:
    call pit_sleep_ticks
    jmp .return
.keyboard_get_key:
    call keyboard_get_key
    jmp .return
.keyboard_get_char:
    call keyboard_get_char
    jmp .return
.keyboard_set_leds:
    call keyboard_set_leds
.return:
    push ax
    push dx
    mov dx, 0x00E9
    mov al, 'R'
    out dx, al
    pop dx
    pop ax
    pop bp
    iret
