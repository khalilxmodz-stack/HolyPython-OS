# HolyPython — Assembly-Near Systems Language

**Status:** design specification draft. HolyPython is a custom language for HolyPython OS. It is not Python-compatible and is not a renamed assembler.

## 1. Language identity

HolyPython is a low-level systems language whose syntax is intentionally close to Intel x86 Assembly. Its source should feel familiar to assembly programmers, while a small grammar adds consistency for constants, data declarations, procedures and modules.

The first target is 16-bit x86 Real Mode. Later targets may include explicitly selected 32-bit or protected-mode environments, without silently changing the memory model.

## 2. Non-negotiable memory control

The programmer has full explicit control of memory operations.

- The programmer chooses the address and segment.
- The programmer chooses byte, word or dword access width.
- The programmer controls stack allocation and stack pointer updates.
- The programmer chooses when memory is reserved and released.
- Raw pointers are never silently relocated.
- No garbage collector or automatic memory manager.
- No implicit heap allocation.
- No hidden stack frames or hidden temporary buffers.
- No automatic bounds checks on raw memory access.
- No implicit pointer conversion or automatic ownership insertion.
- The compiler preserves explicit reads, writes, port I/O and instruction order unless an optimization is explicitly requested and proven semantics-preserving.

An invalid address can crash or corrupt the system. This is expected low-level behavior, not a promise of memory safety.

## 3. Proposed syntax

A source file uses the .hp extension.

~~~holypython
section .text
global _start

_start:
    mov ax, 0xA000
    mov es, ax
    xor di, di

    mov cx, 64000
    mov al, 0x04
    rep stosb

halt:
    cli
    hlt
    jmp halt
~~~

The instruction forms are assembly-like. HolyPython adds a small set of language constructs, but does not rewrite source into a Python-like execution model.

## 4. Small language-level additions

The initial grammar may support:

- const NAME = value; for compile-time constants.
- data NAME: u16 = value; for explicitly placed or section-relative data.
- proc name and endproc as readable procedure delimiters.
- extern symbol and global symbol.
- include "file.hp" for source inclusion.
- Numeric literals in decimal, hexadecimal (0x), binary (0b) and character form.

All additions must have deterministic output and documented storage behavior. No variable declaration may imply heap allocation.

## 5. Memory operands

Memory operands retain explicit widths and addresses:

~~~holypython
mov al, byte [0x0200]
mov word [0x0300], 0x1234
mov ax, word [ds:si]
mov byte [es:di], 0x0F
~~~

Byte, word and dword select operand width. Segment overrides remain explicit. Direct addresses and offsets retain the exact values specified by the programmer.

Named aliases for addresses must resolve to the exact chosen address and must not allocate storage implicitly.

## 6. Registers and instruction set

The initial target exposes 16-bit x86 registers AX, BX, CX, DX, SI, DI, BP, SP, CS, DS, ES and SS, plus explicit flags and interrupt control.

Mnemonics should stay close to Intel syntax: MOV, LEA, PUSH, POP, ADD, SUB, CMP, TEST, AND, OR, XOR, SHL, SHR, IN, OUT, INT, IRET, CALL, RET, JMP, conditional jumps, LOOP, REP, LODSB and STOSB.

The selected CPU target determines legal instructions. The compiler must not silently emit newer CPU instructions for an older target.

## 7. Sections and data

| Directive | Meaning |
| --- | --- |
| section .text | Code bytes |
| section .data | Initialized data |
| section .bss | Reserved storage with explicit size |
| db | Emit bytes |
| dw | Emit 16-bit words |
| dd | Emit 32-bit values |
| resb / resw | Reserve exact byte/word counts |
| equ | Define a constant without storage |
| org | Set output origin |
| global / extern | Export/import symbols |

The exact directive syntax will be frozen before parser implementation.

## 8. Procedures and stack

Calls, returns, pushes and pops remain visible. HolyPython does not create a stack frame automatically. Near/far procedure kind and register-preservation rules must be declared explicitly.

A future ABI document will define parameter locations and return registers. A procedure that uses the stack must do so visibly or opt into a documented calling convention.

## 9. Compiler plan

1. Lexer: instructions, registers, identifiers, labels, literals, memory operands and directives.
2. Parser: compact syntax tree preserving operand width, segment override and source order.
3. Semantic validation: symbol resolution and target instruction checks.
4. Backend: first emit inspectable NASM-compatible assembly.
5. Assembler/link stage: produce flat binaries and later link programs into the OS.

The first compiler milestone should compile small direct-VGA, PIT and keyboard examples.

## 10. Explicit non-goals

- Python compatibility or Python bytecode.
- Garbage collection or reference counting.
- Automatic memory allocation.
- Automatic bounds checks for raw memory.
- Implicit stack frames.
- Hidden runtime services.
- Mandatory high-level control-flow abstractions.

HolyPython aims to make the machine visible to the programmer. Its compiler should behave like a transparent code-generation tool, not a hidden runtime.
