; Direct VGA Mode 13h driver. No BIOS video interrupts are used.
; 320x200 framebuffer at A000:0000; system UI uses colors 0..15.

set_video_mode:
    push ax
    push cx
    push dx
    push si

    mov dx, 0x03C2
    mov al, 0x63
    out dx, al

    ; Synchronous sequencer reset.
    mov dx, 0x03C4
    mov ax, 0x0100
    out dx, ax

    mov si, vga_sequencer
    mov cx, 5
    mov dx, 0x03C4
.seq_loop:
    lodsb
    out dx, al
    inc dx
    lodsb
    out dx, al
    dec dx
    loop .seq_loop

    ; Unlock CRTC registers 00h..07h before changing horizontal/vertical timing.
    mov dx, 0x03D4
    mov al, 0x11
    out dx, al
    inc dx
    in al, dx
    and al, 0x7F
    out dx, al

    ; CRTC registers 00h..18h.
    mov si, vga_crtc
    mov cx, 25
    mov dx, 0x03D4
.crtc_loop:
    lodsb
    out dx, al
    inc dx
    lodsb
    out dx, al
    dec dx
    loop .crtc_loop

    ; Graphics controller registers 00h..08h.
    mov si, vga_graphics
    mov cx, 9
    mov dx, 0x03CE
.gc_loop:
    lodsb
    out dx, al
    inc dx
    lodsb
    out dx, al
    dec dx
    loop .gc_loop

    ; Attribute controller registers. Status read resets its flip-flop.
    mov dx, 0x03DA
    in al, dx
    mov si, vga_attribute
    mov cx, 21
    mov dx, 0x03C0
.ac_loop:
    lodsb
    out dx, al
    lodsb
    out dx, al
    loop .ac_loop

    ; Enable display output.
    mov dx, 0x03DA
    in al, dx
    mov dx, 0x03C0
    mov al, 0x20
    out dx, al

    ; Release sequencer reset.
    mov dx, 0x03C4
    mov ax, 0x0300
    out dx, ax

    pop si
    pop dx
    pop cx
    pop ax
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

; fill_rect input: AX=x, BX=y, CX=width, DX=height, SI=color (0..15).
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

    mov ax, 320
    sub ax, [rect_x]
    cmp word [rect_width], ax
    jbe .width_valid
    mov [rect_width], ax
.width_valid:
    mov ax, 200
    sub ax, [rect_y]
    cmp word [rect_height], ax
    jbe .height_valid
    mov [rect_height], ax
.height_valid:

    ; Offset = y*320 + x.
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

; put_pixel input: AX=x, BX=y, SI=color (0..15).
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

; print_at input: DH=row, DL=column, BL=foreground color, DS:SI=string.
; Built-in 5x7 bitmap font, 8x8-pixel character cells.
print_at:
    mov [print_row], dh
    mov [print_col], dl
    mov [print_color], bl
    mov [print_color_word], bl
    mov byte [print_color_word + 1], 0
    push ax
    push bx
    push cx
    push dx
    push si
    push di

    xor ax, ax
    mov al, [print_col]
    shl ax, 3
    mov [text_x], ax
    xor ax, ax
    mov al, [print_row]
    shl ax, 3
    mov [text_y], ax

.print_loop:
    lodsb
    test al, al
    jz .print_done
    push si

    ; Lowercase characters map to the uppercase glyph set.
    cmp al, 'a'
    jb .uppercase_ready
    cmp al, 'z'
    ja .uppercase_ready
    sub al, 0x20
.uppercase_ready:
    cmp al, 32
    jb .use_question
    cmp al, 90
    jbe .font_index
.use_question:
    mov al, '?'
.font_index:
    sub al, 32
    xor ah, ah
    mov bx, ax
    shl ax, 2
    add ax, bx
    mov di, font5x7
    add di, ax

    mov byte [glyph_col], 0
.glyph_column:
    mov al, [di]
    mov [glyph_bits], al
    mov byte [glyph_row], 0
.glyph_scanline:
    test byte [glyph_bits], 1
    jz .pixel_skipped

    mov ax, [text_x]
    xor bx, bx
    mov bl, [glyph_col]
    add ax, bx
    mov bx, [text_y]
    xor dx, dx
    mov dl, [glyph_row]
    add bx, dx
    mov si, [print_color_word]
    call put_pixel

.pixel_skipped:
    shr byte [glyph_bits], 1
    inc byte [glyph_row]
    cmp byte [glyph_row], 7
    jb .glyph_scanline
    inc di
    inc byte [glyph_col]
    cmp byte [glyph_col], 5
    jb .glyph_column

    add word [text_x], 8
    pop si
    jmp .print_loop

.print_done:
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

vga_sequencer:
    db 0x00, 0x03, 0x01, 0x01, 0x02, 0x0F, 0x03, 0x00, 0x04, 0x0E

vga_crtc:
    db 0x00,0x5F, 0x01,0x4F, 0x02,0x50, 0x03,0x82, 0x04,0x54
    db 0x05,0x80, 0x06,0xBF, 0x07,0x1F, 0x08,0x00, 0x09,0x41
    db 0x0A,0x00, 0x0B,0x00, 0x0C,0x00, 0x0D,0x00, 0x0E,0x00
    db 0x0F,0x00, 0x10,0x9C, 0x11,0x8E, 0x12,0x8F, 0x13,0x28
    db 0x14,0x40, 0x15,0x96, 0x16,0xB9, 0x17,0xA3, 0x18,0xFF

vga_graphics:
    db 0x00,0x00, 0x01,0x00, 0x02,0x00, 0x03,0x00, 0x04,0x00
    db 0x05,0x40, 0x06,0x05, 0x07,0x0F, 0x08,0xFF

vga_attribute:
    db 0x00,0x00, 0x01,0x01, 0x02,0x02, 0x03,0x03, 0x04,0x04
    db 0x05,0x05, 0x06,0x06, 0x07,0x07, 0x08,0x08, 0x09,0x09
    db 0x0A,0x0A, 0x0B,0x0B, 0x0C,0x0C, 0x0D,0x0D, 0x0E,0x0E
    db 0x0F,0x0F, 0x10,0x41, 0x11,0x00, 0x12,0x0F, 0x13,0x00, 0x14,0x00

palette_data:
    db 0,0,0, 0,0,42, 0,42,0, 0,42,42
    db 42,0,0, 42,0,42, 42,21,0, 42,42,42
    db 21,21,21, 21,21,63, 21,63,21, 21,63,63
    db 63,21,21, 63,21,63, 63,63,21, 63,63,63

%include "graphics/font5x7.asm"

rect_x dw 0
rect_y dw 0
rect_width dw 0
rect_height dw 0
rect_color db 0
rect_offset dw 0
print_row db 0
print_col db 0
print_color db 15
print_color_word dw 15
text_x dw 0
text_y dw 0
glyph_col db 0
glyph_row db 0
glyph_bits db 0
