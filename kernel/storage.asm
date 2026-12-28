; Writable FAT12 services used by CREATE, COPY, DEL and the native editor.
; Work buffer: 2000:0000..2000:5FFF (24 KiB). Names are FAT 8.3 (.HP/.HPX).
HP_WORK_SEG equ 0x2000
HP_WORK_MAX equ 0x6000
FAT12_MAX_CHAIN equ 48

; Locate hp_filename. CF=0 when it exists or a free directory slot is available.
; Returns target_exists, slot offset, hp_first_cluster and hp_file_size.
fat12_find_target:
    call fat12_ensure_ready
    jc .failed
    push ax
    push bx
    push cx
    push di
    push si
    push es
    mov byte [fat12_target_exists], 0
    mov word [fat12_slot_offset], 0xFFFF
    mov word [fat12_old_cluster], 0
    mov word [hp_first_cluster], 0
    mov word [hp_file_size], 0
    mov word [hp_file_size_high], 0
    xor ax, ax
    mov es, ax
    mov di, FAT12_ROOT_BUFFER
    mov cx, FAT12_ROOT_ENTRIES
.scan:
    mov al, [es:di]
    test al, al
    jz .end_marker
    cmp al, 0xE5
    je .deleted
    mov al, [es:di + 11]
    cmp al, 0x0F
    je .next
    test al, 0x18
    jnz .next
    push cx
    push di
    mov si, hp_filename
    mov cx, FAT12_NAME_LENGTH
    cld
    repe cmpsb
    pop di
    pop cx
    je .found
    jmp .next
.deleted:
    cmp word [fat12_slot_offset], 0xFFFF
    jne .next
    mov [fat12_slot_offset], di
    jmp .next
.end_marker:
    cmp word [fat12_slot_offset], 0xFFFF
    jne .slot_ready
    mov [fat12_slot_offset], di
.slot_ready:
    jmp .not_found
.next:
    add di, 32
    loop .scan
    jmp .not_found
.found:
    mov [fat12_slot_offset], di
    mov byte [fat12_target_exists], 1
    mov ax, [es:di + 26]
    mov [hp_first_cluster], ax
    mov [fat12_old_cluster], ax
    mov ax, [es:di + 28]
    mov [hp_file_size], ax
    mov ax, [es:di + 30]
    mov [hp_file_size_high], ax
.not_found:
    cmp word [fat12_slot_offset], 0xFFFF
    je .failed_restore
    pop es
    pop si
    pop di
    pop cx
    pop bx
    pop ax
    clc
    ret
.failed_restore:
    pop es
    pop si
    pop di
    pop cx
    pop bx
    pop ax
.failed:
    stc
    ret

; Load the selected file into 2000:0000. Requires fat12_find_target first.
fat12_load_work_file:
    push ax
    push bx
    push cx
    push dx
    push es
    mov ax, [hp_file_size_high]
    test ax, ax
    jnz .failed
    mov ax, [hp_file_size]
    cmp ax, HP_WORK_MAX
    ja .failed
    mov [fat12_work_size], ax
    test ax, ax
    jz .success
    add ax, 511
    shr ax, 9
    mov [fat12_work_sectors], ax
    mov ax, [hp_first_cluster]
    cmp ax, 2
    jb .failed
    cmp ax, FAT12_DATA_CLUSTERS + 2
    jae .failed
    mov [fat12_work_cluster], ax
    mov word [fat12_work_offset], 0
.read_cluster:
    mov ax, [fat12_work_cluster]
    sub ax, 2
    add ax, FAT12_DATA_LBA
    mov bx, [fat12_work_offset]
    mov ax, HP_WORK_SEG
    mov es, ax
    mov ax, [fat12_work_cluster]
    sub ax, 2
    add ax, FAT12_DATA_LBA
    call hp_disk_read_lba
    jc .failed
    add word [fat12_work_offset], 512
    dec word [fat12_work_sectors]
    jz .success
    mov ax, [fat12_work_cluster]
    call fat12_next_cluster
    cmp ax, 0x0FF8
    jae .failed
    cmp ax, 2
    jb .failed
    cmp ax, FAT12_DATA_CLUSTERS + 2
    jae .failed
    mov [fat12_work_cluster], ax
    jmp .read_cluster
.success:
    pop es
    pop dx
    pop cx
    pop bx
    pop ax
    clc
    ret
.failed:
    pop es
    pop dx
    pop cx
    pop bx
    pop ax
    stc
    ret

; Store HP_WORK_SEG:0000.. with fat12_work_size bytes as hp_filename.
; Uses allocate-write-switch-free ordering so an old file survives write failure.
fat12_store_work_file:
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push es
    cmp word [fat12_work_size], HP_WORK_MAX
    ja .failed
    call fat12_find_target
    jc .failed
    mov word [fat12_new_first], 0
    mov ax, [fat12_work_size]
    test ax, ax
    jz .write_data_done
    add ax, 511
    shr ax, 9
    mov [fat12_work_sectors], ax
    cmp ax, FAT12_MAX_CHAIN
    ja .failed
    call fat12_allocate_chain
    jc .failed
    mov ax, [fat12_chain]
    mov [fat12_new_first], ax

    ; Link each allocated cluster in the cached FAT.
    mov word [fat12_chain_index], 0
.link_chain:
    mov bx, [fat12_chain_index]
    shl bx, 1
    mov ax, [fat12_chain + bx]
    mov dx, 0x0FFF
    mov bx, [fat12_chain_index]
    inc bx
    cmp bx, [fat12_work_sectors]
    jae .set_link
    shl bx, 1
    mov dx, [fat12_chain + bx]
.set_link:
    call fat12_set_entry
    inc word [fat12_chain_index]
    mov ax, [fat12_chain_index]
    cmp ax, [fat12_work_sectors]
    jb .link_chain

    ; Write data sectors using the newly allocated cluster chain.
    mov word [fat12_chain_index], 0
    mov word [fat12_work_offset], 0
.write_data:
    mov bx, [fat12_chain_index]
    shl bx, 1
    mov ax, [fat12_chain + bx]
    sub ax, 2
    add ax, FAT12_DATA_LBA
    mov bx, [fat12_work_offset]
    mov dx, HP_WORK_SEG
    mov es, dx
    call hp_disk_write_lba
    jc .failed
    add word [fat12_work_offset], 512
    inc word [fat12_chain_index]
    mov ax, [fat12_chain_index]
    cmp ax, [fat12_work_sectors]
    jb .write_data

.write_data_done:
    call fat12_flush_fats
    jc .failed

    ; Switch the root entry to the new chain (or cluster 0 for an empty file).
    xor ax, ax
    mov es, ax
    mov di, [fat12_slot_offset]
    mov si, hp_filename
    mov cx, FAT12_NAME_LENGTH
    cld
    rep movsb
    mov di, [fat12_slot_offset]
    mov byte [es:di + 11], 0x20
    mov ax, [fat12_new_first]
    mov [es:di + 26], ax
    mov ax, [fat12_work_size]
    mov [es:di + 28], ax
    mov word [es:di + 30], 0
    call fat12_flush_root
    jc .failed

    ; The root now references the new file: free the former chain.
    mov ax, [fat12_old_cluster]
    test ax, ax
    jz .success
    call fat12_free_old_chain
    call fat12_flush_fats
    jc .failed
.success:
    pop es
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    clc
    ret
.failed:
    pop es
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    stc
    ret

; Scan FAT12 for enough free clusters. Result is fat12_chain[].
fat12_allocate_chain:
    mov word [fat12_chain_found], 0
    mov word [fat12_chain_candidate], 2
.scan:
    mov ax, [fat12_chain_candidate]
    cmp ax, FAT12_DATA_CLUSTERS + 2
    jae .no_space
    call fat12_next_cluster
    test ax, ax
    jnz .next
    mov bx, [fat12_chain_found]
    shl bx, 1
    mov ax, [fat12_chain_candidate]
    mov [fat12_chain + bx], ax
    inc word [fat12_chain_found]
    mov ax, [fat12_chain_found]
    cmp ax, [fat12_work_sectors]
    je .complete
.next:
    inc word [fat12_chain_candidate]
    jmp .scan
.complete:
    clc
    ret
.no_space:
    stc
    ret

; AX=cluster, DX=12-bit value. Update one packed entry in FAT1 cache.
fat12_set_entry:
    push ax
    push bx
    push cx
    push bp
    push es
    mov bp, ax
    and bp, 1
    mov bx, ax
    mov cx, ax
    shr cx, 1
    add bx, cx
    xor ax, ax
    mov es, ax
    test bp, bp
    jnz .odd
.even:
    mov [es:FAT12_FAT_BUFFER + bx], dl
    mov al, dh
    and al, 0x0F
    mov ah, [es:FAT12_FAT_BUFFER + bx + 1]
    and ah, 0xF0
    or al, ah
    mov [es:FAT12_FAT_BUFFER + bx + 1], al
    jmp .done
.odd:
    mov al, [es:FAT12_FAT_BUFFER + bx]
    and al, 0x0F
    mov ah, dl
    and ah, 0x0F
    shl ah, 4
    or al, ah
    mov [es:FAT12_FAT_BUFFER + bx], al
    mov ax, dx
    shr ax, 4
    mov [es:FAT12_FAT_BUFFER + bx + 1], al
.done:
    pop es
    pop bp
    pop cx
    pop bx
    pop ax
    ret

; Free the previous target chain after a successful directory switch.
fat12_free_old_chain:
    mov ax, [fat12_old_cluster]
    cmp ax, 2
    jb .done
    cmp ax, FAT12_DATA_CLUSTERS + 2
    jae .done
    mov [fat12_free_cursor], ax
    mov cx, FAT12_DATA_CLUSTERS
.free_next:
    mov ax, [fat12_free_cursor]
    call fat12_next_cluster
    mov [fat12_free_following], ax
    mov ax, [fat12_free_cursor]
    xor dx, dx
    call fat12_set_entry
    mov ax, [fat12_free_following]
    cmp ax, 0x0FF8
    jae .done
    cmp ax, 2
    jb .done
    cmp ax, FAT12_DATA_CLUSTERS + 2
    jae .done
    mov [fat12_free_cursor], ax
    loop .free_next
.done:
    ret

; Remove hp_filename from the FAT12 root and release its data chain.
fat12_delete_target:
    push ax
    push bx
    push di
    push es
    call fat12_find_target
    jc .failed
    cmp byte [fat12_target_exists], 1
    jne .failed
    xor ax, ax
    mov es, ax
    mov di, [fat12_slot_offset]
    mov byte [es:di], 0xE5
    call fat12_flush_root
    jc .failed
    mov ax, [fat12_old_cluster]
    test ax, ax
    jz .success
    call fat12_free_old_chain
    call fat12_flush_fats
    jc .failed
.success:
    pop es
    pop di
    pop bx
    pop ax
    clc
    ret
.failed:
    pop es
    pop di
    pop bx
    pop ax
    stc
    ret

fat12_flush_fats:
    push ax
    push bx
    push cx
    push es
    xor ax, ax
    mov es, ax
    mov ax, FAT12_FAT1_LBA
    mov bx, FAT12_FAT_BUFFER
    mov cx, FAT12_FAT_SECTORS
    call fat12_write_sectors
    jc .failed
    mov ax, FAT12_FAT1_LBA + FAT12_FAT_SECTORS
    mov bx, FAT12_FAT_BUFFER
    mov cx, FAT12_FAT_SECTORS
    call fat12_write_sectors
    jc .failed
    pop es
    pop cx
    pop bx
    pop ax
    clc
    ret
.failed:
    pop es
    pop cx
    pop bx
    pop ax
    stc
    ret

fat12_flush_root:
    push ax
    push bx
    push cx
    push es
    xor ax, ax
    mov es, ax
    mov ax, FAT12_ROOT_LBA
    mov bx, FAT12_ROOT_BUFFER
    mov cx, FAT12_ROOT_SECTORS
    call fat12_write_sectors
    pop es
    pop cx
    pop bx
    pop ax
    ret

; AX=LBA, CX=count, ES:BX=source. One BIOS sector is written per call.
fat12_write_sectors:
    push ax
    push bx
    push cx
    push dx
    push es
    mov [fat12_io_lba], ax
    mov [fat12_io_remaining], cx
    mov [fat12_io_offset], bx
    mov [fat12_io_segment], es
.next_sector:
    cmp word [fat12_io_remaining], 0
    je .success
    mov ax, [fat12_io_lba]
    mov bx, [fat12_io_offset]
    mov es, [fat12_io_segment]
    call hp_disk_write_lba
    jc .failed
    inc word [fat12_io_lba]
    add word [fat12_io_offset], 512
    jnc .same_segment
    add word [fat12_io_segment], 0x1000
.same_segment:
    dec word [fat12_io_remaining]
    jmp .next_sector
.success:
    pop es
    pop dx
    pop cx
    pop bx
    pop ax
    clc
    ret
.failed:
    pop es
    pop dx
    pop cx
    pop bx
    pop ax
    stc
    ret

; AX=LBA, ES:BX=512-byte source buffer.
hp_disk_write_lba:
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
    call hp_disk_write_sector
    pop bp
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; CH=cylinder, DH=head, CL=sector, ES:BX=data. Includes reset/retry.
hp_disk_write_sector:
    mov byte [hp_write_retries], 3
.retry:
    push ax
    push bx
    push cx
    push dx
    push ds
    push es
    mov ax, 0x0301
    mov dl, [hp_boot_drive]
    int 0x13
    pop es
    pop ds
    pop dx
    pop cx
    pop bx
    pop ax
    jnc .success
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
    dec byte [hp_write_retries]
    jnz .retry
    stc
    ret
.success:
    clc
    ret

fat12_target_exists db 0
fat12_slot_offset dw 0xFFFF
fat12_old_cluster dw 0
fat12_new_first dw 0
fat12_work_size dw 0
fat12_work_sectors dw 0
fat12_work_cluster dw 0
fat12_work_offset dw 0
fat12_chain_candidate dw 0
fat12_chain_found dw 0
fat12_chain_index dw 0
fat12_free_cursor dw 0
fat12_free_following dw 0
fat12_io_segment dw 0
fat12_chain times FAT12_MAX_CHAIN dw 0
hp_write_retries db 0
