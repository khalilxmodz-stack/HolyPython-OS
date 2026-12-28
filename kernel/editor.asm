; Resident HolyPython source editor. Ctrl+S writes .HP to FAT12; Escape exits.
HP_EDITOR_MAX equ 0x1800

hp_editor_run:
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push es
    mov ax, [fat12_work_size]
    cmp ax, HP_EDITOR_MAX
    ja .too_large
    mov [hp_editor_length], ax
    mov [hp_editor_cursor], ax
    mov byte [hp_editor_dirty], 0
    mov byte [hp_editor_saved], 0
    mov bx, HP_WORK_SEG
    mov es, bx
    mov word [es:0x1FF0], 0
    mov word [es:0x1FF2], 0
    mov word [es:0x1FF4], 0
    mov word [es:0x1FF6], 0
    mov word [es:0x1FF8], 0xED17
    mov word [es:0x1FFA], 0
    mov bx, ax
    mov byte [es:bx], 0
    call hp_editor_render
    mov word [es:0x1FFA], 0xBEEF
.input:
    call keyboard_get_key
    push ax
    mov ax, HP_WORK_SEG
    mov es, ax
    inc word [es:0x1FF2]
    pop ax
    mov [es:0x1FF4], ax
    test ah, ah
    jnz .extended
    cmp al, 27
    je .exit
    cmp al, 19
    je .save
    cmp al, 8
    je .backspace
    cmp al, 13
    je .newline
    cmp al, 32
    jb .input
    cmp al, 126
    ja .input
    call hp_editor_insert
    call hp_editor_render
    jmp .input
.extended:
    cmp al, KEY_EXT_LEFT
    je .left
    cmp al, KEY_EXT_RIGHT
    je .right
    cmp al, KEY_EXT_HOME
    je .home
    cmp al, KEY_EXT_END
    je .end
    cmp al, KEY_EXT_DELETE
    je .delete
    jmp .input
.left:
    cmp word [hp_editor_cursor], 0
    je .input
    dec word [hp_editor_cursor]
    call hp_editor_render
    jmp .input
.right:
    mov ax, [hp_editor_cursor]
    cmp ax, [hp_editor_length]
    jae .input
    inc word [hp_editor_cursor]
    call hp_editor_render
    jmp .input
.home:
    mov ax, HP_WORK_SEG
    mov es, ax
    mov ax, [hp_editor_cursor]
    mov [hp_editor_scan], ax
.find_line_start:
    cmp word [hp_editor_scan], 0
    je .home_set
    mov bx, [hp_editor_scan]
    dec bx
    cmp byte [es:bx], 10
    je .home_set
    dec word [hp_editor_scan]
    jmp .find_line_start
.home_set:
    mov ax, [hp_editor_scan]
    mov [hp_editor_cursor], ax
    call hp_editor_render
    jmp .input
.end:
    mov ax, HP_WORK_SEG
    mov es, ax
    mov bx, [hp_editor_cursor]
.find_line_end:
    cmp bx, [hp_editor_length]
    jae .end_set
    cmp byte [es:bx], 10
    je .end_set
    inc bx
    jmp .find_line_end
.end_set:
    mov [hp_editor_cursor], bx
    call hp_editor_render
    jmp .input
.backspace:
    cmp word [hp_editor_cursor], 0
    je .input
    mov ax, [hp_editor_cursor]
    mov [hp_editor_shift_src], ax
    dec ax
    mov [hp_editor_shift_dst], ax
    mov ax, [hp_editor_length]
    sub ax, [hp_editor_cursor]
    inc ax
    mov [hp_editor_shift_count], ax
    call hp_editor_shift_left
    dec word [hp_editor_cursor]
    dec word [hp_editor_length]
    mov byte [hp_editor_dirty], 1
    mov byte [hp_editor_saved], 0
    call hp_editor_render
    jmp .input
.delete:
    mov ax, [hp_editor_cursor]
    cmp ax, [hp_editor_length]
    jae .input
    inc ax
    mov [hp_editor_shift_src], ax
    mov ax, [hp_editor_cursor]
    mov [hp_editor_shift_dst], ax
    mov ax, [hp_editor_length]
    sub ax, [hp_editor_cursor]
    mov [hp_editor_shift_count], ax
    call hp_editor_shift_left
    dec word [hp_editor_length]
    mov byte [hp_editor_dirty], 1
    mov byte [hp_editor_saved], 0
    call hp_editor_render
    jmp .input
.newline:
    mov al, 13
    call hp_editor_insert
    mov al, 10
    call hp_editor_insert
    call hp_editor_render
    jmp .input
.save:
    mov ax, [hp_editor_length]
    mov [fat12_work_size], ax
    call fat12_store_work_file
    jc .save_failed
    mov byte [hp_editor_dirty], 0
    mov byte [hp_editor_saved], 1
    call hp_editor_render
    jmp .input
.save_failed:
    mov byte [hp_editor_saved], 2
    call hp_editor_render
    jmp .input
.exit:
    pop es
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    clc
    ret
.too_large:
    pop es
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    stc
    ret

hp_editor_insert:
    cmp word [hp_editor_length], HP_EDITOR_MAX
    jae .done
    mov [hp_editor_insert_byte], al
    mov ax, HP_WORK_SEG
    mov es, ax
    mov bx, [hp_editor_length]
.shift_right:
    cmp bx, [hp_editor_cursor]
    jb .insert_byte
    mov si, bx
    mov di, bx
    inc di
    mov al, [es:si]
    mov [es:di], al
    cmp bx, [hp_editor_cursor]
    je .insert_byte
    dec bx
    jmp .shift_right
.insert_byte:
    mov di, [hp_editor_cursor]
    mov al, [hp_editor_insert_byte]
    mov [es:di], al
    mov byte [hp_editor_saved], 0
    inc word [hp_editor_cursor]
    inc word [hp_editor_length]
    mov di, [hp_editor_length]
    mov byte [es:di], 0
    mov byte [hp_editor_dirty], 1
.done:
    ret

hp_editor_shift_left:
    mov ax, HP_WORK_SEG
    mov es, ax
    mov si, [hp_editor_shift_src]
    mov di, [hp_editor_shift_dst]
    mov cx, [hp_editor_shift_count]
    jcxz .done
.copy:
    mov al, [es:si]
    mov [es:di], al
    inc si
    inc di
    loop .copy
.done:
    ret

hp_editor_render:
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    call draw_screen
    mov ax, 8
    mov bx, 32
    mov cx, 304
    mov dx, 152
    xor si, si
    call fill_rect
    mov dh, 4
    mov dl, 2
    mov bl, 14
    mov si, hp_editor_title
    call print_at
    mov dh, 22
    mov dl, 2
    mov bl, 10
    mov si, hp_editor_help
    call print_at

    mov ax, HP_WORK_SEG
    mov es, ax
    mov word [hp_editor_scan], 0
    mov word [hp_editor_row], 0
    mov word [hp_editor_col], 0
.cursor_scan:
    mov ax, [hp_editor_scan]
    cmp ax, [hp_editor_cursor]
    jae .cursor_ready
    mov bx, ax
    mov al, [es:bx]
    cmp al, 13
    je .cursor_next
    cmp al, 10
    je .cursor_newline
    cmp word [hp_editor_col], 37
    jb .cursor_char
    inc word [hp_editor_row]
    mov word [hp_editor_col], 0
.cursor_char:
    inc word [hp_editor_col]
    jmp .cursor_next
.cursor_newline:
    inc word [hp_editor_row]
    mov word [hp_editor_col], 0
.cursor_next:
    inc word [hp_editor_scan]
    jmp .cursor_scan
.cursor_ready:
    mov ax, [hp_editor_row]
    cmp ax, 13
    jbe .top_zero
    sub ax, 13
    jmp .top_store
.top_zero:
    xor ax, ax
.top_store:
    mov [hp_editor_top_row], ax

    mov word [hp_editor_scan], 0
    mov word [hp_editor_row], 0
    mov word [hp_editor_col], 0
.paint_loop:
    mov ax, [hp_editor_scan]
    cmp ax, [hp_editor_length]
    jae .paint_done
    mov bx, ax
    mov al, [es:bx]
    cmp al, 13
    je .paint_next
    cmp al, 10
    je .paint_newline
    cmp word [hp_editor_col], 37
    jb .paint_char
    inc word [hp_editor_row]
    mov word [hp_editor_col], 0
.paint_char:
    mov ax, [hp_editor_row]
    cmp ax, [hp_editor_top_row]
    jb .paint_advance_col
    sub ax, [hp_editor_top_row]
    cmp ax, 14
    jae .paint_advance_col
    add al, 7
    mov [hp_editor_draw_row], al
    mov ax, [hp_editor_col]
    add al, 2
    mov [hp_editor_draw_col], al
    mov al, [es:bx]
    mov [hp_editor_char], al
    mov byte [hp_editor_char + 1], 0
    mov dh, [hp_editor_draw_row]
    mov dl, [hp_editor_draw_col]
    mov bl, 15
    mov si, hp_editor_char
    call print_at
.paint_advance_col:
    inc word [hp_editor_col]
    jmp .paint_next
.paint_newline:
    inc word [hp_editor_row]
    mov word [hp_editor_col], 0
.paint_next:
    inc word [hp_editor_scan]
    jmp .paint_loop
.paint_done:
    mov word [hp_editor_scan], 0
    mov word [hp_editor_row], 0
    mov word [hp_editor_col], 0
.caret_scan:
    mov ax, [hp_editor_scan]
    cmp ax, [hp_editor_cursor]
    jae .caret_ready
    mov bx, ax
    mov al, [es:bx]
    cmp al, 13
    je .caret_next
    cmp al, 10
    je .caret_newline
    cmp word [hp_editor_col], 37
    jb .caret_char
    inc word [hp_editor_row]
    mov word [hp_editor_col], 0
.caret_char:
    inc word [hp_editor_col]
    jmp .caret_next
.caret_newline:
    inc word [hp_editor_row]
    mov word [hp_editor_col], 0
.caret_next:
    inc word [hp_editor_scan]
    jmp .caret_scan
.caret_ready:
    mov ax, [hp_editor_row]
    sub ax, [hp_editor_top_row]
    cmp ax, 14
    jae .render_done
    add al, 7
    mov dh, al
    mov ax, [hp_editor_col]
    add al, 2
    mov dl, al
    mov bl, 14
    mov si, hp_editor_caret
    call print_at
.render_done:
    cmp byte [hp_editor_saved], 1
    jne .check_error
    mov dh, 23
    mov dl, 2
    mov bl, 10
    mov si, hp_editor_saved_text
    call print_at
    jmp .render_return
.check_error:
    cmp byte [hp_editor_saved], 2
    jne .render_return
    mov dh, 23
    mov dl, 2
    mov bl, 12
    mov si, hp_editor_error_text
    call print_at
.render_return:
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

hp_editor_title db "HOLYPYTHON SOURCE EDITOR", 0
hp_editor_help db "CTRL+S SAVE  ESC EXIT  LEFT/RIGHT HOME END", 0
hp_editor_saved_text db "SAVED TO FAT12.", 0
hp_editor_error_text db "SAVE FAILED - DISK FULL/ERROR.", 0
hp_editor_caret db "_", 0
hp_editor_char db 0, 0
hp_editor_insert_byte db 0
hp_editor_length dw 0
hp_editor_cursor dw 0
hp_editor_dirty db 0
hp_editor_saved db 0
hp_editor_scan dw 0
hp_editor_row dw 0
hp_editor_col dw 0
hp_editor_top_row dw 0
hp_editor_draw_row db 0
hp_editor_draw_col db 0
hp_editor_shift_src dw 0
hp_editor_shift_dst dw 0
hp_editor_shift_count dw 0
