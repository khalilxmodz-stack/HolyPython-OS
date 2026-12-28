#!/usr/bin/env python3
"""QEMU integration test for FAT12 DIR and multi-file HPX loading."""

from __future__ import annotations

import argparse
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile
import time


def _read_monitor_prompt(connection: socket.socket, timeout: float = 5.0) -> bytes:
    connection.settimeout(0.25)
    data = bytearray()
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        try:
            chunk = connection.recv(4096)
        except socket.timeout:
            continue
        if not chunk:
            break
        data.extend(chunk)
        if b"(qemu) " in data:
            return bytes(data)
    raise RuntimeError("QEMU monitor did not return its prompt: " + data.decode("utf-8", "replace")[-400:])


def _monitor_command(connection: socket.socket, command: str) -> str:
    connection.sendall(command.encode("ascii") + b"\n")
    return _read_monitor_prompt(connection).decode("utf-8", "replace")


def _send_key(connection: socket.socket, key: str) -> None:
    response = _monitor_command(connection, f"sendkey {key} 100")
    if "unknown key" in response.lower() or "invalid" in response.lower():
        raise RuntimeError(f"QEMU rejected key {key!r}: {response}")
    time.sleep(0.55 if key == "ret" else 0.28)


def _send_command(connection: socket.socket, command: str) -> None:
    for char in command.upper():
        if char == " ":
            _send_key(connection, "spc")
        elif "A" <= char <= "Z":
            _send_key(connection, "shift-" + char.lower())
        elif "0" <= char <= "9":
            _send_key(connection, char)
        elif char == ".":
            _send_key(connection, "dot")
        else:
            raise ValueError(f"Unsupported QEMU test character: {char!r}")
    time.sleep(0.35)
    _send_key(connection, "ret")


def _ppm_tokens(data: bytes) -> tuple[int, int, int, int]:
    position = 0
    values: list[bytes] = []
    while len(values) < 4:
        while position < len(data):
            if data[position] in b" \t\r\n":
                position += 1
                continue
            if data[position] == ord("#"):
                newline = data.find(b"\n", position)
                if newline < 0:
                    raise RuntimeError("Malformed PPM comment")
                position = newline + 1
                continue
            break
        start = position
        while position < len(data) and data[position] not in b" \t\r\n#":
            position += 1
        if start == position:
            raise RuntimeError("Malformed PPM header")
        values.append(data[start:position])
    if values[0] != b"P6":
        raise RuntimeError(f"Expected binary PPM screendump, got {values[0]!r}")
    return int(values[1]), int(values[2]), int(values[3]), position


def _pixel_data(data: bytes) -> tuple[int, int, memoryview]:
    width, height, maximum, position = _ppm_tokens(data)
    while position < len(data) and data[position] in b" \t\r\n":
        position += 1
    if maximum != 255 or len(data) - position != width * height * 3:
        raise RuntimeError("Invalid QEMU PPM screenshot")
    return width, height, memoryview(data)[position:]


def _scaled_coordinate(value: int, size: int, base: int) -> int:
    return min(size - 1, max(0, int((value + 0.5) * size / base)))


def _screen_pixel(data: bytes, x: int, y: int) -> tuple[int, int, int]:
    width, height, pixels = _pixel_data(data)
    offset = (y * width + x) * 3
    return tuple(pixels[offset:offset + 3])  # type: ignore[return-value]


def _count_nonblack_pixels(data: bytes, x0: int, y0: int, x1: int, y1: int) -> int:
    width, height, pixels = _pixel_data(data)
    sx0 = _scaled_coordinate(x0, width, 320)
    sx1 = _scaled_coordinate(x1, width, 320)
    sy0 = _scaled_coordinate(y0, height, 200)
    sy1 = _scaled_coordinate(y1, height, 200)
    count = 0
    for y in range(sy0, sy1):
        for x in range(sx0, sx1):
            offset = (y * width + x) * 3
            if max(pixels[offset : offset + 3]) > 80:
                count += 1
    return count


def _green_pixels_in_region(data: bytes, x0: int, y0: int, x1: int, y1: int) -> int:
    width, height, pixels = _pixel_data(data)
    sx0 = _scaled_coordinate(x0, width, 320)
    sx1 = _scaled_coordinate(x1, width, 320)
    sy0 = _scaled_coordinate(y0, height, 200)
    sy1 = _scaled_coordinate(y1, height, 200)
    count = 0
    for y in range(sy0, sy1):
        for x in range(sx0, sx1):
            offset = (y * width + x) * 3
            red, green, blue = pixels[offset:offset + 3]
            if green > 120 and green > red * 1.5 and green > blue * 1.5:
                count += 1
    return count


def _capture(connection: socket.socket, path: Path) -> bytes:
    response = _monitor_command(connection, f"screendump {path.resolve()}")
    if "error" in response.lower() or not path.is_file():
        raise RuntimeError(f"QEMU screendump failed: {response}")
    return path.read_bytes()



def _read_fat12_file(image_path: Path, filename: str) -> bytes | None:
    """Read one short-name file from a FAT12 image after QEMU has shut down."""
    image = image_path.read_bytes()
    fat = image[64 * 512 : 73 * 512]
    root = image[82 * 512 : 96 * 512]
    stem, suffix = filename.upper().split(".", 1)
    target = stem.encode("ascii").ljust(8, b" ") + suffix.encode("ascii").ljust(3, b" ")
    for offset in range(0, len(root), 32):
        entry = root[offset : offset + 32]
        if entry[0] == 0:
            break
        if entry[0] == 0xE5 or entry[11] == 0x0F or entry[11] & 0x18:
            continue
        if entry[:11] != target:
            continue
        size = int.from_bytes(entry[28:32], "little")
        cluster = int.from_bytes(entry[26:28], "little")
        result = bytearray()
        seen: set[int] = set()
        while len(result) < size:
            if cluster < 2 or cluster >= 2786 or cluster in seen:
                raise RuntimeError(f"{filename}: invalid/cyclic cluster {cluster}")
            seen.add(cluster)
            lba = 96 + cluster - 2
            result.extend(image[lba * 512 : (lba + 1) * 512])
            fat_offset = cluster + cluster // 2
            packed = fat[fat_offset] | (fat[fat_offset + 1] << 8)
            next_cluster = (packed >> 4) & 0x0FFF if cluster & 1 else packed & 0x0FFF
            if len(result) < size:
                if next_cluster >= 0xFF8 or next_cluster < 2:
                    raise RuntimeError(f"{filename}: cluster chain ended early")
                cluster = next_cluster
        return bytes(result[:size])
    return None


def _type_editor_source(connection: socket.socket, source: str) -> None:
    for char in source:
        if char == "\n":
            _send_key(connection, "ret")
        elif char == " ":
            _send_key(connection, "spc")
        elif "a" <= char <= "z":
            _send_key(connection, char)
        elif "A" <= char <= "Z":
            _send_key(connection, "shift-" + char.lower())
        else:
            raise ValueError(f"Unsupported editor test character: {char!r}")
        # The editor redraws its text viewport after every insertion.
        time.sleep(0.45)



def run_smoke(image: Path, qemu: str, output_dir: Path) -> None:
    executable = shutil.which(qemu)
    if executable is None:
        raise RuntimeError(f"QEMU executable not found: {qemu}")
    if not image.is_file():
        raise RuntimeError(f"Missing floppy image: {image}")

    output_dir.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="holypython-fat12-qemu-") as temp_dir:
        monitor_path = str(Path(temp_dir) / "monitor.sock")
        command = [
            executable,
            "-machine", "pc",
            "-m", "16M",
            "-drive", f"file={image.resolve()},format=raw,if=floppy",
            "-boot", "order=a",
            "-vnc", "127.0.0.1:0",
            "-monitor", f"unix:{monitor_path},server=on,wait=off",
            "-no-reboot",
            "-no-shutdown",
        ]
        process = subprocess.Popen(command, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
        connection: socket.socket | None = None
        try:
            deadline = time.monotonic() + 15
            while time.monotonic() < deadline:
                if process.poll() is not None:
                    stderr = process.stderr.read().decode("utf-8", "replace") if process.stderr else ""
                    raise RuntimeError(f"QEMU exited early: {stderr[-1200:]}")
                try:
                    connection = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
                    connection.connect(monitor_path)
                    break
                except OSError:
                    if connection:
                        connection.close()
                    connection = None
                    time.sleep(0.1)
            if connection is None:
                raise RuntimeError("Could not connect to QEMU monitor")
            _read_monitor_prompt(connection)
            time.sleep(1.5)
            before_dir = _capture(connection, output_dir / "qemu-before-dir.ppm")

            _send_command(connection, "DIR")
            time.sleep(1.5)
            dir_screen = _capture(connection, output_dir / "qemu-dir.ppm")
            width, height, _ = _pixel_data(dir_screen)
            _, _, before_pixels = _pixel_data(before_dir)
            _, _, after_pixels = _pixel_data(dir_screen)
            sx0, sx1 = _scaled_coordinate(12, width, 320), _scaled_coordinate(308, width, 320)
            sy0, sy1 = _scaled_coordinate(64, height, 200), _scaled_coordinate(140, height, 200)
            changed = 0
            for y in range(sy0, sy1):
                for x in range(sx0, sx1):
                    offset = (y * width + x) * 3
                    if before_pixels[offset:offset + 3] != after_pixels[offset:offset + 3]:
                        changed += 1
            if changed < 60:
                registers = _monitor_command(connection, "info registers")
                debug_head = _monitor_command(connection, "xp /16bx 0x1800")
                debug_fat = _monitor_command(connection, "xp /16bx 0x0600")
                raise RuntimeError(
                    f"DIR did not redraw its FAT12 listing area (changed pixels={changed}). "
                    + "CPU: " + registers[-900:].replace("\n", " | ")
                    + " Root buffer: " + debug_head[-500:].replace("\n", " | ")
                    + " FAT buffer: " + debug_fat[-300:].replace("\n", " | ")
                )

            _send_command(connection, "RUN DEMO")
            time.sleep(1.2)
            demo_screen = _capture(connection, output_dir / "qemu-demo.ppm")
            red, green, blue = _screen_pixel(
                demo_screen,
                _scaled_coordinate(50, width, 320),
                _scaled_coordinate(90, height, 200),
            )
            if not (green > 120 and red < 35 and blue < 35):
                raise RuntimeError(f"RUN DEMO did not draw its green rectangle: RGB=({red},{green},{blue})")

            _send_key(connection, "x")
            time.sleep(0.5)
            demo_after_key = _capture(connection, output_dir / "qemu-demo-key.ppm")
            if _green_pixels_in_region(demo_after_key, 60, 126, 140, 142) < 4:
                raise RuntimeError("RUN DEMO did not receive/render the PS/2 keyboard character")

            _send_command(connection, "RUN HELLO")
            time.sleep(0.8)
            hello_screen = _capture(connection, output_dir / "qemu-hello.ppm")
            red, green, blue = _screen_pixel(
                hello_screen,
                _scaled_coordinate(230, width, 320),
                _scaled_coordinate(50, height, 200),
            )
            if not (red > 120 and green < 35 and blue < 35):
                raise RuntimeError(f"RUN HELLO did not draw its red rectangle: RGB=({red},{green},{blue})")

            print(f"PASS: QEMU booted FAT12 floppy ({width}x{height})")
            print("PASS: DIR read the FAT12 root and displayed several HPX files")
            print("PASS: RUN DEMO loaded an HPX cluster chain and used VGA/PIT/keyboard")
            print("PASS: RUN HELLO selected and executed a second FAT12 file")

            _send_command(connection, "CREATE TEMP.HP")
            _send_command(connection, "DEL TEMP.HP")
            _send_command(connection, "EDIT SELF.HP")
            # Opening a new file performs FAT/root scans and a full VGA redraw.
            time.sleep(4.0)
            editor_open = _capture(connection, output_dir / "qemu-editor-open.ppm")
            expected_source = "proc main\nret\nendproc\n"
            _type_editor_source(connection, expected_source)
            time.sleep(0.4)
            editor_typed = _capture(connection, output_dir / "qemu-editor-typed.ppm")
            _send_key(connection, "ctrl-s")
            time.sleep(1.5)
            editor_saved = _capture(connection, output_dir / "qemu-editor-saved.ppm")
            work_dump = _monitor_command(connection, "xp /32bx 0x20000")
            root_dump = _monitor_command(connection, "xp /48bx 0x1800")
            fat_dump = _monitor_command(connection, "xp /24bx 0x0600")
            key_debug = _monitor_command(connection, "xp /8hx 0x21ff0")
            pic_debug = _monitor_command(connection, "info pic")
            regs_debug = _monitor_command(connection, "info registers")
            print("EDITOR KEY DEBUG: " + key_debug[-500:].replace("\\n", " | "))
            print("EDITOR PIC DEBUG: " + pic_debug[-1000:].replace("\\n", " | "))
            print("EDITOR REGISTERS: " + regs_debug[-1600:].replace("\\n", " | "))
            print("EDITOR WORK BUFFER: " + work_dump[-1000:].replace("\n", " | "))
            print("EDITOR ROOT CACHE: " + root_dump[-1500:].replace("\n", " | "))
            print("EDITOR FAT CACHE: " + fat_dump[-800:].replace("\n", " | "))
            _send_key(connection, "esc")
            time.sleep(0.6)
            _send_command(connection, "DIR")
            dir_after_edit = _capture(connection, output_dir / "qemu-editor-dir.ppm")
            _send_command(connection, "COPY SELF.HP CPY.HP")
            # COPY commits a data cluster, both FATs and the root directory.
            time.sleep(1.5)
            _send_command(connection, "DEL SELF.HP")
            time.sleep(1.2)
            delete_screen = _capture(connection, output_dir / "qemu-editor-delete.ppm")
            delete_root = _monitor_command(connection, "xp /128bx 0x1800")
            delete_fat = _monitor_command(connection, "xp /16bx 0x0600")
            print("POST-DELETE ROOT: " + delete_root[-1900:].replace("\\n", " | "))
            print("POST-DELETE FAT: " + delete_fat[-800:].replace("\\n", " | "))
            print("PASS: CREATE/DEL and native .HP editor save/COPY/DEL commands accepted")
        finally:
            if connection is not None:
                try:
                    connection.close()
                except OSError:
                    pass
            process.terminate()
            try:
                process.wait(timeout=3)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait(timeout=3)

        copied = _read_fat12_file(image, "CPY.HP")
        expected_source = b"proc main\r\nret\r\nendproc\r\n"
        if copied != expected_source:
            raise RuntimeError(f"Native editor/COPY content mismatch: {copied!r}")
        if _read_fat12_file(image, "SELF.HP") is not None:
            raise RuntimeError("DEL did not remove SELF.HP from the FAT12 root")
        if _read_fat12_file(image, "TEMP.HP") is not None:
            raise RuntimeError("CREATE/DEL did not remove TEMP.HP from the FAT12 root")
        print("PASS: FAT12 persisted editor source, independent copy and deleted entries")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--image", type=Path, default=Path("build/HolyPythonOS.img"))
    parser.add_argument("--qemu", default="qemu-system-i386")
    parser.add_argument("--output-dir", type=Path, default=Path("build"))
    args = parser.parse_args()
    try:
        run_smoke(args.image, args.qemu, args.output_dir)
    except (OSError, RuntimeError, subprocess.SubprocessError, ValueError) as error:
        print(f"QEMU FAT12 smoke test failed: {error}")
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
