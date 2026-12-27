#!/usr/bin/env python3
"""Build a 1.44 MB BIOS floppy image containing the boot sector and kernel."""

from __future__ import annotations

import argparse
from pathlib import Path

FLOPPY_SIZE = 1_474_560
SECTOR_SIZE = 512
# Leave at least 8 KiB between the kernel end and the top-of-segment stack.
MAX_KERNEL_SIZE = 56 * 1024


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--boot", required=True, type=Path)
    parser.add_argument("--kernel", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()

    boot = args.boot.read_bytes()
    kernel = args.kernel.read_bytes()

    if len(boot) != SECTOR_SIZE:
        raise SystemExit(f"Boot sector must be exactly {SECTOR_SIZE} bytes; got {len(boot)}")
    if boot[510:512] != b"\x55\xaa":
        raise SystemExit("Boot sector is missing the 0xAA55 BIOS signature")
    if not kernel:
        raise SystemExit("Kernel binary is empty")
    if len(kernel) > MAX_KERNEL_SIZE:
        raise SystemExit(
            f"Kernel exceeds the 56 KiB limit (8 KiB stack headroom): {len(kernel)} bytes"
        )
    if SECTOR_SIZE + len(kernel) > FLOPPY_SIZE:
        raise SystemExit("Kernel does not fit in a 1.44 MB floppy image")

    image = bytearray(FLOPPY_SIZE)
    image[:SECTOR_SIZE] = boot
    image[SECTOR_SIZE : SECTOR_SIZE + len(kernel)] = kernel

    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_bytes(image)

    sectors = (len(kernel) + SECTOR_SIZE - 1) // SECTOR_SIZE
    print(f"Created {args.output} ({FLOPPY_SIZE} bytes)")
    print(f"Kernel: {len(kernel)} bytes, {sectors} sectors (maximum 112)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
