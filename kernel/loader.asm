; HolyPython HPX0 loader.
; Disk layout: LBA 128 header sector, LBA 129+ executable bytes.
; Program code is loaded at 1000:8000; 8 KiB remains reserved for the stack.
; The current boot image format has one fixed executable slot, not FAT12 yet.

HP_PROGRAM_OFFSET equ 0x8000
HP_HEADER_BUFFER equ 0x0600
HP_PROGRAM_MAX_SIZE equ 0x6000
HP_HEADER_LBA_CYL equ 3
HP_HEADER_LBA_HEAD equ 1
HP_HEADER_LBA_SECTOR equ 3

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

; CF=0 and hp_program_entry set on success; CF=1 on invalid/missing image.
hp_load_program:
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push ds
    push es

    push ax
    push dx
    mov dx, 0x00E9
    mov al, 'A'
    out dx, al
    pop dx
    pop ax

    push cs
    pop ds
    ; A BIOS sector read always transfers 512 bytes. Use low scratch RAM
    ; so the header sector cannot overwrite code near the end of the kernel.
    xor ax, ax
    mov es, ax
    mov bx, HP_HEADER_BUFFER
    mov ch, HP_HEADER_LBA_CYL
    mov dh, HP_HEADER_LBA_HEAD
    mov cl, HP_HEADER_LBA_SECTOR
    call hp_disk_read_sector
    jc .load_failed
    push ax
    push dx
    mov dx, 0x00E9
    mov al, 'H'
    out dx, al
    pop dx
    pop ax

    ; Copy the eight-byte HPX0 header from 0000:0600 into the kernel's
    ; own data segment, then restore ES=CS for the executable payload reads.
    push ds
    push si
    push di
    push cx
    xor ax, ax
    mov ds, ax
    mov si, HP_HEADER_BUFFER
    mov ax, cs
    mov es, ax
    mov di, hp_program_header
    mov cx, 8
    cld
    rep movsb
    mov ax, cs
    mov ds, ax
    pop cx
    pop di
    pop si
    pop ds

    cmp byte [hp_program_header], 'H'
    jne .load_failed
    cmp byte [hp_program_header + 1], 'P'
    jne .load_failed
    cmp byte [hp_program_header + 2], 'X'
    jne .load_failed
    cmp byte [hp_program_header + 3], '0'
    jne .load_failed

    mov ax, [hp_program_header + 6]
    test ax, ax
    jz .load_failed
    cmp ax, HP_PROGRAM_MAX_SIZE
    ja .load_failed
    mov dx, [hp_program_header + 4]
    cmp dx, ax
    jae .load_failed
    mov [hp_program_size], ax
    mov [hp_program_entry_offset], dx
    push ax
    push dx
    mov dx, 0x00E9
    mov al, 'V'
    out dx, al
    pop dx
    pop ax

    add ax, 511
    shr ax, 9
    mov [hp_sectors_remaining], ax

    mov byte [hp_current_cylinder], HP_HEADER_LBA_CYL
    mov byte [hp_current_head], HP_HEADER_LBA_HEAD
    mov byte [hp_current_sector], HP_HEADER_LBA_SECTOR + 1
    mov word [hp_load_offset], HP_PROGRAM_OFFSET

.load_next_sector:
    mov ch, [hp_current_cylinder]
    mov dh, [hp_current_head]
    mov cl, [hp_current_sector]
    mov bx, [hp_load_offset]
    call hp_disk_read_sector
    jc .load_failed
    push ax
    push dx
    mov dx, 0x00E9
    mov al, 'D'
    out dx, al
    pop dx
    pop ax

    add word [hp_load_offset], 512
    call hp_advance_chs
    dec word [hp_sectors_remaining]
    jnz .load_next_sector

    mov ax, [hp_program_entry_offset]
    add ax, HP_PROGRAM_OFFSET
    mov [hp_program_entry], ax
    push ax
    push dx
    mov dx, 0x00E9
    mov al, 'S'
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

; Advance CH:DH:CL using 18 sectors and two heads per cylinder.
hp_advance_chs:
    inc byte [hp_current_sector]
    cmp byte [hp_current_sector], 19
    jb .done
    mov byte [hp_current_sector], 1
    cmp byte [hp_current_head], 0
    jne .head_one
    mov byte [hp_current_head], 1
    ret
.head_one:
    mov byte [hp_current_head], 0
    inc byte [hp_current_cylinder]
.done:
    ret

; Read exactly one floppy sector to ES:BX.
; CH=cylinder, DH=head, CL=sector. The boot drive is retained by the loader.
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
hp_program_header times 8 db 0
hp_program_size dw 0
hp_program_entry_offset dw 0
hp_program_entry dw 0
hp_sectors_remaining dw 0
hp_load_offset dw 0
hp_current_cylinder db 0
hp_current_head db 0
hp_current_sector db 0
