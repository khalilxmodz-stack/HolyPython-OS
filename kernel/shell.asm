; Command shell uses IRQ1 keyboard input and the direct VGA renderer.
draw_prompt:
    mov ax, 14
    mov bx, 140
    mov cx, 292
    mov dx, 48
    xor si, si
    call fill_rect
    mov dh, 18
    mov dl, 2
    mov bl, 15
    mov si, prompt_text
    call print_at
    ret

shell_read_command:
    call draw_prompt
    xor bx, bx
.read_key:
    call keyboard_get_char
    cmp al, 13
    je .finish
    cmp al, 8
    je .backspace
    cmp al, 32
    jb .read_key
    cmp al, 127
    jae .read_key
    cmp bx, 30
    jae .read_key
    mov [input_buffer + bx], al
    inc bx
    push bx
    mov [shell_echo_char], al
    mov byte [shell_echo_char + 1], 0
    mov dh, 18
    mov dl, 8
    add dl, bl
    dec dl
    mov bl, 15
    mov si, shell_echo_char
    call print_at
    pop bx
    jmp .read_key
.backspace:
    cmp bx, 0
    je .read_key
    dec bx
    mov byte [input_buffer + bx], 0
    push bx
    mov ax, bx
    add ax, 8
    shl ax, 3
    mov bx, 144
    mov cx, 8
    mov dx, 8
    xor si, si
    call fill_rect
    pop bx
    jmp .read_key
.finish:
    mov byte [input_buffer + bx], 0
    ret

shell_execute:
    mov si, input_buffer
    mov di, cmd_help
    call string_equals
    jz .help
    mov si, input_buffer
    mov di, cmd_about
    call string_equals
    jz .about
    mov si, input_buffer
    mov di, cmd_mem
    call string_equals
    jz .memory
    mov si, input_buffer
    mov di, cmd_ticks
    call string_equals
    jz .ticks
    mov si, input_buffer
    mov di, cmd_time
    call string_equals
    jz .time
    mov si, input_buffer
    mov di, cmd_clear
    call string_equals
    jz .clear
    mov si, input_buffer
    mov di, cmd_color
    call string_equals
    jz .color
    mov si, input_buffer
    mov di, cmd_dir
    call string_equals
    jz .dir
    mov si, input_buffer
    mov di, cmd_run
    call string_equals
    jz .run_list
    mov si, input_buffer
    mov di, cmd_run_prefix
    call string_starts_with
    jz .run_named
    mov si, input_buffer
    mov di, cmd_create_prefix
    call string_starts_with
    jz .create
    mov si, input_buffer
    mov di, cmd_edit_prefix
    call string_starts_with
    jz .edit
    mov si, input_buffer
    mov di, cmd_copy_prefix
    call string_starts_with
    jz .copy
    mov si, input_buffer
    mov di, cmd_delete_prefix
    call string_starts_with
    jz .delete
    mov si, input_buffer
    mov di, cmd_reboot
    call string_equals
    jz .reboot
    mov si, input_buffer
    mov di, cmd_halt
    call string_equals
    jz .halt
    mov si, input_buffer
    cmp byte [si], 0
    je .empty
    jmp .unknown

.help:
    mov dh, 21
    mov dl, 2
    mov bl, 15
    mov si, help_line_one
    call print_at
    mov dh, 22
    mov dl, 2
    mov bl, 15
    mov si, help_line_two
    call print_at
    ret
.about:
    mov dh, 21
    mov dl, 2
    mov bl, 15
    mov si, about_line_one
    call print_at
    mov dh, 22
    mov dl, 2
    mov bl, 15
    mov si, about_line_two
    call print_at
    ret
.memory:
    int 0x12
    call format_u16
    mov [memory_value_start], si
    mov dh, 21
    mov dl, 2
    mov bl, 15
    mov si, memory_line
    call print_at
    mov dh, 22
    mov dl, 2
    mov bl, 15
    mov si, [memory_value_start]
    call print_at
    mov dh, 22
    mov dl, 8
    mov bl, 15
    mov si, memory_unit
    call print_at
    ret
.ticks:
    call pit_get_ticks
    call format_u32
    mov [ticks_value_start], si
    mov dh, 21
    mov dl, 2
    mov bl, 15
    mov si, ticks_line
    call print_at
    mov dh, 22
    mov dl, 2
    mov bl, 15
    mov si, [ticks_value_start]
    call print_at
    ret
.time:
    call pit_get_seconds
    call format_u32
    mov [ticks_value_start], si
    mov dh, 21
    mov dl, 2
    mov bl, 15
    mov si, time_line
    call print_at
    mov dh, 22
    mov dl, 2
    mov bl, 15
    mov si, [ticks_value_start]
    call print_at
    ret
.clear:
    call draw_screen
    mov si, cleared_message
    call show_message
    ret
.color:
    inc byte [accent_color]
    and byte [accent_color], 0x0F
    cmp byte [accent_color], 0
    jne .redraw_color
    mov byte [accent_color], 1
.redraw_color:
    call draw_screen
    mov si, color_message
    call show_message
    ret
.dir:
    call fat12_list_files
    jc .filesystem_error
    ret
.run_list:
    call fat12_list_files
    jc .filesystem_error
    mov dh, 20
    mov dl, 3
    mov bl, 14
    mov si, select_file_message
    call print_at
    ret
.run_named:
    mov si, input_buffer + 4
    call fat12_parse_filename
    jc .run_bad_name
    mov si, run_start_message
    call show_message
    call hp_load_program
    jc .run_failed
    mov bx, [hp_program_entry]
    call bx
    mov si, run_done_message
    call show_message
    ret
.run_bad_name:
    mov si, run_usage_message
    call show_message
    ret
.run_failed:
    mov si, run_error_message
    call show_message
    ret
.filesystem_error:
    mov si, filesystem_error_message
    call show_message
    ret
.create:
    call fat12_parse_filename
    jc .file_usage
    call fat12_find_target
    jc .file_failed
    cmp byte [fat12_target_exists], 1
    je .file_exists
    mov word [fat12_work_size], 0
    call fat12_store_work_file
    jc .file_failed
    mov si, file_created_message
    call show_message
    ret
.edit:
    call fat12_parse_filename
    jc .file_usage
    cmp byte [hp_filename + 10], ' '
    jne .file_usage
    call fat12_find_target
    jc .file_failed
    cmp byte [fat12_target_exists], 1
    jne .edit_empty
    call fat12_load_work_file
    jc .file_failed
    jmp .edit_start
.edit_empty:
    mov word [fat12_work_size], 0
    mov ax, HP_WORK_SEG
    mov es, ax
    mov byte [es:0], 0
.edit_start:
    mov byte [hp_editor_saved], 0
    call hp_editor_run
    jc .file_too_large
    mov si, editor_exit_message
    call show_message
    ret
.copy:
    mov di, si
.copy_find_space:
    cmp byte [di], 0
    je .file_usage
    cmp byte [di], ' '
    je .copy_split
    inc di
    jmp .copy_find_space
.copy_split:
    mov byte [di], 0
    inc di
    mov [copy_destination_pointer], di
    mov si, input_buffer + 5
    call fat12_parse_filename
    jc .file_usage
    call fat12_find_target
    jc .file_failed
    cmp byte [fat12_target_exists], 1
    jne .copy_missing
    call fat12_load_work_file
    jc .file_failed
    mov si, [copy_destination_pointer]
    call fat12_parse_filename
    jc .file_usage
    call fat12_store_work_file
    jc .file_failed
    mov si, file_copied_message
    call show_message
    ret
.copy_missing:
    mov si, file_missing_message
    call show_message
    ret
.delete:
    call fat12_parse_filename
    jc .file_usage
    call fat12_delete_target
    jc .file_failed
    mov si, file_deleted_message
    call show_message
    ret
.file_usage:
    mov si, file_usage_message
    call show_message
    ret
.file_exists:
    mov si, file_exists_message
    call show_message
    ret
.file_too_large:
    mov si, editor_size_message
    call show_message
    ret
.file_failed:
    mov si, file_failed_message
    call show_message
    ret
.reboot:
    mov si, reboot_message
    call show_message
    int 0x19
    jmp .reboot
.halt:
    mov si, halted_message
    call show_message
    cli
.halt_cpu:
    hlt
    jmp .halt_cpu
.empty:
    mov si, empty_message
    call show_message
    ret
.unknown:
    mov si, unknown_message
    call show_message
    ret

show_message:
    mov dh, 21
    mov dl, 2
    mov bl, 15
    call print_at
    ret

format_u16:
    push bx
    push dx
    push di
    mov di, memory_value_buffer + 5
    mov byte [di], 0
    mov bx, 10
.convert:
    xor dx, dx
    div bx
    add dl, "0"
    dec di
    mov [di], dl
    test ax, ax
    jnz .convert
    mov si, di
    pop di
    pop dx
    pop bx
    ret

format_u32:
    push bx
    push dx
    push di
    mov [number_low], ax
    mov [number_high], dx
    mov di, ticks_value_buffer + 10
    mov byte [di], 0
    mov bx, 10
.divide_loop:
    mov ax, [number_high]
    xor dx, dx
    div bx
    mov [number_high], ax
    mov ax, [number_low]
    div bx
    mov [number_low], ax
    add dl, "0"
    dec di
    mov [di], dl
    mov ax, [number_high]
    or ax, [number_low]
    jnz .divide_loop
    mov si, di
    pop di
    pop dx
    pop bx
    ret

string_equals:
.compare:
    mov al, [si]
    cmp al, [di]
    jne .not_equal
    test al, al
    jz .equal
    inc si
    inc di
    jmp .compare
.equal:
    xor ax, ax
    ret
.not_equal:
    mov ax, 1
    or ax, ax
    ret

; ZF=1 when DS:SI begins with the NUL-terminated string at DS:DI.
string_starts_with:
.compare:
    mov al, [di]
    test al, al
    jz .match
    cmp al, [si]
    jne .not_match
    inc si
    inc di
    jmp .compare
.match:
    xor ax, ax
    ret
.not_match:
    mov ax, 1
    or ax, ax
    ret

prompt_text db "HPOS> ", 0
cmd_help db "HELP", 0
cmd_about db "ABOUT", 0
cmd_mem db "MEM", 0
cmd_ticks db "TICKS", 0
cmd_time db "TIME", 0
cmd_clear db "CLS", 0
cmd_color db "COLOR", 0
cmd_dir db "DIR", 0
cmd_run db "RUN", 0
cmd_run_prefix db "RUN ", 0
cmd_create_prefix db "CREATE ", 0
cmd_edit_prefix db "EDIT ", 0
cmd_copy_prefix db "COPY ", 0
cmd_delete_prefix db "DEL ", 0
cmd_reboot db "REBOOT", 0
cmd_halt db "HALT", 0
help_line_one db "HELP DIR RUN CREATE EDIT COPY DEL", 0
help_line_two db "EDIT NAME.HP / COPY A.HP B.HP / REBOOT", 0
about_line_one db "HOLYPYTHON OS v0.8-dev", 0
about_line_two db "WRITABLE FAT12 / SOURCE EDITOR / VGA", 0
memory_line db "CONVENTIONAL MEMORY:", 0
memory_unit db "KB AVAILABLE", 0
ticks_line db "PIT TICKS (100 HZ):", 0
time_line db "UPTIME SECONDS:", 0
cleared_message db "Screen cleared.", 0
color_message db "Accent color changed.", 0
reboot_message db "Rebooting...", 0
run_start_message db "Loading HPX from FAT12...", 0
run_done_message db "Program returned to shell.", 0
run_error_message db "HPX file missing or invalid.", 0
run_usage_message db "USE: RUN NAME OR RUN NAME.HPX", 0
select_file_message db "RUN NAME OR RUN NAME.HPX", 0
filesystem_error_message db "FAT12 DISK ERROR.", 0
file_created_message db "EMPTY FILE CREATED.", 0
file_copied_message db "FILE COPIED.", 0
file_deleted_message db "FILE DELETED.", 0
file_missing_message db "SOURCE FILE NOT FOUND.", 0
file_exists_message db "FILE ALREADY EXISTS.", 0
file_failed_message db "FILE OPERATION FAILED / DISK FULL.", 0
file_usage_message db "CREATE/EDIT/DEL NAME.HP; COPY A.HP B.HP", 0
editor_exit_message db "EDITOR CLOSED. CTRL+S SAVES CHANGES.", 0
editor_size_message db "EDITOR LIMIT: 6144 BYTES.", 0
copy_destination_pointer dw 0
halted_message db "CPU halted.", 0
empty_message db "Type HELP to list commands.", 0
unknown_message db "Unknown command. Type HELP.", 0

shell_echo_char db 0,0
memory_value_buffer times 6 db 0
memory_value_start dw 0
ticks_value_buffer times 11 db 0
ticks_value_start dw 0
number_low dw 0
number_high dw 0
input_buffer times 31 db 0
