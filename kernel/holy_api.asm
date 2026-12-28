; Stable HolyPython kernel API names. These are direct near-jump aliases.
; They do not marshal arguments or create stack frames.

hp_vga_set_mode:
    jmp set_video_mode
hp_vga_set_palette:
    jmp set_palette
hp_vga_fill_rect:
    jmp fill_rect
hp_vga_put_pixel:
    jmp put_pixel
hp_vga_print_at:
    jmp print_at

hp_pit_get_ticks:
    jmp pit_get_ticks
hp_pit_get_seconds:
    jmp pit_get_seconds
hp_pit_sleep_ticks:
    jmp pit_sleep_ticks

hp_keyboard_get_key:
    jmp keyboard_get_key
hp_keyboard_get_char:
    jmp keyboard_get_char
hp_keyboard_set_leds:
    jmp keyboard_set_leds
