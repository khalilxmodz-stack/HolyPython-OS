BITS 16
ORG 0x7C00

%ifndef KERNEL_SECTORS
    %define KERNEL_SECTORS 1
%endif

%if KERNEL_SECTORS < 1 || KERNEL_SECTORS > 128
    %error "KERNEL_SECTORS must be between 1 and 128"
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
    jc disk_error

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

boot_message db 13, 10, "HolyPython OS bootloader", 13, 10, 0
disk_error_message db 13, 10, "Disk read error. Check boot image.", 13, 10, 0

TIMES 510 - ($ - $$) db 0
DW 0xAA55
