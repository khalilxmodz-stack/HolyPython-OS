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

## 7. FAT12 disk storage and HPX loader

The 1.44 MiB boot floppy contains a real FAT12 volume with a custom reserved kernel area:

- LBA 0: boot sector and FAT12 BPB.
- LBAs 1–63: reserved for the kernel.
- FAT #1: LBA 64–72.
- FAT #2: LBA 73–81.
- Root directory: LBA 82–95, 224 short entries.
- Data area: LBA 96 onward, 2,784 one-sector clusters.

The compiler emits standalone HPX0 files. The image builder installs every programs/*.hp build output as an 8.3 .HPX directory entry and allocates the necessary FAT12 cluster chain in both FAT copies.

Shell commands:

    DIR
    RUN
    RUN DEMO
    RUN DEMO.HPX

DIR displays up to ten HPX files from the root directory. RUN without a name displays the list and selection syntax. RUN NAME accepts either the basename or its explicit .HPX extension. Names are case-insensitive and limited to FAT 8.3 characters.

The FAT12 driver caches FAT #1 at physical 0000:0600 and the root directory at 0000:1800. It locates the matching 11-byte short name, reads its first cluster and follows the packed 12-bit FAT chain. One sector is read per cluster using BIOS INT 13h. File size in the directory determines the number of sectors loaded.

The full HPX file is loaded at CS:7FF8. This places the 8-byte HPX0 header at 7FF8 and the code at 8000, matching the compiler ORG address. The maximum file is 6000h bytes (5FF8h code bytes), leaving E000h–FFFFh for the stack and headroom.

The initial implementation is read-only and root-directory-only. Subdirectories, long filenames, file creation/deletion and write support are not yet implemented.

## 8. Current limitations

- Compiler is a host-side Python tool, not self-hosted.
- NASM performs final machine-code encoding.
- Register-based calc supports one binary operation per statement; more complex variable expressions need explicit intermediate calc statements.
- No signed comparisons, break/continue, macro system or full NASM syntax.
- FAT12 currently supports short 8.3 HPX files in the root directory only; no subdirectories, long filenames or write operations yet.
- HPX programs execute in the kernel's Real Mode segment with no memory protection; a faulty program can corrupt the kernel. The QEMU integration test checks DIR, loads DEMO, tests VGA/PIT/keyboard and then runs HELLO through a second FAT12 cluster chain.
- Boot disk access still uses BIOS services by design.
