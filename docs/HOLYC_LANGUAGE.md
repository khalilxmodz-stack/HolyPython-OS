# HolyC — Assembly-Oriented Systems Language

**Status:** initial design direction. This is a custom language proposal for HolyPython OS, not a claim that a compiler already exists. It is also distinct from the HolyC language used by TempleOS.

## 1. Purpose

HolyC is intended to be a small, direct, low-level language for writing kernel code, hardware drivers, VGA routines and console software for 16-bit x86 Real Mode.

The syntax should feel much closer to Intel Assembly than to Python or a high-level C dialect. The programmer must be able to see and control the machine state and memory layout.

## 2. Core rules

- Intel-style instruction spelling and operand order.
- Explicit use of AX, BX, CX, DX, SI, DI, BP, SP, segment registers and flags.
- Explicit memory operands with byte, word or dword widths.
- Explicit segment:offset addressing for far memory.
- Labels and conditional/unconditional jumps.
- Explicit stack manipulation and call/return behavior.
- Static data declarations and assembler-like directives.
- No garbage collector, implicit heap, hidden allocation or automatic object lifetime.
- No automatic stack frame unless the source requests one.
- No implicit pointer conversion or hidden bounds checks in raw-memory operations.
- The programmer chooses where data is stored and when memory is read or written.

HolyC is not intended to emulate Python syntax or silently behave like a high-level C runtime.

## 3. Proposed source style

A HolyC source file uses the .hc extension.

Example:

~~~holyc
section .text
global _start

_start:
    mov ax, 0xA000
    mov es, ax
    xor di, di

    mov cx, 64000
    mov al, 0x04
    rep stosb

.halt:
    cli
    hlt
    jmp .halt
~~~

This example is illustrative. The exact directive spellings and accepted instruction set will be locked by the grammar before the compiler is implemented.

## 4. Memory model

Memory access is explicit. The programmer selects the address, width and segment.

Proposed operand forms:

~~~holyc
mov al, byte [0x0200]
mov word [0x0300], 0x1234
mov ax, word [ds:si]
mov byte [es:di], 0x0F
~~~

The compiler must preserve the requested operand width and segment override. It must not insert automatic allocation, pointer relocation, garbage collection or implicit bounds checking into a raw memory operation.

The programmer is responsible for selecting valid addresses and for respecting the hardware and Real Mode memory map.

## 5. Registers and instructions

The initial language should expose the standard 16-bit x86 register set and the instruction subset supported by the selected CPU target.

The first target is 16-bit x86 Real Mode on 8086-compatible instructions where practical. Later 80186/286/386 extensions must be opt-in or target-selected rather than silently emitted.

Instructions such as MOV, LEA, PUSH, POP, ADD, SUB, CMP, TEST, AND, OR, XOR, SHL, SHR, IN, OUT, INT, IRET, CALL, RET, JMP, Jcc, LOOP, REP, LODSB and STOSB should be directly expressible.

## 6. Data and layout directives

The initial proposal includes assembler-like declarations:

| Directive | Meaning |
| --- | --- |
| **DB** | Emit byte data |
| **DW** | Emit 16-bit data |
| **DD** | Emit 32-bit data |
| **RESB** | Reserve bytes |
| **RESW** | Reserve words |
| **EQU** | Define a constant |
| **ORG** | Set an output origin |
| **SECTION** | Select code/data/BSS section |
| **GLOBAL** | Export a symbol |
| **EXTERN** | Import a symbol |

A later design decision will establish whether HolyC uses NASM-compatible syntax exactly or a smaller, independently specified subset.

## 7. Functions and control flow

The first compiler prototype should keep control flow explicit. Labels and jumps are always available. Higher-level constructs may be added only when their generated instructions are deterministic and documented.

Near and far procedures must be declared explicitly. Register preservation, stack cleanup and return-value conventions must be visible in source or in a documented ABI declaration. The compiler must not silently create hidden stack frames.

## 8. Compiler pipeline

1. Lexer: tokenize instructions, registers, labels, literals, memory operands and directives.
2. Parser: build an instruction/data representation while preserving operand widths and explicit addressing.
3. Semantic checks: validate operand forms, symbol definitions and target CPU support.
4. Encoder/backend: initially emit NASM-compatible assembly text for inspection.
5. Assembler/link stage: produce a flat binary and link it into the OS image or a standalone program image.

The first prototype should compile a tiny VGA program and a simple IRQ-safe routine before any broad language features are added.

## 9. Non-goals

- Python compatibility.
- Automatic memory management.
- Hidden allocation or implicit object constructors.
- An optimizing compiler that changes programmer-visible machine state without a documented rule.
- Mandatory high-level abstractions around direct memory and port I/O.

The priority is predictable machine code and complete, explicit memory control.
