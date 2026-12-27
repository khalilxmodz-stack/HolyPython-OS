; 8253/8254 PIT timer with BIOS-compatible IRQ0 chaining.
; Legacy PIC vector mapping remains IRQ0 -> INT 08h and IRQ1 -> INT 09h.

PIT_INPUT_HZ equ 1193182
PIT_TARGET_HZ equ 100
PIT_DIVISOR equ 11932

pit_init:
timer_init:
    push ax
    push dx
    push es
    xor ax, ax
    mov es, ax

    mov ax, [es:0x0020]
    mov [old_timer_vector], ax
    mov ax, [es:0x0022]
    mov [old_timer_vector + 2], ax

    mov ax, timer_irq_handler
    mov [es:0x0020], ax
    mov ax, cs
    mov [es:0x0022], ax

    mov word [timer_ticks], 0
    mov word [timer_ticks + 2], 0
    mov word [timer_seconds], 0
    mov word [timer_seconds + 2], 0
    mov word [timer_subsecond], 0
    mov word [bios_phase], 0

    in al, 0x21
    and al, 0xFC
    out 0x21, al

    ; Channel 0, low byte then high byte, mode 3, binary counting.
    mov al, 0x36
    out 0x43, al
    mov ax, PIT_DIVISOR
    out 0x40, al
    mov al, ah
    out 0x40, al

    pop es
    pop dx
    pop ax
    ret

; DX:AX = monotonic PIT interrupt count.
pit_get_ticks:
timer_read_ticks:
    pushf
    cli
    mov ax, [timer_ticks]
    mov dx, [timer_ticks + 2]
    popf
    ret

; DX:AX = whole seconds since pit_init.
pit_get_seconds:
timer_read_seconds:
    pushf
    cli
    mov ax, [timer_seconds]
    mov dx, [timer_seconds + 2]
    popf
    ret

; AX = sub-second tick within the current second (0..99).
timer_read_centiseconds:
    pushf
    cli
    mov ax, [timer_subsecond]
    popf
    ret

; Sleep for CX PIT ticks. CX=0 returns immediately; max interval is 65535 ticks.
pit_sleep_ticks:
    test cx, cx
    jz .sleep_done
    push bx
    mov bx, cx
    call timer_read_ticks
    mov [pit_sleep_start], ax
.sleep_loop:
    sti
    hlt
    call timer_read_ticks
    sub ax, [pit_sleep_start]
    cmp ax, bx
    jb .sleep_loop
    pop bx
.sleep_done:
    ret

timer_irq_handler:
    push ax
    push ds
    mov ax, cs
    mov ds, ax

    inc word [timer_ticks]
    jnz .no_tick_carry
    inc word [timer_ticks + 2]
.no_tick_carry:

    inc word [timer_subsecond]
    cmp word [timer_subsecond], 100
    jb .no_second
    mov word [timer_subsecond], 0
    inc word [timer_seconds]
    jnz .no_second
    inc word [timer_seconds + 2]
.no_second:

    ; Preserve BIOS 18.206 Hz timekeeping when PIT runs at 100 Hz.
    add word [bios_phase], 9103
    cmp word [bios_phase], 50000
    jb .acknowledge_pic
    sub word [bios_phase], 50000

    pop ds
    pop ax
    jmp far [cs:old_timer_vector]

.acknowledge_pic:
    mov al, 0x20
    out 0x20, al
    pop ds
    pop ax
    iret

old_timer_vector dd 0
timer_ticks dd 0
timer_seconds dd 0
timer_subsecond dw 0
bios_phase dw 0
pit_sleep_start dw 0
