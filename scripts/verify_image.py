#!/usr/bin/env python3
"""Basic structural checks for HolyPython OS build outputs."""

from pathlib import Path
import sys

FLOPPY_SIZE = 1_474_560


def main() -> int:
    image = Path("build/HolyPythonOS.img")
    iso = Path("build/HolyPythonOS.iso")
    if not image.is_file():
        raise SystemExit("Missing build/HolyPythonOS.img")
    if image.stat().st_size != FLOPPY_SIZE:
        raise SystemExit("Floppy image has an unexpected size")
    with image.open("rb") as stream:
        boot_sector = stream.read(512)
    if boot_sector[510:512] != b"\x55\xaa":
        raise SystemExit("Invalid BIOS boot signature")
    if not iso.is_file() or iso.stat().st_size < 1024:
        raise SystemExit("Missing or invalid ISO image")
    print("PASS: floppy image size and BIOS signature")
    print(f"PASS: ISO image exists ({iso.stat().st_size} bytes)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
