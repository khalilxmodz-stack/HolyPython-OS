; PS/2 keyboard IRQ1 driver for legacy Set-1 scan codes.
; IRQ1 only enqueues raw scan codes. Translation happens in foreground code.

KEYBOARD_BUFFER_SIZE equ 32
KEYBOARD_BUFFER_MASK equ KEYBOARD_BUFFER_SIZE - 1

keyboard_init:
    push ax
    push es

    ; Install our IRQ1 handler as INT 09h.
    xor ax, ax
    mov es, ax
    mov ax, keyboard_irq_handler
    mov [es:0x0024], ax
    mov ax, cs
    mov [es:0x0026], ax

    mov byte [keyboard_head], 0
    mov byte [keyboard_tail], 0
    mov word [keyboard_dropped], 0
    mov byte [keyboard_shift_left], 0
    mov byte [keyboard_shift_right], 0
    mov byte [keyboard_caps_lock], 0
    mov byte [keyboard_caps_down], 0
    mov byte [keyboard_extended], 0
    mov byte [keyboard_pause_remaining], 0

    ; Ensure IRQ1 is unmasked without changing other master-PIC lines.
    in al, 0x21
    and al, 0xFD
    out 0x21, al

    pop es
    pop ax
    ret

; IRQ1 handler. Read port 60h immediately to release the controller output
; buffer, queue the byte if space remains, then acknowledge the master PIC.
keyboard_irq_handler:
    push ax
    push bx
    push ds

    mov ax, cs
    mov ds, ax

    in al, 0x60

    ; next = (head + 1) & 31; head == tail means empty.
    mov bl, [keyboard_head]
    inc bl
    and bl, KEYBOARD_BUFFER_MASK
    cmp bl, [keyboard_tail]
    je .buffer_full

    xor bh, bh
    mov bl, [keyboard_head]
    mov [keyboard_buffer + bx], al

    inc byte [keyboard_head]
    and byte [keyboard_head], KEYBOARD_BUFFER_MASK
    jmp .send_eoi

.buffer_full:
    inc word [keyboard_dropped]

.send_eoi:
    mov al, 0x20
    out 0x20, al

    pop ds
    pop bx
    pop ax
    iret

; Wait for one raw scan code and return it in AL.
; Called from foreground code with interrupts enabled. STI followed by HLT
; makes the empty-queue sleep atomic against a keyboard interrupt.
keyboard_read_scancode:
    push bx

.wait_for_data:
    cli
    mov al, [keyboard_head]
    cmp al, [keyboard_tail]
    jne .have_data

    sti
    hlt
    jmp .wait_for_data

.have_data:
    xor bx, bx
    mov bl, [keyboard_tail]
    mov al, [keyboard_buffer + bx]

    inc byte [keyboard_tail]
    and byte [keyboard_tail], KEYBOARD_BUFFER_MASK

    sti
    pop bx
    ret

; Wait for a translated ASCII character and return it in AL.
; Supports letters, digits, common punctuation, Enter and Backspace.
; Shift and Caps Lock state are maintained here, outside interrupt context.
keyboard_get_char:
    push bx
    push dx

.next_scan_code:
    call keyboard_read_scancode

    ; Consume the five trailing bytes of the multi-byte Pause sequence
    ; before interpreting embedded E1h/E0h bytes as new prefixes.
    cmp byte [keyboard_pause_remaining], 0
    je .check_prefix
    dec byte [keyboard_pause_remaining]
    jmp .next_scan_code

.check_prefix:
    cmp al, 0xE0
    je .extended_prefix
    cmp al, 0xE1
    je .pause_prefix

.check_extended:
    cmp byte [keyboard_extended], 0
    je .check_break
    mov byte [keyboard_extended], 0
    jmp .next_scan_code

.extended_prefix:
    mov byte [keyboard_extended], 1
    jmp .next_scan_code

.pause_prefix:
    ; Set-1 Pause key sends five more bytes after E1h.
    mov byte [keyboard_pause_remaining], 5
    jmp .next_scan_code

.check_break:
    test al, 0x80
    jz .make_code

    and al, 0x7F
    cmp al, 0x2A
    je .left_shift_up
    cmp al, 0x36
    je .right_shift_up
    cmp al, 0x3A
    je .caps_key_up
    jmp .next_scan_code

.left_shift_up:
    mov byte [keyboard_shift_left], 0
    jmp .next_scan_code

.right_shift_up:
    mov byte [keyboard_shift_right], 0
    jmp .next_scan_code

.caps_key_up:
    mov byte [keyboard_caps_down], 0
    jmp .next_scan_code

.make_code:
    cmp al, 0x2A
    je .left_shift_down
    cmp al, 0x36
    je .right_shift_down
    cmp al, 0x3A
    je .caps_key_down

    ; The lookup tables contain exactly 3Ah entries (00h..39h).
    ; Ignore function and other scan codes outside that range.
    cmp al, 0x39
    ja .next_scan_code

    ; Decide whether this key is a letter. Caps Lock affects letters only.
    mov dl, [keyboard_shift_left]
    or dl, [keyboard_shift_right]

    cmp al, 0x10
    jb .punctuation_key
    cmp al, 0x19
    jbe .letter_key
    cmp al, 0x1E
    jb .punctuation_key
    cmp al, 0x26
    jbe .letter_key
    cmp al, 0x2C
    jb .punctuation_key
    cmp al, 0x32
    ja .punctuation_key

.letter_key:
    xor dl, [keyboard_caps_lock]
    jmp .select_map

.punctuation_key:
    ; For punctuation, Shift alone selects the shifted map.
    jmp .select_map

.select_map:
    mov bx, keyboard_map_plain
    test dl, dl
    jz .translate
    mov bx, keyboard_map_shift

.translate:
    xlatb
    test al, al
    jz .next_scan_code

    pop dx
    pop bx
    ret

.left_shift_down:
    mov byte [keyboard_shift_left], 1
    jmp .next_scan_code

.right_shift_down:
    mov byte [keyboard_shift_right], 1
    jmp .next_scan_code

.caps_key_down:
    cmp byte [keyboard_caps_down], 0
    jne .next_scan_code
    mov byte [keyboard_caps_down], 1
    xor byte [keyboard_caps_lock], 1
    jmp .next_scan_code

; Set-1 make-code lookup tables for scan codes 00h..39h.
; Zero means the key has no ASCII representation in this driver.
keyboard_map_plain:
    db 0, 27
    db "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "="
    db 8, 9
    db "q", "w", "e", "r", "t", "y", "u", "i", "o", "p"
    db 91, 93, 13, 0
    db "a", "s", "d", "f", "g", "h", "j", "k", "l"
    db 59, 39, 96, 0, 92
    db "z", "x", "c", "v", "b", "n", "m"
    db 44, 46, 47, 0, 0, 0
    db " "

keyboard_map_shift:
    db 0, 27
    db "!", "@", "#", "$", "%", "^", "&", "*", "(", ")", "_", "+"
    db 8, 9
    db "Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P"
    db 123, 125, 13, 0
    db "A", "S", "D", "F", "G", "H", "J", "K", "L"
    db 58, 34, 126, 0, 124
    db "Z", "X", "C", "V", "B", "N", "M"
    db 60, 62, 63, 0, 0, 0
    db " "

keyboard_buffer times KEYBOARD_BUFFER_SIZE db 0
keyboard_head db 0
keyboard_tail db 0
keyboard_dropped dw 0
keyboard_shift_left db 0
keyboard_shift_right db 0
keyboard_caps_lock db 0
keyboard_caps_down db 0
keyboard_extended db 0
keyboard_pause_remaining db 0
