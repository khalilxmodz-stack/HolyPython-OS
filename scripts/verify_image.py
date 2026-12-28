#!/usr/bin/env python3
"""Structural checks for the HolyPython OS floppy and El Torito ISO images."""

from pathlib import Path
import sys

FLOPPY_SIZE = 1_474_560
ISO_SECTOR_SIZE = 2048


def read_iso_sector(path: Path, sector: int) -> bytes:
    with path.open("rb") as stream:
        stream.seek(sector * ISO_SECTOR_SIZE)
        return stream.read(ISO_SECTOR_SIZE)


def main() -> int:
    image = Path("build/HolyPythonOS.img")
    iso = Path("build/HolyPythonOS.iso")

    if not image.is_file():
        raise SystemExit("Missing build/HolyPythonOS.img")

    image_data = image.read_bytes()
    if len(image_data) != FLOPPY_SIZE:
        raise SystemExit(f"Floppy image must be {FLOPPY_SIZE} bytes; got {len(image_data)}")
    if image_data[510:512] != b"\x55\xaa":
        raise SystemExit("Invalid BIOS boot signature")
    kernel_data = image_data[512:]
    if not any(kernel_data):
        raise SystemExit("Kernel area is empty")
    for marker in (b"HOLYPYTHON CODE IS RUNNING\x00", b"PRESS A KEY TO TEST IRQ1\x00"):
        if marker not in kernel_data:
            raise SystemExit("Kernel is missing the compiled HolyPython demo data")

    if not iso.is_file():
        raise SystemExit("Missing build/HolyPythonOS.iso")
    if iso.stat().st_size < 20 * ISO_SECTOR_SIZE:
        raise SystemExit("ISO is too small to contain its boot descriptors")

    # ISO 9660 Primary Volume Descriptor is at logical sector 16.
    pvd = read_iso_sector(iso, 16)
    if len(pvd) != ISO_SECTOR_SIZE or pvd[0] != 1 or pvd[1:6] != b"CD001" or pvd[6] != 1:
        raise SystemExit("ISO is missing a valid ISO 9660 primary volume descriptor")

    # El Torito Boot Record Volume Descriptor is normally at logical sector 17.
    boot_record = read_iso_sector(iso, 17)
    if (
        len(boot_record) != ISO_SECTOR_SIZE
        or boot_record[0] != 0
        or boot_record[1:6] != b"CD001"
        or boot_record[6] != 1
        or b"EL TORITO SPECIFICATION" not in boot_record[7:39]
    ):
        raise SystemExit("ISO is missing its El Torito boot record")

    catalog_lba = int.from_bytes(boot_record[71:75], "little")
    catalog = read_iso_sector(iso, catalog_lba)
    if len(catalog) != ISO_SECTOR_SIZE:
        raise SystemExit("El Torito boot catalog is outside the ISO image")

    validation_entry = catalog[:32]
    checksum = sum(
        int.from_bytes(validation_entry[offset : offset + 2], "little")
        for offset in range(0, 32, 2)
    ) & 0xFFFF
    if validation_entry[0] != 0x01 or validation_entry[30:32] != b"\x55\xaa" or checksum != 0:
        raise SystemExit("El Torito validation entry is invalid")
    if catalog[32] != 0x88:
        raise SystemExit("El Torito default entry is not marked bootable")

    print("PASS: floppy image size, BIOS signature and non-empty kernel")
    print("PASS: compiled HolyPython VGA/PIT/keyboard demo linked into the kernel")
    print("PASS: ISO 9660 primary volume descriptor")
    print("PASS: El Torito boot record and boot catalog")
    print(f"PASS: ISO image ({iso.stat().st_size} bytes)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
