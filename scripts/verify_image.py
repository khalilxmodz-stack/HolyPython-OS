#!/usr/bin/env python3
"""Validate FAT12 metadata, all HPX cluster chains and the El Torito ISO."""

from __future__ import annotations

import math
from pathlib import Path
import struct
import sys

FLOPPY_SIZE = 1_474_560
SECTOR_SIZE = 512
ISO_SECTOR_SIZE = 2048
TOTAL_SECTORS = 2880
RESERVED = 64
FAT1_LBA = 64
FAT2_LBA = 73
ROOT_LBA = 82
ROOT_SECTORS = 14
ROOT_ENTRIES = 224
DATA_LBA = 96
DATA_CLUSTERS = TOTAL_SECTORS - DATA_LBA
HPX_HEADER = struct.Struct("<4sHH")


def read_iso_sector(path: Path, sector: int) -> bytes:
    with path.open("rb") as stream:
        stream.seek(sector * ISO_SECTOR_SIZE)
        return stream.read(ISO_SECTOR_SIZE)


def fat12_get(fat: bytes, cluster: int) -> int:
    offset = cluster + cluster // 2
    value = fat[offset] | (fat[offset + 1] << 8)
    if cluster & 1:
        value >>= 4
    return value & 0x0FFF


def validate_fat12(image: bytes) -> None:
    if len(image) != FLOPPY_SIZE:
        raise SystemExit(f"FAT12 image must be {FLOPPY_SIZE} bytes; got {len(image)}")
    boot = image[:SECTOR_SIZE]
    if boot[510:512] != b"\x55\xAA":
        raise SystemExit("Invalid BIOS boot signature")

    bpb = (
        struct.unpack_from("<H", boot, 11)[0],
        boot[13],
        struct.unpack_from("<H", boot, 14)[0],
        boot[16],
        struct.unpack_from("<H", boot, 17)[0],
        struct.unpack_from("<H", boot, 19)[0],
        struct.unpack_from("<H", boot, 22)[0],
        struct.unpack_from("<H", boot, 24)[0],
        struct.unpack_from("<H", boot, 26)[0],
    )
    if bpb != (512, 1, RESERVED, 2, ROOT_ENTRIES, TOTAL_SECTORS, 9, 18, 2):
        raise SystemExit(f"Unexpected FAT12 BPB geometry: {bpb}")
    if boot[54:62] != b"FAT12   ":
        raise SystemExit("BPB filesystem type label is not FAT12")
    if not any(image[SECTOR_SIZE : RESERVED * SECTOR_SIZE]):
        raise SystemExit("Reserved kernel area is empty")

    fat1 = image[FAT1_LBA * SECTOR_SIZE : (FAT1_LBA + 9) * SECTOR_SIZE]
    fat2 = image[FAT2_LBA * SECTOR_SIZE : (FAT2_LBA + 9) * SECTOR_SIZE]
    if fat1 != fat2:
        raise SystemExit("FAT12 copies do not match")
    if fat1[:3] != b"\xF0\xFF\xFF":
        raise SystemExit("FAT12 reserved entries/media descriptor are invalid")

    root = image[ROOT_LBA * SECTOR_SIZE : (ROOT_LBA + ROOT_SECTORS) * SECTOR_SIZE]
    files: dict[str, bytes] = {}
    for index in range(ROOT_ENTRIES):
        entry = root[index * 32 : (index + 1) * 32]
        if entry[0] == 0:
            break
        if entry[0] == 0xE5:
            continue
        attr = entry[11]
        if attr == 0x0F or attr & 0x18:
            continue
        base = entry[:8].decode("ascii", "replace").rstrip()
        ext = entry[8:11].decode("ascii", "replace").rstrip()
        if ext.upper() != "HPX":
            continue
        filename = f"{base}.{ext}".upper()
        current = struct.unpack_from("<H", entry, 26)[0]
        file_size = struct.unpack_from("<I", entry, 28)[0]
        if not 9 <= file_size <= 0x6000:
            raise SystemExit(f"{filename}: invalid file size {file_size}")
        cluster_count = math.ceil(file_size / SECTOR_SIZE)
        if filename == "HELLO.HPX" and cluster_count < 2:
            raise SystemExit("HELLO.HPX must span at least two FAT12 clusters")
        payload = bytearray()
        seen: set[int] = set()
        for position in range(cluster_count):
            if current < 2 or current >= DATA_CLUSTERS + 2 or current in seen:
                raise SystemExit(f"{filename}: invalid/cyclic FAT12 cluster {current}")
            seen.add(current)
            lba = DATA_LBA + current - 2
            payload.extend(image[lba * SECTOR_SIZE : (lba + 1) * SECTOR_SIZE])
            following = fat12_get(fat1, current)
            if position + 1 == cluster_count:
                if following < 0xFF8:
                    raise SystemExit(f"{filename}: last cluster lacks an EOC marker")
            else:
                if following >= 0xFF8 or following < 2 or following >= DATA_CLUSTERS + 2:
                    raise SystemExit(f"{filename}: FAT12 chain ends or breaks too early")
                current = following

        data = bytes(payload[:file_size])
        magic, entry_offset, code_size = HPX_HEADER.unpack_from(data)
        if magic != b"HPX0" or not 1 <= code_size <= 0x5FF8:
            raise SystemExit(f"{filename}: invalid HPX0 header")
        if file_size != HPX_HEADER.size + code_size or entry_offset >= code_size:
            raise SystemExit(f"{filename}: invalid HPX entry/file size")
        if filename in files:
            raise SystemExit(f"Duplicate FAT12 entry: {filename}")
        files[filename] = data

    if len(files) < 2 or not {"DEMO.HPX", "HELLO.HPX"}.issubset(files):
        raise SystemExit(f"Expected DEMO.HPX and HELLO.HPX in root; got {sorted(files)}")
    if b"PROGRAM FROM DISK IS RUNNING\x00" not in files["DEMO.HPX"][8:]:
        raise SystemExit("DEMO.HPX is missing its VGA demo string")
    if b"HELLO FROM A SECOND FAT12 FILE\x00" not in files["HELLO.HPX"][8:]:
        raise SystemExit("HELLO.HPX is missing its second-program string")

    print("PASS: FAT12 BPB geometry and BIOS boot signature")
    print("PASS: both FAT copies and reserved FAT12 entries")
    print(f"PASS: {len(files)} root HPX files and full cluster chains: {', '.join(sorted(files))}")


def validate_iso() -> None:
    iso = Path("build/HolyPythonOS.iso")
    if not iso.is_file() or iso.stat().st_size < 20 * ISO_SECTOR_SIZE:
        raise SystemExit("Missing or incomplete build/HolyPythonOS.iso")
    pvd = read_iso_sector(iso, 16)
    if len(pvd) != ISO_SECTOR_SIZE or pvd[0] != 1 or pvd[1:6] != b"CD001" or pvd[6] != 1:
        raise SystemExit("ISO is missing a valid ISO 9660 primary volume descriptor")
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
    if validation_entry[0] != 0x01 or validation_entry[30:32] != b"\x55\xaa" or checksum:
        raise SystemExit("El Torito validation entry is invalid")
    if catalog[32] != 0x88:
        raise SystemExit("El Torito default entry is not bootable")
    print(f"PASS: ISO 9660 and El Torito catalog ({iso.stat().st_size} bytes)")


def main() -> int:
    image = Path("build/HolyPythonOS.img")
    if not image.is_file():
        raise SystemExit("Missing build/HolyPythonOS.img")
    validate_fat12(image.read_bytes())
    validate_iso()
    return 0


if __name__ == "__main__":
    sys.exit(main())
