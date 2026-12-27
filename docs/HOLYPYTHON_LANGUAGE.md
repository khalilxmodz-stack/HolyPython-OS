# HolyPython Language — Initial Design Draft

**Status:** proposal only. This document describes the intended language; no HolyPython compiler or runtime is implemented yet.

## 1. Goal

HolyPython is intended to be a small, low-level systems language for the HolyPython OS. Its first native target is 16-bit x86 Real Mode. The design favors explicit machine behavior over convenience features that hide runtime costs.

The name does not mean that the language is Python-compatible. Its syntax and execution model are designed independently.

## 2. Design rules

- No garbage collector.
- No implicit heap allocation.
- No hidden exceptions or background runtime.
- Integer widths are explicit.
- Near and far pointers are distinct types.
- Raw memory, port I/O and interrupt operations require an explicit unsafe block.
- The compiler must diagnose implicit narrowing and invalid pointer conversions.
- A program should be able to use fixed-size data and direct hardware access without a large standard runtime.

## 3. Initial scalar and memory types

| Type | Meaning |
| --- | --- |
| **u8 / i8** | Unsigned / signed 8-bit integer |
| **u16 / i16** | Unsigned / signed 16-bit integer |
| **u32 / i32** | 32-bit integer, lowered as multiple 16-bit operations when required |
| **bool** | Boolean value |
| **void** | No return value |
| **near_ptr<T>** | 16-bit offset in the current data segment |
| **far_ptr<T>** | Segment:offset pointer for Real Mode memory |
| **[T; N]** | Fixed-size array of N elements |

The exact layout and ABI rules remain provisional until the compiler prototype is tested.

## 4. Proposed syntax

A source file uses the **.holy** extension.

The **module** keyword declares a module name. Functions use explicit parameter and return types. Local variables require an explicit type.

**let counter: u16 = 3;**

Control flow initially includes **if**, **else**, **while**, **break**, **continue** and **return**.

Example:

\`\`\`holy
module demo;

fn countdown(start: u16) -> u16 {
    let value: u16 = start;

    while value > 0 {
        value = value - 1;
    }

    return value;
}
\`\`\`

## 5. Explicit hardware access

Hardware access is not available implicitly in ordinary safe code. Low-level modules must state that they are operating unsafely.

Proposed form:

\`\`\`holy
unsafe {
    let video: far_ptr<u8> = far_ptr(0xA000, 0x0000);
    video[0] = 4;
}
\`\`\`

This is illustrative syntax, not executable code. The exact constructor and pointer indexing rules must be finalized before implementation.

## 6. Initial compiler direction

The planned compiler pipeline is:

1. Lexer: convert source characters into tokens with source locations.
2. Parser: build a small abstract syntax tree.
3. Semantic analysis: resolve names, types, scopes and pointer rules.
4. Lowering: convert typed statements into a simple machine-independent intermediate form.
5. 16-bit x86 backend: emit NASM-compatible assembly or machine code.
6. Link/build stage: combine program code with the selected HolyPython OS runtime.

Early compiler versions should emit assembly text first. This makes generated instructions inspectable and allows NASM to remain the assembler while the native code generator is tested.

## 7. Provisional ABI

The first ABI proposal uses near calls within the current code segment, explicit 16-bit stack arguments, caller cleanup, and AX for scalar 8/16-bit return values. Far calls and far-pointer returns require an explicit declaration and will be finalized with the first backend.

No ABI rule is considered stable until a compiler test suite demonstrates it.

## 8. Non-goals for the first version

- Python compatibility.
- Automatic memory management.
- Dynamic reflection.
- Threads or async tasks.
- A large hosted standard library.
- Cross-platform general-purpose compilation.

The first milestone is a documented grammar and a host-side lexer/parser prototype. Native code generation follows only after the syntax, types and ABI have been tested.
