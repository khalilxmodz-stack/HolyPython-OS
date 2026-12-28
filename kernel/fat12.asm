; FAT12 filesystem driver for the 1.44 MiB HolyPython boot floppy.
; BPB layout: reserved=64, FATs=2, sectors/FAT=9, root=224 entries,
; root LBA=82..95, data LBA=96, one sector per cluster.

FAT12_FAT1_LBA equ 64
FAT12_FAT_SECTORS equ 9
FAT12_ROOT_LBA equ 82
FAT12_ROOT_SECTORS equ 14
FAT12_ROOT_ENTRIES equ 224
FAT12_DATA_LBA equ 96
FAT12_DATA_CLUSTERS equ 2784
FAT12_FAT_BUFFER equ 0x0600
FAT12_ROOT_BUFFER equ 0x1800
FAT12_NAME_LENGTH equ 11
FAT12_MAX_LISTED equ 10

; Initialize/cache FAT1 and the fixed root directory into safe low memory.
; Returns CF=0 on success.
fat12_ensure_ready:
    push ax
    push dx
    mov dx, 0x00E9
    mov al, 'A'
    out dx, al
    pop dx
    pop ax
    cmp byte [fat12_ready], 1
    je .ready
    push ax
    push bx
    push cx
    push es
    xor ax, ax
    mov es, ax
    mov ax, FAT12_FAT1_LBA
    mov bx, FAT12_FAT_BUFFER
    mov cx, FAT12_FAT_SECTORS
    call fat12_read_sectors
    jc .failed
    push ax
    push dx
    mov dx, 0x00E9
    mov al, 'B'
    out dx, al
    pop dx
    pop ax
    xor ax, ax
    mov es, ax
    cmp byte [es:FAT12_FAT_BUFFER], 0xF0
    jne .failed
    cmp byte [es:FAT12_FAT_BUFFER + 1], 0xFF
    jne .failed
    cmp byte [es:FAT12_FAT_BUFFER + 2], 0xFF
    jne .failed
    push ax
    push dx
    mov dx, 0x00E9
    mov al, 'C'
    out dx, al
    pop dx
    pop ax

    xor ax, ax
    mov es, ax
    mov ax, FAT12_ROOT_LBA
    mov bx, FAT12_ROOT_BUFFER
    mov cx, FAT12_ROOT_SECTORS
    call fat12_read_sectors
    jc .failed
    push ax
    push dx
    mov dx, 0x00E9
    mov al, 'D'
    out dx, al
    pop dx
    pop ax
    mov byte [fat12_ready], 1
    pop es
    pop cx
    pop bx
    pop ax
    clc
    ret
.failed:
    push ax
    push dx
    mov dx, 0x00E9
    mov al, 'X'
    out dx, al
    pop dx
    pop ax
    pop es
    pop cx
    pop bx
    pop ax
    stc
    ret
.ready:
    clc
    ret

; AX=LBA, ES:BX=destination. Uses the standard 18-sector, 2-head floppy map.
; Preserves AX/BX/CX/DX and returns the BIOS carry flag.
hp_disk_read_lba:
    ; BP is scratch for DIV so the caller's ES:BX DMA buffer address survives.
    push ax
    push bx
    push cx
    push dx
    push bp
    mov bp, 18
    xor dx, dx
    div bp
    mov cl, dl
    inc cl
    xor dx, dx
    mov bp, 2
    div bp
    mov ch, al
    mov dh, dl
    mov dl, [hp_boot_drive]
    call hp_disk_read_sector
    pop bp
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; AX=start LBA, CX=sector count, ES:BX=destination (contiguous memory).
fat12_read_sectors:
    push ax
    push dx
    mov dx, 0x00E9
    mov al, '1'
    out dx, al
    pop dx
    pop ax
    push ax
    push bx
    push cx
    push dx
    push es
    mov [fat12_io_lba], ax
    mov [fat12_io_remaining], cx
    mov [fat12_io_offset], bx
    mov [fat12_io_segment], es
.read_next:
    cmp word [fat12_io_remaining], 0
    je .success
    mov ax, [fat12_io_lba]
    mov bx, [fat12_io_offset]
    mov es, [fat12_io_segment]
    push ax
    push dx
    mov dx, 0x00E9
    mov al, 'L'
    out dx, al
    pop dx
    pop ax
    call hp_disk_read_lba
    push ax
    push dx
    mov dx, 0x00E9
    mov al, 'M'
    out dx, al
    pop dx
    pop ax
    jc .failure
    inc word [fat12_io_lba]
    add word [fat12_io_offset], 512
    jnc .same_segment
    add word [fat12_io_segment], 0x1000
.same_segment:
    dec word [fat12_io_remaining]
    jmp .read_next
.success:
    push ax
    push dx
    mov dx, 0x00E9
    mov al, '2'
    out dx, al
    pop dx
    pop ax
    pop es
    pop dx
    pop cx
    pop bx
    pop ax
    clc
    ret
.failure:
    pop es
    pop dx
    pop cx
    pop bx
    pop ax
    stc
    ret

; Parse a user-supplied short name at DS:SI, e.g. "DEMO.HPX".
; Produces an uppercase, space-padded 11-byte FAT name in hp_filename.
fat12_parse_filename:
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push es
    cld
    mov [fat12_input_pointer], si
    mov ax, ds
    mov es, ax
    mov di, hp_filename
    mov al, ' '
    mov cx, FAT12_NAME_LENGTH
    rep stosb

    mov si, [fat12_input_pointer]
    xor bx, bx
.parse_base:
    lodsb
    cmp al, '.'
    je .base_done
    test al, al
    jz .default_extension
    call fat12_uppercase
    call fat12_validate_name_char
    jc .bad
    cmp bx, 8
    jae .bad
    mov [hp_filename + bx], al
    inc bx
    jmp .parse_base
.base_done:
    test bx, bx
    jz .bad
    jmp .read_extension
.default_extension:
    test bx, bx
    jz .bad
    mov byte [hp_filename + 8], 'H'
    mov byte [hp_filename + 9], 'P'
    mov byte [hp_filename + 10], 'X'
    jmp .check_extension
.read_extension:
    mov di, hp_filename + 8
    mov cx, 3
.parse_extension:
    lodsb
    test al, al
    jz .bad
    call fat12_uppercase
    call fat12_validate_name_char
    jc .bad
    stosb
    loop .parse_extension
    cmp byte [si], 0
    jne .bad
.check_extension:
    cmp byte [hp_filename + 8], 'H'
    jne .bad
    cmp byte [hp_filename + 9], 'P'
    jne .bad
    cmp byte [hp_filename + 10], 'X'
    jne .bad
    mov byte [fat12_parse_ok], 1
    jmp .restore
.bad:
    mov byte [fat12_parse_ok], 0
.restore:
    pop es
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    cmp byte [fat12_parse_ok], 1
    jne .parse_failed
    clc
    ret
.parse_failed:
    stc
    ret

fat12_uppercase:
    cmp al, 'a'
    jb .done
    cmp al, 'z'
    ja .done
    sub al, 0x20
.done:
    ret

fat12_validate_name_char:
    cmp al, 'A'
    jb .digit
    cmp al, 'Z'
    jbe .valid
.digit:
    cmp al, '0'
    jb .bad
    cmp al, '9'
    jbe .valid
    cmp al, '_'
    je .valid
    cmp al, '-'
    je .valid
.bad:
    stc
    ret
.valid:
    clc
    ret

; Find hp_filename in the FAT12 root directory.
; Returns CF=0 with hp_first_cluster/hp_file_size, otherwise CF=1.
fat12_find_file:
    call fat12_ensure_ready
    jc .not_found
    push ax
    push bx
    push cx
    push di
    push si
    push es
    xor ax, ax
    mov es, ax
    mov di, FAT12_ROOT_BUFFER
    mov cx, FAT12_ROOT_ENTRIES
.find_entry:
    cmp byte [es:di], 0
    je .not_found_restore
    cmp byte [es:di], 0xE5
    je .next_entry
    mov al, [es:di + 11]
    cmp al, 0x0F
    je .next_entry
    test al, 0x18
    jnz .next_entry
    push cx
    push di
    mov si, hp_filename
    mov cx, FAT12_NAME_LENGTH
    cld
    repe cmpsb
    pop di
    pop cx
    je .found
.next_entry:
    add di, 32
    loop .find_entry
.not_found_restore:
    pop es
    pop si
    pop di
    pop cx
    pop bx
    pop ax
.not_found:
    stc
    ret
.found:
    mov ax, [es:di + 26]
    mov [hp_first_cluster], ax
    mov ax, [es:di + 28]
    mov [hp_file_size], ax
    mov ax, [es:di + 30]
    mov [hp_file_size_high], ax
    pop es
    pop si
    pop di
    pop cx
    pop bx
    pop ax
    cmp word [hp_file_size_high], 0
    jne .not_found
    clc
    ret

; Return AL=1 for a normal *.HPX directory entry at ES:DI; otherwise AL=0.
fat12_entry_is_hpx:
    cmp byte [es:di], 0
    je .no
    cmp byte [es:di], 0xE5
    je .no
    mov al, [es:di + 11]
    cmp al, 0x0F
    je .no
    test al, 0x18
    jnz .no
    cmp byte [es:di + 8], 'H'
    jne .no
    cmp byte [es:di + 9], 'P'
    jne .no
    cmp byte [es:di + 10], 'X'
    jne .no
    mov al, 1
    ret
.no:
    xor al, al
    ret

; Format the short name at ES:DI as a NUL-terminated "NAME.HPX".
fat12_format_display_name:
    push ax
    push bx
    push cx
    push si
    mov si, di
    mov bx, fat12_display_name
    mov cx, 8
.base:
    mov al, [es:si]
    inc si
    cmp al, ' '
    je .extension
    mov [bx], al
    inc bx
    loop .base
.extension:
    mov si, di
    add si, 8
    mov byte [bx], '.'
    inc bx
    mov al, [es:si]
    mov [bx], al
    inc bx
    mov al, [es:si + 1]
    mov [bx], al
    inc bx
    mov al, [es:si + 2]
    mov [bx], al
    inc bx
    mov byte [bx], 0
    pop si
    pop cx
    pop bx
    pop ax
    ret

; DIR: render up to 10 HPX files from the FAT12 root directory.
; Returns CF=1 on disk/volume initialization failure.
fat12_list_files:
    call fat12_ensure_ready
    jc .failed
    push ax
    push bx
    push cx
    push dx
    push di
    push si
    push es
    mov ax, 12
    mov bx, 64
    mov cx, 296
    mov dx, 80
    xor si, si
    call fill_rect

    mov dh, 5
    mov dl, 3
    mov bl, 14
    mov si, fat12_title
    call print_at

    mov word [fat12_root_offset], FAT12_ROOT_BUFFER
    mov byte [fat12_list_row], 7
    mov byte [fat12_list_count], 0
    mov cx, FAT12_ROOT_ENTRIES
.next:
    xor ax, ax
    mov es, ax
    mov di, [fat12_root_offset]
    call fat12_entry_is_hpx
    test al, al
    jz .skip
    cmp byte [fat12_list_count], FAT12_MAX_LISTED
    jae .more
    call fat12_format_display_name
    mov dh, [fat12_list_row]
    mov dl, 4
    mov bl, 15
    mov si, fat12_display_name
    call print_at
    inc byte [fat12_list_row]
    inc byte [fat12_list_count]
.skip:
    add word [fat12_root_offset], 32
    loop .next
    cmp byte [fat12_list_count], 0
    jne .done
    mov dh, 7
    mov dl, 4
    mov bl, 12
    mov si, fat12_empty_text
    call print_at
.done:
    pop es
    pop si
    pop di
    pop dx
    pop cx
    pop bx
    pop ax
    clc
    ret
.more:
    mov dh, 18
    mov dl, 4
    mov bl, 14
    mov si, fat12_more_text
    call print_at
    pop es
    pop si
    pop di
    pop dx
    pop cx
    pop bx
    pop ax
    clc
    ret
.failed:
    stc
    ret

; AX=cluster, returns AX=next 12-bit FAT value.
fat12_next_cluster:
    push bx
    push dx
    push es
    mov bx, ax
    mov dx, ax
    and dx, 1
    shr ax, 1
    add bx, ax
    xor ax, ax
    mov es, ax
    mov ax, [es:bx + FAT12_FAT_BUFFER]
    test dx, dx
    jnz .odd
    and ax, 0x0FFF
    jmp .done
.odd:
    shr ax, 4
    and ax, 0x0FFF
.done:
    pop es
    pop dx
    pop bx
    ret

fat12_title db "FAT12 / HPX PROGRAMS", 0
fat12_empty_text db "NO HPX FILES FOUND", 0
fat12_more_text db "MORE FILES: RUN NAME.HPX", 0
fat12_display_name times 13 db 0
hp_filename times 11 db ' '
hp_first_cluster dw 0
hp_file_size dw 0
hp_file_size_high dw 0
fat12_ready db 0
fat12_parse_ok db 0
fat12_input_pointer dw 0
fat12_io_lba dw 0
fat12_io_remaining dw 0
fat12_io_offset dw 0
fat12_io_segment dw 0
fat12_root_offset dw 0
fat12_list_row db 0
fat12_list_count db 0
hp_current_cluster dw 0
hp_load_offset dw 0
hp_sectors_remaining dw 0
hp_program_entry dw 0
