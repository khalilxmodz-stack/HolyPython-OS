; VGA Mode 13h helpers.
; The OS deliberately uses only palette entries 0..15.

set_video_mode:
    mov ax, 0x0013
    int 0x10
    ret

set_palette:
    push ax
    push cx
    push dx
    push si

    mov dx, 0x03C8
    xor al, al
    out dx, al
    inc dx
    mov si, palette_data
    mov cx, 48
.palette_loop:
    lodsb
    out dx, al
    loop .palette_loop

    pop si
    pop dx
    pop cx
    pop ax
    ret

; fill_rect input:
; AX=x, BX=y, CX=width, DX=height, SI=color (0..15).
; Rectangles are clipped to the 320x200 framebuffer.
fill_rect:
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push es

    mov [rect_x], ax
    mov [rect_y], bx
    mov [rect_width], cx
    mov [rect_height], dx

    mov ax, si
    and al, 0x0F
    mov [rect_color], al

    ; Reject empty rectangles and origins outside the screen.
    cmp word [rect_width], 0
    je .rect_done
    cmp word [rect_height], 0
    je .rect_done
    mov ax, [rect_x]
    cmp ax, 320
    jae .rect_done
    mov ax, [rect_y]
    cmp ax, 200
    jae .rect_done

    ; Clip width to 320-x.
    mov ax, 320
    sub ax, [rect_x]
    cmp word [rect_width], ax
    jbe .width_valid
    mov [rect_width], ax
.width_valid:

    ; Clip height to 200-y.
    mov ax, 200
    sub ax, [rect_y]
    cmp word [rect_height], ax
    jbe .height_valid
    mov [rect_height], ax
.height_valid:

    ; Offset = y*320 + x = y*256 + y*64 + x.
    mov ax, [rect_y]
    mov di, ax
    shl di, 6
    mov bx, ax
    shl bx, 8
    add di, bx
    add di, [rect_x]
    mov [rect_offset], di

    mov ax, 0xA000
    mov es, ax
.rect_row:
    mov di, [rect_offset]
    mov cx, [rect_width]
    mov al, [rect_color]
    rep stosb
    add word [rect_offset], 320
    dec word [rect_height]
    jnz .rect_row

.rect_done:
    pop es
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; put_pixel input:
; AX=x, BX=y, SI=color (0..15). Pixels outside the screen are ignored.
put_pixel:
    push ax
    push bx
    push dx
    push di
    push es

    cmp ax, 320
    jae .pixel_done
    cmp bx, 200
    jae .pixel_done

    ; Offset = y*320 + x.
    mov di, bx
    shl di, 6
    mov dx, bx
    shl dx, 8
    add di, dx
    add di, ax

    mov ax, 0xA000
    mov es, ax
    mov ax, si
    and al, 0x0F
    mov [es:di], al

.pixel_done:
    pop es
    pop di
    pop dx
    pop bx
    pop ax
    ret

; print_at input:
; DH=text row, DL=text column, BL=foreground color, DS:SI=zero-terminated string.
print_at:
    mov [print_row], dh
    mov [print_col], dl
    mov [print_color], bl

    push ax
    push bx
    push cx
    push dx
    push si

    mov ah, 0x02
    mov bh, 0
    mov dh, [print_row]
    mov dl, [print_col]
    int 0x10

    mov ah, 0x0E
    mov bh, 0
    mov bl, [print_color]
.print_loop:
    lodsb
    test al, al
    jz .print_done
    push si
    int 0x10
    pop si
    jmp .print_loop
.print_done:
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

palette_data:
    ; RGB values use the VGA DAC's 6-bit range (0..63).
    db 0, 0, 0
    db 0, 0, 42
    db 0, 42, 0
    db 0, 42, 42
    db 42, 0, 0
    db 42, 0, 42
    db 42, 21, 0
    db 42, 42, 42
    db 21, 21, 21
    db 21, 21, 63
    db 21, 63, 21
    db 21, 63, 63
    db 63, 21, 21
    db 63, 21, 63
    db 63, 63, 21
    db 63, 63, 63

rect_x dw 0
rect_y dw 0
rect_width dw 0
rect_height dw 0
rect_color db 0
rect_offset dw 0
print_row db 0
print_col db 0
print_color db 15
