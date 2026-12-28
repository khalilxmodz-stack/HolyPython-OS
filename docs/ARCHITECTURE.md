# HolyPython OS Architecture — v0.6

## Boot and runtime layout

1. BIOS loads the boot sector at 0000:7C00.
2. The bootloader records the BIOS drive number at physical address 0000:0500 and reads the kernel beginning at floppy LBA 1 into 1000:0000.
3. The kernel sets CS/DS/ES/SS and initializes the stack near 1000:FFFE.
4. The kernel installs the PIT IRQ0 handler, PS/2 keyboard IRQ1 handler and the INT 80h software API vector.
5. The VGA driver programs Mode 13h, its DAC palette and the direct framebuffer text renderer.
6. The shell accepts RUN. The loader reads the HPX0 header at LBA 128 and program bytes from LBA 129 onward using BIOS INT 13h.
7. The HPX0 program is loaded into the kernel's existing CS segment at offset 8000h. Its first instruction is a jump to proc main.
8. The program executes in the same 16-bit segment as the kernel. A near CALL from the shell is matched by the program's explicit RET.
9. Program API calls are lowered by the host compiler to MOV DI, api_id / INT 80h. The kernel interrupt dispatcher calls the appropriate VGA, PIT or keyboard routine and returns with IRET.

## HPX0 disk slot

The v0.6 floppy uses a fixed single-executable layout, not FAT12:

- Boot sector: LBA 0.
- Kernel: LBA 1 onward, maximum 64 sectors (32 KiB).
- HPX0 header: LBA 128 (CHS cylinder 3, head 1, sector 3).
- HPX0 code: LBA 129 onward (CHS cylinder 3, head 1, sector 4 onward).
- Loader address: segment 1000h, offset 8000h.
- Maximum code image: 6000h bytes (24 KiB).
- Memory from offset E000h to FFFFh remains reserved for the kernel stack and headroom.

The build places the eight-byte HPX0 header in the reserved header sector and starts the code payload at the next full sector. The loader reads the whole header sector into safe low memory at 0000:0600, copies only the eight-byte header into kernel data, then reads code into 1000:8000. This avoids overwriting kernel code with the remainder of the 512-byte header sector. Each sector read uses BIOS retries and drive reset on errors. The loader validates the signature, entry offset and code size before executing the program.

The shared segment means HPX labels assembled with ORG 8000h address their loaded data directly through DS. The loader is intentionally limited to one fixed program slot. A FAT12 implementation is a later milestone.

## HolyPython compiler

The host-side Python compiler contains three main stages:

- Lexer: identifiers, numeric/string/character literals, operators, punctuation and source coordinates.
- Parser: procedure boundaries, nested if/else/endif and while/endwhile blocks, declarations, labels and instruction validation.
- Backend: NASM-compatible 16-bit source, control-flow labels, arithmetic instructions, constant folding and HPX0 output.

NASM performs final x86 opcode encoding. For HPX builds the backend uses ORG 8000h, emits an initial jump to main, and lowers kernel API calls to the INT 80h syscall convention. The compiler does not add stack frames, implicit RET instructions or a heap.

## Structured control flow

- if: CMP followed by an inverse conditional jump to the false branch.
- else: unconditional jump to the end plus the false label.
- endif: closes the false/end label.
- while: top label, CMP, exit branch, body, back jump and end label.

Conditions are unsigned 16-bit comparisons. Comparisons involving memory operands may need explicit BYTE/WORD size annotations for NASM.

## Arithmetic lowering

The calc statement writes a result into AX, BX, CX, DX, SI, DI or BP. Constant-only expressions fold to an immediate. Register expressions currently contain one binary operator.

- + / - / & / | / ^ use destination MOV plus ADD/SUB/AND/OR/XOR.
- * uses unsigned MUL and requires AX as destination; DX:AX is the implicit result.
- / uses unsigned DIV and requires AX; the generated sequence prepares DX:AX and puts the quotient in AX.
- % uses unsigned DIV and requires DX as destination; the remainder stays in DX.

Some forms use a documented scratch register. No stack frame or hidden stack temporary is generated. Runtime division by zero remains a native divide exception.

## Kernel hardware APIs

The INT 80h API ID is passed in DI. The remaining argument registers match the underlying driver interface:

| Subsystem | APIs |
| --- | --- |
| VGA | set mode, set palette, fill rectangle, put pixel, print text |
| PIT | read ticks, read seconds, sleep ticks |
| PS/2 keyboard | get key event, get ASCII character, set LEDs |

See docs/HOLYPYTHON_ABI.md for exact IDs and register contracts.

## Hardware notes and remaining limitations

- Bootloader and HPX loader use BIOS disk INT 13h; bootloader text uses BIOS INT 10h.
- After kernel startup, VGA rendering is direct hardware/framebuffer I/O; no BIOS INT 10h graphics or text calls are made by the kernel driver.
- The keyboard driver owns IRQ1/INT 09h; the shell does not use BIOS INT 16h.
- The PIT driver owns IRQ0/INT 08h and chains the BIOS time handler fractionally.
- Programs execute in the kernel's Real Mode segment without memory protection. A broken executable can corrupt kernel memory or its stack.
- The disk has one fixed executable slot. No FAT12, directory listing, multiple files, USB or general filesystem is implemented yet.
- The compiler is not self-hosted; NASM performs final machine-code encoding.
- The GitHub Actions QEMU smoke test verifies boot, the RUN command, external HPX loading, VGA drawing, PIT delay and PS/2 key input.
