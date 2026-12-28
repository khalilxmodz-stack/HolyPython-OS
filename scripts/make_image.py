#!/usr/bin/env python3
"""Create a 1.44 MiB FAT12 floppy with the HolyPython kernel in reserved sectors."""

from __future__ import annotations

import argparse
import math
import re
import struct
from pathlib import Path

SECTOR_SIZE = 512
TOTAL_SECTORS = 2880
FLOPPY_SIZE = SECTOR_SIZE * TOTAL_SECTORS
MAX_KERNEL_SIZE = 63 * SECTOR_SIZE

RESERVED_SECTORS = 64
FAT_COUNT = 2
SECTORS_PER_FAT = 9
ROOT_ENTRIES = 224
ROOT_SECTORS = 14
FAT1_LBA = RESERVED_SECTORS
FAT2_LBA = FAT1_LBA + SECTORS_PER_FAT
ROOT_LBA = FAT2_LBA + SECTORS_PER_FAT
DATA_LBA = ROOT_LBA + ROOT_SECTORS
DATA_CLUSTERS = TOTAL_SECTORS - DATA_LBA
FAT12_EOC = 0xFFF
HPX_HEADER = struct.Struct("<4sHH")
HPX_MAX_CODE_SIZE = 0x5FF8
HPX_MAX_FILE_SIZE = HPX_MAX_CODE_SIZE + HPX_HEADER.size


def set_fat12_entry(fat: bytearray, cluster: int, value: int) -> None:
    """Write one packed 12-bit FAT entry."""
    if not 0 <= value <= 0xFFF:
        raise ValueError(f"FAT12 value out of range: {value}")
    offset = cluster + cluster // 2
    if offset + 1 >= len(fat):
        raise ValueError(f"FAT12 cluster {cluster} lies outside the FAT")
    if cluster & 1:
        fat[offset] = (fat[offset] & 0x0F) | ((value << 4) & 0xF0)
        fat[offset + 1] = (value >> 4) & 0xFF
    else:
        fat[offset] = value & 0xFF
        fat[offset + 1] = (fat[offset + 1] & 0xF0) | ((value >> 8) & 0x0F)


def short_name(path: Path) -> bytes:
    stem = path.stem.upper()
    suffix = path.suffix.upper()
    if not re.fullmatch(r"[A-Z0-9_-]{1,8}", stem):
        raise ValueError(f"{path.name}: FAT 8.3 basename must be 1..8 letters/digits/_/-")
    if suffix != ".HPX":
        raise ValueError(f"{path.name}: only .HPX executables can be installed")
    return stem.encode("ascii").ljust(8, b" ") + b"HPX"


def validate_hpx(path: Path) -> bytes:
    data = path.read_bytes()
    if len(data) < HPX_HEADER.size + 1:
        raise ValueError(f"{path}: HPX file is too small")
    magic, entry, code_size = HPX_HEADER.unpack_from(data)
    if magic != b"HPX0":
        raise ValueError(f"{path}: invalid HPX0 signature")
    if not 1 <= code_size <= HPX_MAX_CODE_SIZE:
        raise ValueError(f"{path}: code size must be 1..0x{HPX_MAX_CODE_SIZE:04X} bytes")
    if len(data) != HPX_HEADER.size + code_size:
        raise ValueError(f"{path}: HPX size/header mismatch")
    if entry >= code_size:
        raise ValueError(f"{path}: entry point lies outside code")
    if math.ceil(len(data) / SECTOR_SIZE) > 48:
        raise ValueError(f"{path}: HPX file exceeds the 48-cluster load limit")
    return data


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--boot", required=True, type=Path)
    parser.add_argument("--kernel", required=True, type=Path)
    parser.add_argument("--program", action="append", required=True, type=Path,
                        help="HPX program to install (repeat for multiple files)")
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()

    boot = args.boot.read_bytes()
    kernel = args.kernel.read_bytes()
    if len(boot) != SECTOR_SIZE or boot[510:512] != b"\x55\xaa":
        raise SystemExit("Boot sector must be 512 bytes with a valid 0xAA55 signature")
    if not kernel or len(kernel) > MAX_KERNEL_SIZE:
        raise SystemExit(f"Kernel size must be 1..{MAX_KERNEL_SIZE} bytes")

    programs: list[tuple[bytes, Path, bytes]] = []
    seen: set[bytes] = set()
    for path in args.program:
        name = short_name(path)
        if name in seen:
            raise SystemExit(f"Duplicate FAT 8.3 filename: {path.name}")
        seen.add(name)
        data = validate_hpx(path)
        programs.append((name, path, data))
    if not programs:
        raise SystemExit("At least one .HPX program is required")
    if len(programs) > ROOT_ENTRIES - 1:
        raise SystemExit("Too many HPX files for the FAT12 root directory")

    image = bytearray(FLOPPY_SIZE)
    image[:SECTOR_SIZE] = boot
    image[SECTOR_SIZE : SECTOR_SIZE + len(kernel)] = kernel

    fat = bytearray(SECTORS_PER_FAT * SECTOR_SIZE)
    fat[:3] = b"\xF0\xFF\xFF"
    root = bytearray(ROOT_SECTORS * SECTOR_SIZE)
    next_cluster = 2
    root_index = 0

    for name, path, data in programs:
        cluster_count = math.ceil(len(data) / SECTOR_SIZE)
        clusters = list(range(next_cluster, next_cluster + cluster_count))
        if clusters[-1] >= DATA_CLUSTERS + 2:
            raise SystemExit(f"{path.name}: no free FAT12 data clusters")
        for index, cluster in enumerate(clusters):
            next_value = clusters[index + 1] if index + 1 < len(clusters) else FAT12_EOC
            set_fat12_entry(fat, cluster, next_value)
            lba = DATA_LBA + cluster - 2
            chunk = data[index * SECTOR_SIZE : (index + 1) * SECTOR_SIZE]
            offset = lba * SECTOR_SIZE
            image[offset : offset + len(chunk)] = chunk

        entry = bytearray(32)
        entry[0:11] = name
        entry[11] = 0x20
        struct.pack_into("<H", entry, 26, clusters[0])
        struct.pack_into("<I", entry, 28, len(data))
        root[root_index * 32 : (root_index + 1) * 32] = entry
        root_index += 1
        next_cluster += cluster_count
        print(f"FAT12: {path.name} -> cluster {clusters[0]} ({len(data)} bytes, {cluster_count} clusters)")

    fat1_off = FAT1_LBA * SECTOR_SIZE
    fat2_off = FAT2_LBA * SECTOR_SIZE
    root_off = ROOT_LBA * SECTOR_SIZE
    image[fat1_off : fat1_off + len(fat)] = fat
    image[fat2_off : fat2_off + len(fat)] = fat
    image[root_off : root_off + len(root)] = root

    if struct.unpack_from("<H", boot, 11)[0] != SECTOR_SIZE:
        raise SystemExit("Boot BPB bytes/sector must be 512")
    if boot[13] != 1 or struct.unpack_from("<H", boot, 14)[0] != RESERVED_SECTORS:
        raise SystemExit("Boot BPB must use 1 sector/cluster and 64 reserved sectors")
    if boot[16] != FAT_COUNT or struct.unpack_from("<H", boot, 17)[0] != ROOT_ENTRIES:
        raise SystemExit("Boot BPB FAT count/root entry count mismatch")
    if struct.unpack_from("<H", boot, 19)[0] != TOTAL_SECTORS:
        raise SystemExit("Boot BPB total sector count mismatch")
    if struct.unpack_from("<H", boot, 22)[0] != SECTORS_PER_FAT:
        raise SystemExit("Boot BPB sectors/FAT mismatch")
    if struct.unpack_from("<H", boot, 24)[0] != 18 or struct.unpack_from("<H", boot, 26)[0] != 2:
        raise SystemExit("Boot BPB floppy geometry must be 18 sectors x 2 heads")

    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_bytes(image)
    kernel_sectors = math.ceil(len(kernel) / SECTOR_SIZE)
    print(f"Created {args.output} ({FLOPPY_SIZE} bytes), FAT12 data begins at LBA {DATA_LBA}")
    print(f"Kernel: {len(kernel)} bytes in reserved sectors 1..{kernel_sectors}")
    print(f"FAT12: FAT1 LBA {FAT1_LBA}, FAT2 LBA {FAT2_LBA}, root LBA {ROOT_LBA}, {len(programs)} files")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
