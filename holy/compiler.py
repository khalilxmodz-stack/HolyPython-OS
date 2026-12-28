"""HolyPython v0.5 compiler: emit inspectable 16-bit NASM source."""

from __future__ import annotations

import argparse
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

from . import __version__
from .parser import DATA_TYPES, HolyPythonParseError, Program, parse


class HolyPythonCompileError(RuntimeError):
    pass


def generate_nasm(program: Program, source_name: str = "<memory>") -> str:
    lines = [
        "; HolyPython compiler output. Edit the .hp source, not this file.",
        f"; Source: {source_name}",
        f"; Compiler: HolyPython {__version__}",
        "BITS 16",
        "",
    ]
    for statement in program.statements:
        if statement.kind == "const":
            lines.append(f"{statement.name} equ {statement.text}")
        elif statement.kind == "data":
            lines.append(f"{statement.name}: {DATA_TYPES[statement.data_type]} {statement.text}")
        elif statement.kind == "proc":
            lines.append(f"{statement.name}:")
            if statement.name == "main":
                lines.append("hp_program_entry:")
        elif statement.kind == "endproc":
            lines.append(f"; endproc {statement.name} (no implicit RET or stack frame)")
        elif statement.kind == "label":
            lines.append(f"{statement.name}:")
        elif statement.kind == "directive":
            lines.append(statement.text)
        elif statement.kind == "instruction":
            lines.append(f"    {statement.text}")
        elif statement.kind == "extern":
            lines.append(f"; extern {statement.name} (resolved by kernel API table)")
        elif statement.kind == "global":
            lines.append(f"; global {statement.name} (flat binary has no exports)")
        else:
            raise HolyPythonCompileError(f"internal error: unknown AST node {statement.kind!r}")
    lines.append("")
    return "\n".join(lines)


def compile_source(source: str, source_name: str = "<memory>", require_main: bool = False) -> str:
    program = parse(source)
    if require_main and not program.has_main:
        raise HolyPythonCompileError("kernel program must declare proc main ... endproc")
    return generate_nasm(program, source_name)


def assemble(nasm_text: str, output_path: Path, nasm: str = "nasm") -> None:
    executable = shutil.which(nasm)
    if executable is None:
        raise HolyPythonCompileError(f"NASM executable not found: {nasm}")
    output_path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="hpcc-") as temp_dir:
        asm_path = Path(temp_dir) / "program.asm"
        asm_path.write_text(nasm_text, encoding="utf-8")
        result = subprocess.run(
            [executable, "-f", "bin", "-o", str(output_path), str(asm_path)],
            text=True, capture_output=True, check=False,
        )
        if result.returncode != 0:
            details = (result.stderr or result.stdout).strip()
            raise HolyPythonCompileError(f"NASM failed:\n{details}")
    if not output_path.is_file() or output_path.stat().st_size == 0:
        raise HolyPythonCompileError("NASM produced an empty binary")


def _arguments() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="hpcc", description="HolyPython compiler — 16-bit x86 Real Mode")
    parser.add_argument("source", type=Path, help="input .hp source file")
    parser.add_argument("-o", "--output", type=Path, required=True, help="output .asm or .bin file")
    parser.add_argument("--emit", choices=("asm", "bin"), default="asm", help="emit NASM source or flat machine-code binary")
    parser.add_argument("--nasm", default="nasm", help="NASM executable (used with --emit bin)")
    parser.add_argument("--require-main", action="store_true", help="require proc main for kernel integration")
    return parser


def main(argv: list[str] | None = None) -> int:
    args = _arguments().parse_args(argv)
    try:
        source = args.source.read_text(encoding="utf-8")
        nasm_text = compile_source(source, str(args.source), require_main=args.require_main)
        if args.emit == "asm":
            args.output.parent.mkdir(parents=True, exist_ok=True)
            args.output.write_text(nasm_text, encoding="utf-8")
        else:
            assemble(nasm_text, args.output, args.nasm)
    except (OSError, UnicodeError, HolyPythonParseError, HolyPythonCompileError) as error:
        print(f"hpcc: error: {error}", file=sys.stderr)
        return 1
    kind = "NASM source" if args.emit == "asm" else "x86 binary"
    print(f"hpcc: wrote {kind}: {args.output}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
