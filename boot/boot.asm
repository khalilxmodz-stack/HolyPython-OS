BITS 16
ORG 0x7C00

jmp short start
nop
oem_name db "HOLYPYTH"
bpb_bytes_per_sector dw 512
bpb_sectors_per_cluster db 1
bpb_reserved_sectors dw 64
bpb_fat_count db 2
bpb_root_entries dw 224
bpb_total_sectors dw 2880
bpb_media db 0xF0
bpb_sectors_per_fat dw 9
bpb_sectors_per_track dw 18
bpb_heads dw 2
bpb_hidden_sectors dd 0
bpb_large_sectors dd 0
bpb_drive_number db 0
bpb_reserved db 0
bpb_extended_signature db 0x29
bpb_volume_id dd 0x48504F53
bpb_volume_label db "HOLYPYTHON "
bpb_fs_type db "FAT12   "

%ifndef KERNEL_SECTORS
    %define KERNEL_SECTORS 1
%endif

; LBAs 1..63 are reserved for the kernel; FAT12 begins at LBA 64.
%if KERNEL_SECTORS < 1 || KERNEL_SECTORS > 63
    %error "KERNEL_SECTORS must be between 1 and 63 (FAT12 reserved area)"
%endif

start:
    cli
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7C00
    cld
    sti

    mov [boot_drive], dl
    mov [0x0500], dl
    mov si, boot_message
    call print_string

    ; Load the kernel from the reserved area, beginning at floppy LBA 1.
    mov ax, 0x1000
    mov es, ax
    xor bx, bx

    mov byte [current_sector], 2
    mov byte [current_head], 0
    mov byte [current_cylinder], 0
    mov cx, KERNEL_SECTORS

.load_kernel:
    push cx
    mov byte [read_retries], 3

.retry_read:
    mov ax, 0x0201
    mov ch, [current_cylinder]
    mov cl, [current_sector]
    mov dh, [current_head]
    mov dl, [boot_drive]
    push bx
    push es
    int 0x13
    pop es
    pop bx
    jnc .sector_ready

    push ax
    push bx
    push dx
    push es
    xor ah, ah
    mov dl, [boot_drive]
    int 0x13
    pop es
    pop dx
    pop bx
    pop ax
    dec byte [read_retries]
    jnz .retry_read
    jmp disk_error

.sector_ready:
    add bx, 512
    jnc .no_segment_wrap
    mov ax, es
    add ax, 0x1000
    mov es, ax
.no_segment_wrap:
    inc byte [current_sector]
    cmp byte [current_sector], 19
    jb .next_sector
    mov byte [current_sector], 1
    xor byte [current_head], 1
    cmp byte [current_head], 0
    jne .next_sector
    inc byte [current_cylinder]
.next_sector:
    pop cx
    loop .load_kernel
    jmp 0x1000:0x0000

disk_error:
    mov si, disk_error_message
    call print_string
.hang:
    cli
    hlt
    jmp .hang

print_string:
    lodsb
    test al, al
    jz .print_done
    push si
    mov ah, 0x0E
    mov bx, 0x0007
    int 0x10
    pop si
    jmp print_string
.print_done:
    ret

boot_drive db 0
current_sector db 0
current_head db 0
current_cylinder db 0
read_retries db 0
boot_message db 13, 10, "HolyPython OS FAT12 boot", 13, 10, 0
disk_error_message db 13, 10, "Kernel disk read failed.", 13, 10, 0

TIMES 510 - ($ - $$) db 0
DW 0xAA55
