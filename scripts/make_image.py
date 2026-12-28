#!/usr/bin/env python3
"""Build the BIOS floppy image with a fixed-slot HolyPython HPX executable."""

from __future__ import annotations

import argparse
import struct
from pathlib import Path

FLOPPY_SIZE = 1_474_560
SECTOR_SIZE = 512
MAX_KERNEL_SIZE = 56 * 1024
PROGRAM_SLOT_LBA = 128
PROGRAM_HEADER_SIZE = 8
PROGRAM_LOAD_LIMIT = 0x6000


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--boot", required=True, type=Path)
    parser.add_argument("--kernel", required=True, type=Path)
    parser.add_argument("--program", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()

    boot = args.boot.read_bytes()
    kernel = args.kernel.read_bytes()
    program = args.program.read_bytes()

    if len(boot) != SECTOR_SIZE or boot[510:512] != b"\x55\xaa":
        raise SystemExit("Boot sector must be 512 bytes and end with the 0xAA55 signature")
    if not kernel:
        raise SystemExit("Kernel binary is empty")
    if len(kernel) > MAX_KERNEL_SIZE:
        raise SystemExit(f"Kernel exceeds the 56 KiB limit: {len(kernel)}")
    if len(kernel) > PROGRAM_SLOT_LBA * SECTOR_SIZE - SECTOR_SIZE:
        raise SystemExit("Kernel overlaps the reserved executable slot")
    if len(program) < PROGRAM_HEADER_SIZE:
        raise SystemExit("HolyPython executable is missing its HPX header")
    magic, entry_offset, code_size = struct.unpack("<4sHH", program[:PROGRAM_HEADER_SIZE])
    if magic != b"HPX0":
        raise SystemExit("Invalid HolyPython executable signature (expected HPX0)")
    if code_size == 0 or code_size > PROGRAM_LOAD_LIMIT:
        raise SystemExit(f"HPX code size must be 1..{PROGRAM_LOAD_LIMIT} bytes")
    if entry_offset >= code_size:
        raise SystemExit("HPX entry point lies outside the code image")
    code = program[PROGRAM_HEADER_SIZE:]
    if len(code) != code_size:
        raise SystemExit(f"HPX code length mismatch: header={code_size}, actual={len(code)}")

    image = bytearray(FLOPPY_SIZE)
    image[:SECTOR_SIZE] = boot
    image[SECTOR_SIZE : SECTOR_SIZE + len(kernel)] = kernel

    # LBA 128 contains the header; code starts at the next whole sector (LBA 129).
    slot_offset = PROGRAM_SLOT_LBA * SECTOR_SIZE
    image[slot_offset : slot_offset + PROGRAM_HEADER_SIZE] = program[:PROGRAM_HEADER_SIZE]
    code_offset = slot_offset + SECTOR_SIZE
    if code_offset + len(code) > len(image):
        raise SystemExit("HolyPython executable does not fit in the floppy image")
    image[code_offset : code_offset + len(code)] = code

    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_bytes(image)

    sectors = (len(kernel) + SECTOR_SIZE - 1) // SECTOR_SIZE
    program_sectors = (len(code) + SECTOR_SIZE - 1) // SECTOR_SIZE
    print(f"Created {args.output} ({FLOPPY_SIZE} bytes)")
    print(f"Kernel: {len(kernel)} bytes, {sectors} sectors")
    print(f"PROGRAM.HPX: {code_size} code bytes, {program_sectors} sectors at LBA {PROGRAM_SLOT_LBA + 1}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
