# HolyPython — Assembly-Near Systems Language

**Status:** v0.6 compiler and QEMU-tested fixed-slot executable loader. HolyPython is a custom low-level systems language for HolyPython OS. It is not Python-compatible and is not a renamed assembler.

## 1. Language identity and memory model

The first target is 16-bit x86 Real Mode. The source syntax stays close to Intel assembly, with small explicit constructs for constants, typed data, procedures, structured control flow and arithmetic expressions.

- The programmer chooses addresses, segments and memory widths.
- The programmer controls stack allocation and stack-pointer updates.
- No garbage collector, implicit heap allocation, pointer relocation or automatic raw-memory bounds checks.
- No hidden procedure prologue, epilogue, stack frame or implicit RET.
- Instruction order is preserved. NASM performs final operand validation and machine-code encoding.

An invalid address can crash or corrupt the system. This is expected low-level behavior, not a memory-safety guarantee.

## 2. Basic syntax

    const VIDEO_SEGMENT = 0xA000
    data pixels: u16 = 64000

    proc main
        mov ax, VIDEO_SEGMENT
        mov es, ax
        xor di, di
        mov cx, pixels
        mov al, 4
        rep stosb
        ret
    endproc

proc/endproc only mark the procedure range. The programmer writes all register setup, CALL, RET, stack operations and segment setup explicitly.

## 3. Structured control flow

HolyPython v0.6 supports:

    if ax == 0
        mov bx, 1
    else
        mov bx, 2
    endif

    while cx > 0
        dec cx
    endwhile

Conditions support ==, !=, <, <=, > and >=. Comparisons are unsigned. The compiler emits CMP and the corresponding inverse conditional branch. For example, if ax == 3 emits cmp ax, 3 followed by jne to the false branch. A while emits a top label, CMP, an exit branch, the body and a back jump.

Blocks can be nested. else is optional and may appear once per if. Blocks must close before endproc. break, continue, signed comparisons and short-circuit logical operators are not yet supported.

## 4. Arithmetic expressions

Use calc REGISTER = expression to explicitly write the result into a 16-bit general-purpose register (AX, BX, CX, DX, SI, DI or BP).

    calc ax = 2 + 3 * 4
    calc bx = ax + 10
    calc ax = bx * cx
    calc ax = bx / cx
    calc dx = bx % cx
    calc si = (0x20 + 4) ^ 3

Constant-only expressions support parentheses and operator precedence for + - * / % & | ^; they are folded into one immediate value. Register expressions currently support one binary operation whose operands are a register or integer literal.

| Operation | Destination | Generated behavior |
| --- | --- | --- |
| +, - | Any supported destination register | MOV if needed, then ADD/SUB |
| &, \|, ^ | Any supported destination register | MOV if needed, then AND/OR/XOR |
| * | AX only | Unsigned MUL; high half is returned in DX |
| / | AX only | Unsigned DIV; quotient in AX |
| % | DX only | Unsigned DIV; remainder in DX |

MUL/DIV have native x86 implicit-register behavior. DIV consumes DX:AX; the generated code clears DX before division. Some calculations use one documented scratch register selected from BX/CX/SI/DI/BP. The compiler reports an error if no scratch register is available. The caller must treat documented scratch and implicit registers as clobbered. No stack temporary is inserted.

Division by a runtime zero divisor raises the native CPU divide error. Constant division by zero is rejected at compile time. Arithmetic is 16-bit; results naturally wrap according to x86 register width.

## 5. Lexer, parser and backend

- holy/lexer.py: line/column-aware tokens, identifiers, numbers, strings, character literals, operators, punctuation and comments.
- holy/parser.py: validates procedure boundaries, nested if/while blocks, labels, declarations, conditions and instruction vocabulary.
- holy/compiler.py: emits NASM 16-bit assembly and standalone HPX0 executables.
- NASM: performs final machine-code encoding. The compiler does not yet encode x86 bytes itself and is not self-hosted.

Use:

    python3 -m holy.hpcc source.hp -o build/source.asm
    python3 -m holy.hpcc source.hp -o build/PROGRAM.HPX --emit hpx --require-main

For HPX output the code is assembled for origin 0x8000, begins with a jump to proc main, and calls kernel APIs through INT 80h. The HPX header stores a 16-bit entry offset and code size.

## 6. Kernel APIs and system interrupt

The standalone API call syntax is:

    call hp_vga_fill_rect

For an HPX executable, the backend lowers this source instruction to:

    mov di, 3
    int 0x80

DI contains the API number. All other documented API arguments remain in their documented registers. The kernel installs the INT 80h vector and dispatches the call to the direct VGA, PIT or keyboard routine. Unknown API IDs return with carry set.

The table and register calling convention are documented in docs/HOLYPYTHON_ABI.md.

## 7. Disk executable format and loader

The build compiles programs/demo.hp to build/PROGRAM.HPX, then places it in a reserved region of the boot floppy. This is a fixed single-file slot, not a filesystem:

- LBA 128, CHS 3/1/3: 8-byte HPX0 header.
- LBA 129 onward, CHS 3/1/4 onward: flat code bytes.
- Loader destination: CS:8000, with CS equal to the kernel segment.
- Maximum payload: 0x6000 bytes. The upper 8 KiB of the 64 KiB segment stays reserved for the stack.
- RUN reads and validates the header, reads the payload sector-by-sector with BIOS INT 13h retries, then calls the near entry point.

Because code and kernel share the same segment, program data labels use the fixed ORG address and kernel APIs can safely access program strings through DS:SI. A future FAT12 implementation will replace the reserved slot and allow multiple named .HPX files.

## 8. Current limitations

- Compiler is a host-side Python tool, not self-hosted.
- NASM performs final machine-code encoding.
- Register-based calc supports one binary operation per statement; more complex variable expressions need explicit intermediate calc statements.
- No signed comparisons, break/continue, macro system or full NASM syntax.
- The boot disk contains one HPX executable slot, not FAT12 directory/file support.
- HPX programs execute in the kernel's Real Mode segment with no memory protection; a faulty program can corrupt the kernel. The automated QEMU test verifies RUN, VGA, PIT and keyboard API interaction.
- Boot disk access still uses BIOS services by design.
