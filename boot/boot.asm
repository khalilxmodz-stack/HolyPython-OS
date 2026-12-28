BITS 16
ORG 0x7C00

%ifndef KERNEL_SECTORS
    %define KERNEL_SECTORS 1
%endif

; Keep 8 KiB of initial stack headroom in the 64 KiB kernel segment.
%if KERNEL_SECTORS < 1 || KERNEL_SECTORS > 112
    %error "KERNEL_SECTORS must be between 1 and 112"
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
    mov [0x0500], dl       ; retained for the kernel disk-program loader
    mov si, boot_message
    call print_string

    ; Load the kernel at 1000:0000 using 1.44 MB floppy CHS geometry.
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

    ; Reset the selected drive before retrying a failed sector read.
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

    ; Advance through the standard 18-sector, 2-head floppy geometry.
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

boot_message db 13, 10, "HolyPython OS bootloader", 13, 10, 0
disk_error_message db 13, 10, "Disk read failed after 3 attempts.", 13, 10, 0

TIMES 510 - ($ - $$) db 0
DW 0xAA55
