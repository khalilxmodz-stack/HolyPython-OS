#!/usr/bin/env python3
"""Headless QEMU integration test for the disk-loaded HolyPython RUN program."""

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
    time.sleep(0.12)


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
    if maximum != 255:
        raise RuntimeError(f"Unsupported PPM maximum channel value: {maximum}")
    if len(data) - position != width * height * 3:
        raise RuntimeError("PPM pixel data length does not match its dimensions")
    return width, height, memoryview(data)[position:]


def _scaled_coordinate(value: int, size: int, base: int) -> int:
    return min(size - 1, max(0, int((value + 0.5) * size / base)))


def _screen_pixel(data: bytes, x: int, y: int) -> tuple[int, int, int]:
    width, height, pixels = _pixel_data(data)
    if not (0 <= x < width and 0 <= y < height):
        raise RuntimeError(f"Pixel coordinate {x},{y} is outside {width}x{height}")
    offset = (y * width + x) * 3
    return tuple(pixels[offset:offset + 3])  # type: ignore[return-value]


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
            if green > 180 and red > 30 and blue > 20 and abs(red - blue) < 35:
                count += 1
    return count


def _capture(connection: socket.socket, path: Path) -> bytes:
    response = _monitor_command(connection, f"screendump {path.resolve()}")
    if "error" in response.lower() or not path.is_file():
        raise RuntimeError(f"QEMU could not capture the VGA display: {response}")
    data = path.read_bytes()
    width, height, _ = _pixel_data(data)
    if width < 320 or height < 200:
        raise RuntimeError(f"Unexpected VGA screenshot size: {width}x{height}")
    return data


def run_smoke(image: Path, qemu: str, output_dir: Path) -> None:
    executable = shutil.which(qemu)
    if executable is None:
        raise RuntimeError(f"QEMU executable not found: {qemu}")
    if not image.is_file():
        raise RuntimeError(f"Floppy image not found: {image}")

    output_dir.mkdir(parents=True, exist_ok=True)
    debugcon_path = output_dir / "qemu-debugcon.log"
    with tempfile.TemporaryDirectory(prefix="holypython-qemu-") as temp_dir:
        monitor_path = str(Path(temp_dir) / "monitor.sock")
        command = [
            executable,
            "-machine", "pc",
            "-m", "16M",
            "-drive", f"file={image.resolve()},format=raw,if=floppy",
            "-boot", "order=a",
            "-vnc", "127.0.0.1:0",
            "-monitor", f"unix:{monitor_path},server=on,wait=off",
            "-D", str((output_dir / "qemu.log").resolve()),
            "-d", "int,in_asm,guest_errors",
            "-debugcon", f"file:{debugcon_path.resolve()}",
            "-global", "isa-debugcon.iobase=0xe9",
            "-no-reboot",
            "-no-shutdown",
        ]
        process = subprocess.Popen(command, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
        connection: socket.socket | None = None
        try:
            deadline = time.monotonic() + 15
            while time.monotonic() < deadline:
                if process.poll() is not None:
                    error = process.stderr.read().decode("utf-8", "replace") if process.stderr else ""
                    raise RuntimeError(f"QEMU exited early: {error[-1200:]}")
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
                raise RuntimeError("Could not connect to the QEMU monitor")
            _read_monitor_prompt(connection)

            # Allow the BIOS, bootloader and shell to initialize.
            time.sleep(1.5)
            _capture(connection, output_dir / "qemu-before-run.ppm")
            handler_before = _monitor_command(connection, "xp /16bx 0x1101b")
            kernel_start_before = _monitor_command(connection, "xp /16bx 0x110bb")

            for key in ("shift-r", "shift-u", "shift-n", "ret"):
                _send_key(connection, key)

            # The program draws before it blocks waiting for the test character.
            time.sleep(1.2)
            debug_registers = _monitor_command(connection, "info registers")
            debug_memory = _monitor_command(connection, "xp /32bx 0x18000")
            handler_after = _monitor_command(connection, "xp /16bx 0x1101b")
            screenshot = _capture(connection, output_dir / "qemu-after-run.ppm")
            width, height, _ = _pixel_data(screenshot)
            rect_x = _scaled_coordinate(50, width, 320)
            rect_y = _scaled_coordinate(90, height, 200)
            red, green, blue = _screen_pixel(screenshot, rect_x, rect_y)
            if not (green > 120 and red < 35 and blue < 35):
                raise RuntimeError(
                    "RUN did not draw its expected green rectangle; "
                    f"pixel RGB=({red},{green},{blue}). "
                    "CPU registers: " + debug_registers[-1000:].replace("\n", " | ")
                    + " Loaded program memory: " + debug_memory[-800:].replace("\n", " | ")
                    + " Handler RAM before RUN: " + handler_before.replace("\\n", " | ")
                    + " Kernel start RAM before RUN: " + kernel_start_before.replace("\\n", " | ")
                    + " Handler RAM after RUN: " + handler_after.replace("\\n", " | ")
                    + " DebugCon: " + repr(debugcon_path.read_text(errors="replace") if debugcon_path.exists() else "missing")
                    + f" Screenshot: {output_dir / 'qemu-after-run.ppm'}"
                )

            # The test program should now be blocked inside hp_keyboard_get_char.
            _send_key(connection, "x")
            time.sleep(0.5)
            final_screen = _capture(connection, output_dir / "qemu-after-key.ppm")
            key_text_pixels = _green_pixels_in_region(final_screen, 60, 126, 140, 142)
            if key_text_pixels < 4:
                raise RuntimeError(
                    "Keyboard character was not rendered by the loaded program; "
                    f"found {key_text_pixels} bright-green pixels in the result area. "
                    f"Screenshot: {output_dir / 'qemu-after-key.ppm'}"
                )

            print(f"PASS: QEMU booted the floppy image ({width}x{height} VGA capture)")
            print("PASS: typed RUN; the kernel loaded PROGRAM.HPX from the disk slot")
            print("PASS: INT 80h VGA syscall drew the program's green rectangle")
            print("PASS: PIT delay and PS/2 key input completed; key result was rendered")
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


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--image", type=Path, default=Path("build/HolyPythonOS.img"))
    parser.add_argument("--qemu", default="qemu-system-i386")
    parser.add_argument("--output-dir", type=Path, default=Path("build"))
    args = parser.parse_args()
    try:
        run_smoke(args.image, args.qemu, args.output_dir)
    except (OSError, RuntimeError, subprocess.SubprocessError) as error:
        print(f"QEMU smoke test failed: {error}")
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
