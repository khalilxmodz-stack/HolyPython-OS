; Deprecated compatibility file.
; v0.6 standalone HPX programs must use the INT 80h syscall dispatcher.
; The compiler lowers CALL hp_* to MOV DI, API_ID / INT 80h.
; This file is intentionally not included by kernel/kernel.asm.
