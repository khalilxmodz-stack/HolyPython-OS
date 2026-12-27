; 8253/8254 PIT timer and BIOS IRQ0 chaining.
; The kernel runs in 16-bit x86 Real Mode with the legacy PIC mapping:
; IRQ0 -> INT 08h, IRQ1 -> INT 09h.

PIT_INPUT_HZ       equ 1193182
PIT_TARGET_HZ      equ 100
PIT_DIVISOR        equ 11932

; Install our IRQ0 handler while IF=0. The BIOS INT 08h handler is saved
; and chained at its original ~18.2 Hz rate to keep BIOS time-of-day correct.
timer_init:
    push ax
    push dx
    push es

    xor ax, ax
    mov es, ax

    ; Save the original INT 08h offset:segment from the Interrupt Vector Table.
    mov ax, [es:0x0020]
    mov [old_timer_vector], ax
    mov ax, [es:0x0022]
    mov [old_timer_vector + 2], ax

    ; Install timer_irq_handler as INT 08h.
    mov ax, timer_irq_handler
    mov [es:0x0020], ax
    mov ax, cs
    mov [es:0x0022], ax

    mov word [timer_ticks], 0
    mov word [timer_ticks + 2], 0
    mov word [bios_phase], 0

    ; Unmask only master-PIC IRQ0 and IRQ1; preserve all other mask bits.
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

; Return the monotonic PIT interrupt count in DX:AX.
; The snapshot is atomic with respect to IRQ0.
timer_read_ticks:
    pushf
    cli
    mov ax, [timer_ticks]
    mov dx, [timer_ticks + 2]
    popf
    ret

; IRQ0: count every PIT edge. Chain to the BIOS handler approximately
; 18.206 times per second; otherwise acknowledge the master PIC ourselves.
timer_irq_handler:
    push ax
    push ds

    mov ax, cs
    mov ds, ax

    inc word [timer_ticks]
    jnz .no_tick_carry
    inc word [timer_ticks + 2]
.no_tick_carry:

    ; 9103 / 50000 * 100 Hz = 18.206 BIOS ticks per second.
    ; This fractional accumulator prevents BIOS time from running 5.5x fast.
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
timer_ticks      dd 0
bios_phase       dw 0
