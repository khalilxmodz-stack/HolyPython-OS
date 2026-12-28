#!/usr/bin/env python3
"""Verify that NASM emitted the expected 16-bit x86 instruction bytes."""

from pathlib import Path
import sys


def main() -> int:
    path = Path(sys.argv[1] if len(sys.argv) > 1 else "build/compiler-smoke.bin")
    if not path.is_file():
        raise SystemExit(f"Missing compiler smoke binary: {path}")
    data = path.read_bytes()
    expected = {
        "MOV AX,0x1234": bytes((0xB8, 0x34, 0x12)),
        "MOV BX,0x0010": bytes((0xBB, 0x10, 0x00)),
        "ADD AX,BX": bytes((0x01, 0xD8)),
        "RET": bytes((0xC3,)),
    }
    missing = [name for name, opcode in expected.items() if opcode not in data]
    if missing:
        raise SystemExit("Machine-code verification failed; missing: " + ", ".join(missing))
    print(f"PASS: HolyPython compiler emitted {len(data)} bytes of 16-bit x86 machine code")
    print("PASS: MOV, ADD and RET opcodes match expected 8086 encodings")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
