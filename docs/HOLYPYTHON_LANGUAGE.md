# HolyPython — Assembly-Near Systems Language

**Status:** compiler prototype implemented in v0.5-dev. HolyPython is a custom low-level language for HolyPython OS. It is not Python-compatible and is not a renamed assembler.

## 1. Language identity

HolyPython is designed for 16-bit x86 Real Mode systems programming. Its syntax stays close to Intel assembly while adding a few explicit constructs for constants, data declarations and procedure boundaries. The compiler is currently a host-side Python 3 tool (python3 -m holy.hpcc); it emits inspectable NASM source, and NASM performs final instruction encoding.

## 2. Non-negotiable memory control

- The programmer chooses addresses, segments and access widths.
- The programmer controls stack allocation and stack-pointer updates.
- Raw pointers are never silently relocated.
- No garbage collector, implicit heap allocation or automatic memory manager.
- No hidden stack frames, hidden temporary buffers or automatic bounds checks on raw memory.
- No implicit pointer conversion or ownership insertion.
- Source instruction order is preserved. No optimization pass reorders hardware operations.

An invalid address can crash or corrupt the system. This is expected low-level behavior, not a promise of memory safety.

## 3. First supported syntax

Source files use the .hp extension. The first grammar supports one statement per line, optional labels and comments starting with semicolon or hash.

    const VIDEO_SEGMENT = 0xA000
    data pixel: u8 = 0x0F

    proc main
        mov ax, VIDEO_SEGMENT
        mov es, ax
        xor di, di
        mov cx, 64000
        mov al, 0x04
        rep stosb
        ret
    endproc

proc and endproc only delimit a procedure. They do not insert a prologue, epilogue, RET, stack frame, register save or hidden allocation. The programmer writes RET and all stack instructions explicitly.

Supported language constructs:

- const NAME = expression — emits an assembler-time constant (equ).
- data NAME: u8|u16|u32 = expression — explicitly emits db, dw or dd storage.
- proc NAME / endproc — procedure labels, with no automatic calling convention.
- extern SYMBOL — accepted only for documented kernel API names resolved in the kernel assembly unit.
- global SYMBOL — metadata only; flat binary output has no object-file export table.
- Labels such as loop_start: and local NASM labels such as .again:.

NASM-compatible directives accepted directly include bits, org, section, db, dw, dd, resb, resw, equ and align. The instruction vocabulary is an 8086-oriented subset including MOV, LEA, PUSH/POP, arithmetic and logic, shifts, branches, CALL/RET, IN/OUT, INT/IRET, string operations and interrupt-control instructions. NASM validates operand forms and selects the final encoding.

Numeric literals support decimal, 0x hexadecimal, 0b binary, and quoted character/string forms. Parser errors report source line and column.

## 4. Explicit memory operands

Memory operands retain their exact specified form:

    mov al, byte [0x0200]
    mov word [0x0300], 0x1234
    mov ax, word [ds:si]
    mov byte [es:di], 0x0F

The compiler does not insert bounds checks or pointer arithmetic. The programmer is responsible for valid addresses and operand sizes.

## 5. Compiler pipeline

1. Lexer (holy/lexer.py): tokens and source locations for identifiers, registers, literals, strings, punctuation and comments.
2. Parser (holy/parser.py): validates procedure structure, labels, constants, explicit data declarations, instruction vocabulary and balanced memory operands.
3. Compiler/backend (holy/compiler.py): emits NASM-compatible 16-bit source with no hidden runtime code.
4. Assembler: NASM converts the source into real 16-bit x86 machine-code bytes. A standalone flat binary is available with --emit bin.
5. Kernel integration: programs/demo.hp is compiled during make; generated assembly is included in the same kernel binary and called by the shell RUN command.

The compiler is not yet self-hosted, and v0.5 does not provide a general linker or a filesystem-backed runtime loader. The demonstration program is compiled into the kernel at build time, not loaded dynamically from disk.

## 6. Kernel APIs

The first target exposes explicit, register-based aliases:

- VGA: hp_vga_set_mode, hp_vga_set_palette, hp_vga_fill_rect, hp_vga_put_pixel, hp_vga_print_at.
- PIT: hp_pit_get_ticks, hp_pit_get_seconds, hp_pit_sleep_ticks.
- PS/2 keyboard: hp_keyboard_get_key, hp_keyboard_get_char, hp_keyboard_set_leds.

They are direct aliases to the existing kernel functions. No arguments are automatically pushed or converted. See docs/HOLYPYTHON_ABI.md for exact registers and return values.

## 7. Build and use

    python3 -m holy.hpcc programs/demo.hp -o build/demo.asm --require-main
    python3 -m holy.hpcc programs/compiler_smoke.hp -o build/smoke.bin --emit bin --require-main
    make clean
    make all
    make check

Inside HolyPython OS, type RUN to execute the compiled demonstration. It draws through VGA, sleeps using PIT ticks, then waits for one keyboard character and displays it.

## 8. Current limitations

- The host compiler is implemented in Python 3; it is not self-hosting yet.
- NASM performs final x86 instruction encoding and reports operand/encoding errors.
- The parser supports a small assembly-near subset, not all NASM macros or all x86 mnemonics.
- No general object linker, module loader or runtime filesystem loader yet.
- No automatic C ABI, stack frame, register convention or memory safety layer.
- Runtime boot and keyboard interaction still require a QEMU or physical-hardware test; CI currently validates builds and binary structure.

HolyPython aims to make the machine visible to the programmer. The compiler is a transparent code-generation tool, not a hidden runtime.
