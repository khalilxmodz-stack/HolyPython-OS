# HolyPython OS Architecture — v0.8

## Boot and reserved memory

The BIOS loads the FAT12 boot sector at 0000:7C00. The boot sector contains a standard 1.44 MiB FAT12 BPB and reads the kernel from reserved sectors beginning at LBA 1 into 1000:0000. BPB reserved-sector count is 64, so the kernel loader may read only LBAs 1–63. The kernel-size limit is 63 sectors.

The kernel initializes the stack near 1000:FFFE, PIT IRQ0, PS/2 IRQ1, VGA and the INT 80h software API. It reads the BIOS boot drive from physical 0000:0500.

## FAT12 volume geometry

| Region | Start LBA | Sectors |
| --- | ---: | ---: |
| Boot sector and BPB | 0 | 1 |
| Reserved kernel area | 1 | 63 |
| FAT copy 1 | 64 | 9 |
| FAT copy 2 | 73 | 9 |
| Root directory | 82 | 14 |
| Data area | 96 | 2784 |

The BPB uses 512 bytes/sector, one sector/cluster, 64 reserved sectors, two FATs, 224 root entries, 2880 total sectors, 9 sectors/FAT and standard 18×2 floppy geometry. FAT12 entries are packed 12-bit values. The image builder writes both FAT copies, root directory entries, file sizes, first clusters and EOC markers.

## FAT12 runtime

kernel/fat12.asm caches FAT copy #1 at physical 0000:0600 and the complete root directory at 0000:1800. It scans the 224 short directory entries, skips deleted, volume-label, directory and long-filename entries, and matches uppercase 8.3 filenames. DIR displays up to ten .HPX entries. RUN NAME or RUN NAME.HPX selects a file.

fat12_next_cluster computes the packed FAT12 offset (cluster + cluster/2) and extracts the even/odd 12-bit value. The loader maps a cluster to data_lba + cluster - 2, reads one sector per cluster, follows the chain and stops after the number of sectors implied by the directory file size. It rejects free, reserved, bad and out-of-range clusters and premature end-of-chain markers.

## HPX executable placement

Each .HPX file begins with an 8-byte HPX0 header. The loader reads the complete file starting at kernel-segment offset 7FF8h; therefore the header is at CS:7FF8 and machine code begins at CS:8000, exactly matching the compiler ORG address. The maximum HPX file is 6000h bytes, with a maximum code payload of 5FF8h bytes. Rounded sector reads end at or below DFF8h, leaving E000h–FFFFh for the kernel stack and headroom.

A near call from the shell enters the file's entry offset. The program must return with an explicit RET. It shares kernel memory and has no privilege or memory isolation.

## Compiler and hardware API

The existing HolyPython v0.6 compiler emits 16-bit x86 instructions through NASM. Structured if/else, while, calc and HPX0 output remain unchanged. API calls lower to MOV DI, API_ID plus INT 80h; documented VGA, PIT and keyboard routines are dispatched by the kernel.

## Supported FAT12 scope

The first FAT12 driver supports the root directory, short 8.3 names and read-only access for HPX files. It does not yet implement subdirectories, long filenames, file creation/deletion or write support. BIOS INT 13h handles sector reads.

## Build validation

make check validates BPB geometry, the boot signature, both matching FAT copies, root entries, each HPX header/file size and every cluster chain. It also runs compiler tests and a QEMU integration test that lists multiple files, runs DEMO, tests VGA/PIT/keyboard APIs, then runs HELLO from a second FAT12 directory entry whose file spans more than one cluster.
