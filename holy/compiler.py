"""HolyPython v0.6 compiler: control flow, arithmetic and HPX executables."""

from __future__ import annotations

import argparse
import ast
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import tempfile

from . import __version__
from .parser import DATA_TYPES, GPR16, HolyPythonParseError, Program, Statement, parse


HPX_MAGIC = b"HPX0"
HPX_HEADER = struct.Struct("<4sHH")
HPX_LOAD_ORIGIN = 0x8000
HPX_MAX_CODE_SIZE = 0x5FF8

SYSCALL_IDS = {
    "hp_vga_set_mode": 1,
    "hp_vga_set_palette": 2,
    "hp_vga_fill_rect": 3,
    "hp_vga_put_pixel": 4,
    "hp_vga_print_at": 5,
    "hp_pit_get_ticks": 6,
    "hp_pit_get_seconds": 7,
    "hp_pit_sleep_ticks": 8,
    "hp_keyboard_get_key": 9,
    "hp_keyboard_get_char": 10,
    "hp_keyboard_set_leds": 11,
}
INVERSE_JUMPS = {
    "==": "jne", "!=": "je", "<": "jae", "<=": "ja",
    ">": "jbe", ">=": "jb",
}
ATOM_REGISTERS = GPR16


class HolyPythonCompileError(RuntimeError):
    pass


def _constant_value(node: ast.AST) -> int | None:
    if isinstance(node, ast.Constant) and isinstance(node.value, int) and not isinstance(node.value, bool):
        return node.value
    if isinstance(node, ast.UnaryOp):
        value = _constant_value(node.operand)
        if value is None:
            return None
        if isinstance(node.op, ast.UAdd):
            return value
        if isinstance(node.op, ast.USub):
            return -value
        if isinstance(node.op, ast.Invert):
            return ~value
    if isinstance(node, ast.BinOp):
        left = _constant_value(node.left)
        right = _constant_value(node.right)
        if left is None or right is None:
            return None
        if isinstance(node.op, ast.Add):
            return left + right
        if isinstance(node.op, ast.Sub):
            return left - right
        if isinstance(node.op, ast.Mult):
            return left * right
        if isinstance(node.op, (ast.Div, ast.FloorDiv)):
            if right == 0:
                raise HolyPythonCompileError("division by zero in constant expression")
            return left // right
        if isinstance(node.op, ast.Mod):
            if right == 0:
                raise HolyPythonCompileError("modulo by zero in constant expression")
            return left % right
        if isinstance(node.op, ast.BitAnd):
            return left & right
        if isinstance(node.op, ast.BitOr):
            return left | right
        if isinstance(node.op, ast.BitXor):
            return left ^ right
    return None


def _atom(node: ast.AST) -> str | int:
    if isinstance(node, ast.Name) and node.id.lower() in ATOM_REGISTERS:
        return node.id.lower()
    if isinstance(node, ast.Constant) and isinstance(node.value, int) and not isinstance(node.value, bool):
        return int(node.value)
    if isinstance(node, ast.UnaryOp) and isinstance(node.operand, ast.Constant) and isinstance(node.operand.value, int):
        if isinstance(node.op, ast.UAdd):
            return int(node.operand.value)
        if isinstance(node.op, ast.USub):
            return -int(node.operand.value)
    raise HolyPythonCompileError(
        "register arithmetic supports one binary operation per calc; "
        "use parentheses for constant-only subexpressions"
    )


def _format_immediate(value: int) -> str:
    if value < -32768 or value > 65535:
        raise HolyPythonCompileError(f"16-bit immediate is out of range: {value}")
    return str(value)


def _choose_scratch(excluded: set[str]) -> str:
    for register in ("bx", "cx", "si", "di", "bp"):
        if register not in excluded:
            return register
    raise HolyPythonCompileError("no scratch register available; simplify calc or use another source register")


def _emit_calc(statement: Statement) -> list[str]:
    destination = statement.name.lower()
    try:
        expression = ast.parse(statement.text, mode="eval").body
    except SyntaxError as error:
        raise HolyPythonCompileError(f"invalid arithmetic expression at line {statement.line}") from error

    folded = _constant_value(expression)
    if folded is not None:
        return [f"    mov {destination}, {_format_immediate(folded & 0xFFFF)}"]
    if not isinstance(expression, ast.BinOp):
        raise HolyPythonCompileError("calc expects a constant expression or one register binary operation")
    left = _atom(expression.left)
    right = _atom(expression.right)
    operation = expression.op
    left_register = left if isinstance(left, str) else None
    right_register = right if isinstance(right, str) else None

    if isinstance(operation, (ast.Add, ast.Sub, ast.BitAnd, ast.BitOr, ast.BitXor)):
        mnemonic = {
            ast.Add: "add", ast.Sub: "sub", ast.BitAnd: "and",
            ast.BitOr: "or", ast.BitXor: "xor",
        }[type(operation)]
        lines: list[str] = []
        if right_register == destination and left_register != destination:
            scratch = _choose_scratch({destination, left_register or "", right_register})
            lines.append(f"    mov {scratch}, {right_register}")
            if isinstance(left, str):
                if destination != left:
                    lines.append(f"    mov {destination}, {left}")
            else:
                lines.append(f"    mov {destination}, {_format_immediate(left)}")
            lines.append(f"    {mnemonic} {destination}, {scratch}")
        else:
            if isinstance(left, str):
                if destination != left:
                    lines.append(f"    mov {destination}, {left}")
            else:
                lines.append(f"    mov {destination}, {_format_immediate(left)}")
            source = _format_immediate(right) if isinstance(right, int) else right
            lines.append(f"    {mnemonic} {destination}, {source}")
        return lines

    if isinstance(operation, ast.Mult):
        if destination != "ax":
            raise HolyPythonCompileError("calc with '*' must write AX (the 16-bit MUL result register)")
        lines = []
        excluded = {"ax", "dx", left_register or "", right_register or ""}
        scratch: str | None = None
        if isinstance(right, int) or right_register == "ax":
            scratch = _choose_scratch(excluded)
            source = _format_immediate(right) if isinstance(right, int) else right
            lines.append(f"    mov {scratch}, {source}")
        if isinstance(left, str):
            if left != "ax":
                lines.append(f"    mov ax, {left}")
        else:
            lines.append(f"    mov ax, {_format_immediate(left)}")
        lines.append(f"    mul {scratch or right_register}")
        return lines

    if isinstance(operation, (ast.Div, ast.FloorDiv, ast.Mod)):
        expected_destination = "dx" if isinstance(operation, ast.Mod) else "ax"
        if destination != expected_destination:
            raise HolyPythonCompileError(
                f"calc with {'%' if isinstance(operation, ast.Mod) else '/'} must write {expected_destination.upper()}"
            )
        excluded = {"ax", "dx", left_register or "", right_register or ""}
        scratch = _choose_scratch(excluded)
        right_text = _format_immediate(right) if isinstance(right, int) else right
        lines = [f"    mov {scratch}, {right_text}"]
        if isinstance(left, str):
            if left != "ax":
                lines.append(f"    mov ax, {left}")
        else:
            lines.append(f"    mov ax, {_format_immediate(left)}")
        lines.extend(("    xor dx, dx", f"    div {scratch}"))
        return lines

    raise HolyPythonCompileError("unsupported arithmetic operator; use + - * / % & | ^")


def _condition_parts(text: str) -> tuple[str, str, str]:
    import re
    match = re.match(r"^(.+?)\s*(==|!=|<=|>=|<|>)\s*(.+?)$", text.strip())
    if not match:
        raise HolyPythonCompileError(f"invalid condition: {text}")
    return tuple(part.strip() for part in match.groups())  # type: ignore[return-value]


def _lower_instruction(text: str, syscalls: bool) -> list[str]:
    import re
    match = re.fullmatch(r"call\s+(hp_[A-Za-z0-9_]+)", text.strip(), flags=re.IGNORECASE)
    if not syscalls or not match:
        return [f"    {text}"]
    name = match.group(1).lower()
    if name not in SYSCALL_IDS:
        raise HolyPythonCompileError(f"unknown kernel API: {name}")
    return [f"    mov di, {SYSCALL_IDS[name]}", "    int 0x80"]


def generate_nasm(
    program: Program,
    source_name: str = "<memory>",
    *,
    origin: int | None = None,
    syscalls: bool = False,
) -> str:
    lines = [
        "; HolyPython compiler output. Edit the .hp source, not this file.",
        f"; Source: {source_name}",
        f"; Compiler: HolyPython {__version__}",
        "BITS 16",
    ]
    if origin is not None:
        lines.extend((f"ORG 0x{origin:04X}", "    jmp __hp_program_entry"))
    lines.append("")

    control_stack: list[dict[str, object]] = []
    serial = 0
    for statement in program.statements:
        if statement.kind == "const":
            lines.append(f"{statement.name} equ {statement.text}")
        elif statement.kind == "data":
            lines.append(f"{statement.name}: {DATA_TYPES[statement.data_type]} {statement.text}")
        elif statement.kind == "proc":
            lines.append(f"{statement.name}:")
            if statement.name == "main":
                lines.append("__hp_program_entry:")
        elif statement.kind == "endproc":
            lines.append(f"; endproc {statement.name} (no implicit RET or stack frame)")
        elif statement.kind == "label":
            lines.append(f"{statement.name}:")
        elif statement.kind == "directive":
            if origin is not None and statement.text.lower().startswith("org "):
                raise HolyPythonCompileError("standalone HPX source cannot override its fixed load origin")
            lines.append(statement.text)
        elif statement.kind == "instruction":
            lines.extend(_lower_instruction(statement.text, syscalls))
        elif statement.kind == "calc":
            lines.extend(_emit_calc(statement))
        elif statement.kind in ("if", "while"):
            left, operator, right = _condition_parts(statement.text)
            block_id = serial
            serial += 1
            if statement.kind == "if":
                false_label = f"__hp_if_false_{block_id}"
                end_label = f"__hp_if_end_{block_id}"
                lines.extend((f"    cmp {left}, {right}", f"    {INVERSE_JUMPS[operator]} {false_label}"))
                control_stack.append({"kind": "if", "false": false_label, "end": end_label, "else": False})
            else:
                top_label = f"__hp_while_top_{block_id}"
                end_label = f"__hp_while_end_{block_id}"
                lines.extend((f"{top_label}:", f"    cmp {left}, {right}", f"    {INVERSE_JUMPS[operator]} {end_label}"))
                control_stack.append({"kind": "while", "top": top_label, "end": end_label})
        elif statement.kind == "else":
            block = control_stack[-1]
            if block["kind"] != "if" or block["else"]:
                raise HolyPythonCompileError(f"invalid else block at line {statement.line}")
            lines.extend((f"    jmp {block['end']}", f"{block['false']}:"))
            block["else"] = True
        elif statement.kind == "endif":
            block = control_stack.pop()
            if block["kind"] != "if":
                raise HolyPythonCompileError(f"invalid endif at line {statement.line}")
            label = block["end"] if block["else"] else block["false"]
            lines.append(f"{label}:")
        elif statement.kind == "endwhile":
            block = control_stack.pop()
            if block["kind"] != "while":
                raise HolyPythonCompileError(f"invalid endwhile at line {statement.line}")
            lines.extend((f"    jmp {block['top']}", f"{block['end']}:"))
        elif statement.kind in ("extern", "global"):
            lines.append(f"; {statement.kind} {statement.name} (flat binary has no relocation/export table)")
        else:
            raise HolyPythonCompileError(f"internal error: unknown AST node {statement.kind!r}")
    lines.append("")
    return "\n".join(lines)


def compile_source(
    source: str,
    source_name: str = "<memory>",
    require_main: bool = False,
    *,
    origin: int | None = None,
    syscalls: bool = False,
) -> str:
    program = parse(source)
    if require_main and not program.has_main:
        raise HolyPythonCompileError("program must declare proc main ... endproc")
    return generate_nasm(program, source_name, origin=origin, syscalls=syscalls)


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


def assemble_hpx(nasm_text: str, output_path: Path, nasm: str = "nasm") -> None:
    output_path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="hpx-") as temp_dir:
        code_path = Path(temp_dir) / "program.bin"
        assemble(nasm_text, code_path, nasm)
        code = code_path.read_bytes()
    if len(code) == 0 or len(code) > HPX_MAX_CODE_SIZE:
        raise HolyPythonCompileError(
            f"HPX code must be 1..{HPX_MAX_CODE_SIZE} bytes; got {len(code)}"
        )
    header = HPX_HEADER.pack(HPX_MAGIC, 0, len(code))
    output_path.write_bytes(header + code)


def _arguments() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="hpcc", description="HolyPython compiler — 16-bit x86 Real Mode")
    parser.add_argument("source", type=Path, help="input .hp source file")
    parser.add_argument("-o", "--output", type=Path, required=True, help="output .asm, .bin or .hpx file")
    parser.add_argument("--emit", choices=("asm", "bin", "hpx"), default="asm", help="output format")
    parser.add_argument("--nasm", default="nasm", help="NASM executable")
    parser.add_argument("--require-main", action="store_true", help="require proc main")
    parser.add_argument("--load-origin", type=lambda value: int(value, 0), default=HPX_LOAD_ORIGIN)
    return parser


def main(argv: list[str] | None = None) -> int:
    args = _arguments().parse_args(argv)
    try:
        source = args.source.read_text(encoding="utf-8")
        if args.emit == "hpx":
            nasm_text = compile_source(
                source, str(args.source), require_main=True,
                origin=args.load_origin, syscalls=True,
            )
            if args.load_origin != HPX_LOAD_ORIGIN:
                raise HolyPythonCompileError(f"this kernel expects HPX load origin 0x{HPX_LOAD_ORIGIN:04X}")
            assemble_hpx(nasm_text, args.output, args.nasm)
            kind = "HPX executable"
        else:
            nasm_text = compile_source(source, str(args.source), require_main=args.require_main)
            if args.emit == "asm":
                args.output.parent.mkdir(parents=True, exist_ok=True)
                args.output.write_text(nasm_text, encoding="utf-8")
                kind = "NASM source"
            else:
                assemble(nasm_text, args.output, args.nasm)
                kind = "x86 binary"
    except (OSError, UnicodeError, HolyPythonParseError, HolyPythonCompileError) as error:
        print(f"hpcc: error: {error}", file=sys.stderr)
        return 1
    print(f"hpcc: wrote {kind}: {args.output}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
