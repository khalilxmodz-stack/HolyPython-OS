; IRQ1 PS/2 keyboard driver for legacy Set-1 scan codes.
; IRQ context reads port 60h and enqueues bytes or keyboard-command ACKs.
; Translation, modifiers and LED commands run in foreground code.

KEYBOARD_BUFFER_SIZE equ 32
KEYBOARD_BUFFER_MASK equ KEYBOARD_BUFFER_SIZE - 1

KEY_EVENT_EXTENDED equ 1
KEY_EXT_UP equ 1
KEY_EXT_DOWN equ 2
KEY_EXT_LEFT equ 3
KEY_EXT_RIGHT equ 4
KEY_EXT_HOME equ 5
KEY_EXT_END equ 6
KEY_EXT_INSERT equ 7
KEY_EXT_DELETE equ 8
KEY_EXT_PAGEUP equ 9
KEY_EXT_PAGEDOWN equ 10

keyboard_init:
    push ax
    push es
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
    mov byte [keyboard_ctrl_left], 0
    mov byte [keyboard_ctrl_right], 0
    mov byte [keyboard_alt_left], 0
    mov byte [keyboard_alt_right], 0
    mov byte [keyboard_caps_lock], 0
    mov byte [keyboard_num_lock], 0
    mov byte [keyboard_scroll_lock], 0
    mov byte [keyboard_caps_down], 0
    mov byte [keyboard_num_down], 0
    mov byte [keyboard_scroll_down], 0
    mov byte [keyboard_extended], 0
    mov byte [keyboard_pause_remaining], 0
    mov byte [keyboard_ack_pending], 0
    mov byte [keyboard_ack_ready], 0
    mov byte [keyboard_led_value], 0

    in al, 0x21
    and al, 0xFD
    out 0x21, al
    pop es
    pop ax
    ret

keyboard_irq_handler:
    push ax
    push bx
    push ds
    push es
    mov ax, cs
    mov ds, ax
    mov ax, 0x2000
    mov es, ax
    inc word [es:0x1FF0]
    in al, 0x60

    ; ACK/RESEND responses for LED commands are handled separately.
    cmp byte [keyboard_ack_pending], 0
    je .queue_scan_code
    cmp al, 0xFA
    je .ack_received
    cmp al, 0xFE
    je .resend_received

.queue_scan_code:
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
    jmp .send_eoi

.ack_received:
    mov byte [keyboard_ack_pending], 0
    mov byte [keyboard_ack_result], 0
    mov byte [keyboard_ack_ready], 1
    jmp .send_eoi

.resend_received:
    mov byte [keyboard_ack_pending], 0
    mov byte [keyboard_ack_result], 1
    mov byte [keyboard_ack_ready], 1

.send_eoi:
    mov al, 0x20
    out 0x20, al
    pop es
    pop ds
    pop bx
    pop ax
    iret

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

; Return AX: AH=0/AL=ASCII, or AH=1/AL=extended navigation/function key.
keyboard_get_key:
    push bx
    push dx
.next_scan:
    call keyboard_read_scancode
    cmp byte [keyboard_pause_remaining], 0
    je .check_prefix
    dec byte [keyboard_pause_remaining]
    jmp .next_scan

.check_prefix:
    cmp al, 0xE0
    je .extended_prefix
    cmp al, 0xE1
    je .pause_prefix
    mov dl, [keyboard_extended]
    mov byte [keyboard_extended], 0
    test dl, dl
    jnz .extended_code
    test al, 0x80
    jnz .normal_break
    jmp .normal_make

.extended_prefix:
    mov byte [keyboard_extended], 1
    jmp .next_scan
.pause_prefix:
    mov byte [keyboard_pause_remaining], 5
    jmp .next_scan

.normal_break:
    and al, 0x7F
    cmp al, 0x2A
    je .left_shift_up
    cmp al, 0x36
    je .right_shift_up
    cmp al, 0x1D
    je .left_ctrl_up
    cmp al, 0x38
    je .left_alt_up
    cmp al, 0x3A
    je .caps_key_up
    cmp al, 0x45
    je .num_key_up
    cmp al, 0x46
    je .scroll_key_up
    jmp .next_scan
.left_shift_up:
    mov byte [keyboard_shift_left], 0
    jmp .next_scan
.right_shift_up:
    mov byte [keyboard_shift_right], 0
    jmp .next_scan
.left_ctrl_up:
    mov byte [keyboard_ctrl_left], 0
    jmp .next_scan
.left_alt_up:
    mov byte [keyboard_alt_left], 0
    jmp .next_scan
.caps_key_up:
    mov byte [keyboard_caps_down], 0
    jmp .next_scan
.num_key_up:
    mov byte [keyboard_num_down], 0
    jmp .next_scan
.scroll_key_up:
    mov byte [keyboard_scroll_down], 0
    jmp .next_scan

.normal_make:
    cmp al, 0x2A
    je .left_shift_down
    cmp al, 0x36
    je .right_shift_down
    cmp al, 0x1D
    je .left_ctrl_down
    cmp al, 0x38
    je .left_alt_down
    cmp al, 0x3A
    je .caps_key_down
    cmp al, 0x45
    je .num_key_down
    cmp al, 0x46
    je .scroll_key_down

    ; F1-F10, F11 and F12 return raw make-code events.
    cmp al, 0x3B
    jb .normal_ascii
    cmp al, 0x44
    jbe .function_key
    cmp al, 0x57
    je .function_key
    cmp al, 0x58
    je .function_key

.normal_ascii:
    cmp al, 0x39
    ja .next_scan
    mov dl, [keyboard_shift_left]
    or dl, [keyboard_shift_right]
    cmp al, 0x10
    jb .punctuation_map
    cmp al, 0x19
    jbe .letter_map
    cmp al, 0x1E
    jb .punctuation_map
    cmp al, 0x26
    jbe .letter_map
    cmp al, 0x2C
    jb .punctuation_map
    cmp al, 0x32
    ja .punctuation_map
.letter_map:
    xor dl, [keyboard_caps_lock]
.punctuation_map:
    mov bx, keyboard_map_plain
    test dl, dl
    jz .translate
    mov bx, keyboard_map_shift
.translate:
    xlatb
    test al, al
    jz .next_scan
    mov dl, [keyboard_ctrl_left]
    or dl, [keyboard_ctrl_right]
    test dl, dl
    jz .ascii_ready
    cmp al, 'a'
    jb .ctrl_upper
    cmp al, 'z'
    ja .ascii_ready
    sub al, 0x20
.ctrl_upper:
    cmp al, 'A'
    jb .ascii_ready
    cmp al, 'Z'
    ja .ascii_ready
    and al, 0x1F
.ascii_ready:
    xor ah, ah
    pop dx
    pop bx
    ret

.function_key:
    mov ah, KEY_EVENT_EXTENDED
    pop dx
    pop bx
    ret

.left_shift_down:
    mov byte [keyboard_shift_left], 1
    jmp .next_scan
.right_shift_down:
    mov byte [keyboard_shift_right], 1
    jmp .next_scan
.left_ctrl_down:
    mov byte [keyboard_ctrl_left], 1
    jmp .next_scan
.left_alt_down:
    mov byte [keyboard_alt_left], 1
    jmp .next_scan

.caps_key_down:
    cmp byte [keyboard_caps_down], 0
    jne .next_scan
    mov byte [keyboard_caps_down], 1
    xor byte [keyboard_caps_lock], 1
    call keyboard_update_leds
    jmp .next_scan
.num_key_down:
    cmp byte [keyboard_num_down], 0
    jne .next_scan
    mov byte [keyboard_num_down], 1
    xor byte [keyboard_num_lock], 1
    call keyboard_update_leds
    jmp .next_scan
.scroll_key_down:
    cmp byte [keyboard_scroll_down], 0
    jne .next_scan
    mov byte [keyboard_scroll_down], 1
    xor byte [keyboard_scroll_lock], 1
    call keyboard_update_leds
    jmp .next_scan

.extended_code:
    test al, 0x80
    jnz .extended_break
    cmp al, 0x1D
    je .right_ctrl_down
    cmp al, 0x38
    je .right_alt_down
    cmp al, 0x1C
    je .extended_enter
    cmp al, 0x35
    je .extended_slash
    cmp al, 0x48
    je .key_up
    cmp al, 0x50
    je .key_down
    cmp al, 0x4B
    je .key_left
    cmp al, 0x4D
    je .key_right
    cmp al, 0x47
    je .key_home
    cmp al, 0x4F
    je .key_end
    cmp al, 0x52
    je .key_insert
    cmp al, 0x53
    je .key_delete
    cmp al, 0x49
    je .key_pageup
    cmp al, 0x51
    je .key_pagedown
    jmp .next_scan
.extended_break:
    and al, 0x7F
    cmp al, 0x1D
    je .right_ctrl_up
    cmp al, 0x38
    je .right_alt_up
    jmp .next_scan
.right_ctrl_down:
    mov byte [keyboard_ctrl_right], 1
    jmp .next_scan
.right_alt_down:
    mov byte [keyboard_alt_right], 1
    jmp .next_scan
.right_ctrl_up:
    mov byte [keyboard_ctrl_right], 0
    jmp .next_scan
.right_alt_up:
    mov byte [keyboard_alt_right], 0
    jmp .next_scan
.extended_enter:
    mov al, 13
    xor ah, ah
    pop dx
    pop bx
    ret
.extended_slash:
    mov al, '/'
    xor ah, ah
    pop dx
    pop bx
    ret
.key_up:
    mov al, KEY_EXT_UP
    jmp .extended_return
.key_down:
    mov al, KEY_EXT_DOWN
    jmp .extended_return
.key_left:
    mov al, KEY_EXT_LEFT
    jmp .extended_return
.key_right:
    mov al, KEY_EXT_RIGHT
    jmp .extended_return
.key_home:
    mov al, KEY_EXT_HOME
    jmp .extended_return
.key_end:
    mov al, KEY_EXT_END
    jmp .extended_return
.key_insert:
    mov al, KEY_EXT_INSERT
    jmp .extended_return
.key_delete:
    mov al, KEY_EXT_DELETE
    jmp .extended_return
.key_pageup:
    mov al, KEY_EXT_PAGEUP
    jmp .extended_return
.key_pagedown:
    mov al, KEY_EXT_PAGEDOWN
.extended_return:
    mov ah, KEY_EVENT_EXTENDED
    pop dx
    pop bx
    ret

keyboard_get_char:
.char_wait:
    call keyboard_get_key
    test ah, ah
    jnz .char_wait
    ret

; AL LED bits: bit0 Scroll Lock, bit1 Num Lock, bit2 Caps Lock.
keyboard_set_leds:
    push ax
    push bx
    mov [keyboard_led_value], al
    mov al, 0xED
    call keyboard_send_led_byte
    jc .led_failed
    mov al, [keyboard_led_value]
    call keyboard_send_led_byte
    jc .led_failed
    clc
    jmp .led_done
.led_failed:
    stc
.led_done:
    pop bx
    pop ax
    ret

keyboard_update_leds:
    xor al, al
    cmp byte [keyboard_scroll_lock], 0
    je .num_led
    or al, 1
.num_led:
    cmp byte [keyboard_num_lock], 0
    je .caps_led
    or al, 2
.caps_led:
    cmp byte [keyboard_caps_lock], 0
    je .send_leds
    or al, 4
.send_leds:
    call keyboard_set_leds
    ret

; Send one command/data byte, retrying RESEND up to three times.
keyboard_send_led_byte:
    push bx
    mov [keyboard_tx_byte], al
    mov bl, 3
.retry_send:
    mov cx, 0xFFFF
.wait_input_empty:
    in al, 0x64
    test al, 2
    jz .input_empty
    loop .wait_input_empty
    jmp .send_failed
.input_empty:
    pushf
    cli
    mov byte [keyboard_ack_ready], 0
    mov byte [keyboard_ack_pending], 1
    mov al, [keyboard_tx_byte]
    out 0x60, al
    popf
    call keyboard_wait_ack
    cmp al, 0
    je .send_ok
    cmp al, 1
    jne .send_failed
    dec bl
    jnz .retry_send
    jmp .send_failed
.send_ok:
    clc
    pop bx
    ret
.send_failed:
    mov byte [keyboard_ack_pending], 0
    stc
    pop bx
    ret

; Wait approximately two seconds for IRQ1 to receive ACK/RESEND.
keyboard_wait_ack:
    call timer_read_ticks
    mov [keyboard_ack_start], ax
.wait_ack:
    cli
    cmp byte [keyboard_ack_ready], 0
    jne .ack_ready
    sti
    hlt
    call timer_read_ticks
    sub ax, [keyboard_ack_start]
    cmp ax, 200
    jb .wait_ack
    mov byte [keyboard_ack_pending], 0
    mov al, 2
    ret
.ack_ready:
    mov al, [keyboard_ack_result]
    mov byte [keyboard_ack_ready], 0
    sti
    ret

keyboard_map_plain:
    db 0,27
    db "1","2","3","4","5","6","7","8","9","0","-","="
    db 8,9
    db "q","w","e","r","t","y","u","i","o","p"
    db 91,93,13,0
    db "a","s","d","f","g","h","j","k","l"
    db 59,39,96,0,92
    db "z","x","c","v","b","n","m"
    db 44,46,47,0,0,0
    db " "

keyboard_map_shift:
    db 0,27
    db "!","@","#","$","%","^","&","*","(",")","_","+"
    db 8,9
    db "Q","W","E","R","T","Y","U","I","O","P"
    db 123,125,13,0
    db "A","S","D","F","G","H","J","K","L"
    db 58,34,126,0,124
    db "Z","X","C","V","B","N","M"
    db 60,62,63,0,0,0
    db " "

keyboard_buffer times KEYBOARD_BUFFER_SIZE db 0
keyboard_head db 0
keyboard_tail db 0
keyboard_dropped dw 0
keyboard_shift_left db 0
keyboard_shift_right db 0
keyboard_ctrl_left db 0
keyboard_ctrl_right db 0
keyboard_alt_left db 0
keyboard_alt_right db 0
keyboard_caps_lock db 0
keyboard_num_lock db 0
keyboard_scroll_lock db 0
keyboard_caps_down db 0
keyboard_num_down db 0
keyboard_scroll_down db 0
keyboard_extended db 0
keyboard_pause_remaining db 0
keyboard_ack_pending db 0
keyboard_ack_ready db 0
keyboard_ack_result db 0
keyboard_led_value db 0
keyboard_tx_byte db 0
keyboard_ack_start dw 0
