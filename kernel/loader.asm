; FAT12-backed HolyPython executable loader.
HP_PROGRAM_OFFSET equ 0x8000
HPX_HEADER_OFFSET equ 0x7FF8
HP_PROGRAM_MAX_FILE equ 0x6000
HP_PROGRAM_MAX_CODE equ 0x5FF8

hp_loader_init:
    push ax
    push es
    xor ax, ax
    mov es, ax
    mov al, [es:0x0500]
    mov [hp_boot_drive], al
    pop es
    pop ax
    ret

; CF=0 and hp_program_entry set on success; CF=1 on invalid file/disk error.
hp_load_program:
    push ax
    push dx
    mov dx, 0x00E9
    mov al, 'U'
    out dx, al
    pop dx
    pop ax
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push ds
    push es
    push cs
    pop ds

    call fat12_find_file
    jc .load_failed
    push ax
    push dx
    mov dx, 0x00E9
    mov al, 'F'
    out dx, al
    pop dx
    pop ax
    mov ax, [hp_file_size]
    cmp ax, 9
    jb .load_failed
    cmp ax, HP_PROGRAM_MAX_FILE
    ja .load_failed

    add ax, 511
    shr ax, 9
    mov [hp_sectors_remaining], ax

    mov ax, [hp_first_cluster]
    cmp ax, 2
    jb .load_failed
    cmp ax, FAT12_DATA_CLUSTERS + 2
    jae .load_failed
    mov [hp_current_cluster], ax
    mov word [hp_load_offset], HPX_HEADER_OFFSET

.load_cluster:
    mov ax, [hp_current_cluster]
    sub ax, 2
    add ax, FAT12_DATA_LBA
    mov bx, [hp_load_offset]
    mov dx, cs
    mov es, dx
    call hp_disk_read_lba
    jc .load_failed
    push ax
    push dx
    mov dx, 0x00E9
    mov al, 'D'
    out dx, al
    pop dx
    pop ax

    add word [hp_load_offset], 512
    dec word [hp_sectors_remaining]
    jz .validate_hpx

    mov ax, [hp_current_cluster]
    call fat12_next_cluster
    cmp ax, 0x0FF8
    jae .load_failed
    cmp ax, 2
    jb .load_failed
    cmp ax, FAT12_DATA_CLUSTERS + 2
    jae .load_failed
    mov [hp_current_cluster], ax
    jmp .load_cluster

.validate_hpx:
    cmp byte [cs:HPX_HEADER_OFFSET], 'H'
    jne .load_failed
    cmp byte [cs:HPX_HEADER_OFFSET + 1], 'P'
    jne .load_failed
    cmp byte [cs:HPX_HEADER_OFFSET + 2], 'X'
    jne .load_failed
    cmp byte [cs:HPX_HEADER_OFFSET + 3], '0'
    jne .load_failed

    mov ax, [cs:HPX_HEADER_OFFSET + 6]
    test ax, ax
    jz .load_failed
    cmp ax, HP_PROGRAM_MAX_CODE
    ja .load_failed
    mov dx, [hp_file_size]
    sub dx, 8
    cmp ax, dx
    jne .load_failed
    mov dx, [cs:HPX_HEADER_OFFSET + 4]
    cmp dx, ax
    jae .load_failed
    add dx, HP_PROGRAM_OFFSET
    mov [hp_program_entry], dx
    push ax
    push dx
    mov dx, 0x00E9
    mov al, 'V'
    out dx, al
    pop dx
    pop ax

    pop es
    pop ds
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    clc
    ret
.load_failed:
    push ax
    push dx
    mov dx, 0x00E9
    mov al, 'X'
    out dx, al
    pop dx
    pop ax
    pop es
    pop ds
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    stc
    ret

; Read one floppy sector to ES:BX. CH=cylinder, DH=head, CL=sector.
hp_disk_read_sector:
    mov byte [hp_read_retries], 3
.retry:
    push ax
    push bx
    push cx
    push dx
    push ds
    push es
    mov ax, 0x0201
    mov dl, [hp_boot_drive]
    push ax
    push dx
    mov dx, 0x00E9
    mov al, 'P'
    out dx, al
    pop dx
    pop ax
    int 0x13
    push ax
    push dx
    mov dx, 0x00E9
    mov al, 'Q'
    out dx, al
    pop dx
    pop ax

    pop es
    pop ds
    pop dx
    pop cx
    pop bx
    pop ax
    jnc .read_ok
    push ax
    push bx
    push cx
    push dx
    push ds
    push es
    xor ah, ah
    mov dl, [hp_boot_drive]
    int 0x13
    pop es
    pop ds
    pop dx
    pop cx
    pop bx
    pop ax
    dec byte [hp_read_retries]
    jnz .retry
    stc
    ret
.read_ok:
    clc
    ret

hp_boot_drive db 0
hp_read_retries db 0
