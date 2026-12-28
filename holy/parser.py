"""Parser and structural validator for HolyPython v0.6 syntax."""

from __future__ import annotations

from dataclasses import dataclass
import re

from .lexer import HolyPythonLexError, Token, split_lines, tokenize


class HolyPythonParseError(ValueError):
    def __init__(self, message: str, line: int, column: int = 1) -> None:
        self.message = message
        self.line = line
        self.column = column
        super().__init__(f"{line}:{column}: {message}")


@dataclass(frozen=True)
class Statement:
    kind: str
    line: int
    text: str = ""
    name: str = ""
    data_type: str = ""


@dataclass(frozen=True)
class Program:
    statements: tuple[Statement, ...]
    has_main: bool


INSTRUCTIONS = {
    "mov", "lea", "push", "pop", "pushf", "popf", "add", "adc", "sub", "sbb",
    "inc", "dec", "cmp", "test", "and", "or", "xor", "not", "neg", "mul", "imul",
    "div", "idiv", "shl", "shr", "sar", "rol", "ror", "rcl", "rcr", "in", "out",
    "int", "iret", "call", "ret", "jmp", "je", "jz", "jne", "jnz", "ja", "jae",
    "jb", "jbe", "jc", "jnc", "jo", "jno", "js", "jns", "jp", "jnp", "jg", "jge",
    "jl", "jle", "jcxz", "loop", "loope", "loopz", "loopne", "loopnz", "rep", "repe",
    "repz", "repne", "repnz", "cld", "std", "cli", "sti", "hlt", "nop", "lodsb",
    "lodsw", "stosb", "stosw", "movsb", "movsw", "cmpsb", "cmpsw", "scasb", "scasw",
    "xchg", "cbw", "cwd", "lahf", "sahf", "wait", "lock", "aaa", "aas", "daa", "das",
    "aam", "aad", "xlat", "retf", "bound", "les", "lds", "enter", "leave",
}
DIRECTIVES = {"bits", "org", "section", "db", "dw", "dd", "resb", "resw", "equ", "align"}
DATA_TYPES = {"u8": "db", "u16": "dw", "u32": "dd"}
GPR16 = {"ax", "bx", "cx", "dx", "si", "di", "bp"}
KNOWN_HP_APIS = {
    "hp_vga_set_mode", "hp_vga_set_palette", "hp_vga_fill_rect", "hp_vga_put_pixel",
    "hp_vga_print_at", "hp_pit_get_ticks", "hp_pit_get_seconds", "hp_pit_sleep_ticks",
    "hp_keyboard_get_key", "hp_keyboard_get_char", "hp_keyboard_set_leds",
}
_CONDITION = re.compile(r"^(.+?)\s*(==|!=|<=|>=|<|>)\s*(.+?)$")
_CALC = re.compile(r"^calc\s+(ax|bx|cx|dx|si|di|bp)\s*=\s*(.+)$", re.IGNORECASE)


def _source_slice(source_line: str, first: Token, last: Token) -> str:
    start = first.column - 1
    end = last.column - 1 + len(last.value)
    return source_line[start:end].strip()


def _validate_balanced(tokens: list[Token]) -> None:
    pairs = {"LBRACKET": "RBRACKET", "LPAREN": "RPAREN"}
    closing = {value: key for key, value in pairs.items()}
    stack: list[Token] = []
    for token in tokens:
        if token.kind in pairs:
            stack.append(token)
        elif token.kind in closing:
            if not stack or stack[-1].kind != closing[token.kind]:
                raise HolyPythonParseError(f"unexpected {token.value!r}", token.line, token.column)
            stack.pop()
    if stack:
        token = stack[-1]
        expected = "]" if token.kind == "LBRACKET" else ")"
        raise HolyPythonParseError(f"missing {expected!r}", token.line, token.column)


def _validate_condition(text: str, line: int, column: int) -> str:
    match = _CONDITION.match(text.strip())
    if not match:
        raise HolyPythonParseError(
            "condition must be: operand ==|!=|<|<=|>|>= operand", line, column
        )
    left, operator, right = (part.strip() for part in match.groups())
    if not left or not right or "," in left or "," in right:
        raise HolyPythonParseError("invalid condition operands", line, column)
    memory_left = re.fullmatch(r"(?:(?:byte|word|dword)\s+)?\[[^\]]+\]", left, re.IGNORECASE) is not None
    register_left = re.fullmatch(r"(?:ax|bx|cx|dx|si|di|bp|sp|al|ah|bl|bh|cl|ch|dl|dh)", left, re.IGNORECASE) is not None
    symbol_left = re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", left) is not None
    if not (memory_left or register_left or symbol_left):
        raise HolyPythonParseError("left comparison operand must be a register or memory operand", line, column)
    return f"{left} {operator} {right}"


def parse(source: str) -> Program:
    try:
        token_lines = split_lines(tokenize(source))
    except HolyPythonLexError as error:
        raise HolyPythonParseError(error.message, error.line, error.column) from error

    source_lines = source.splitlines()
    statements: list[Statement] = []
    current_proc: str | None = None
    defined_labels: set[str] = set()
    control_stack: list[dict[str, object]] = []
    has_main = False

    for tokens in token_lines:
        line_no = tokens[0].line
        source_line = source_lines[line_no - 1] if line_no <= len(source_lines) else ""
        _validate_balanced(tokens)
        first = tokens[0].value.lower()

        if len(tokens) >= 2 and tokens[0].kind == "IDENT" and tokens[1].kind == "COLON":
            label = tokens[0].value
            if label in defined_labels:
                raise HolyPythonParseError(f"duplicate label {label!r}", line_no, tokens[0].column)
            defined_labels.add(label)
            statements.append(Statement("label", line_no, name=label))
            tokens = tokens[2:]
            if not tokens:
                continue
            first = tokens[0].value.lower()

        if first == "const":
            if len(tokens) < 4 or tokens[1].kind != "IDENT" or tokens[2].kind != "EQUAL":
                raise HolyPythonParseError("expected: const NAME = expression", line_no, tokens[0].column)
            expression = _source_slice(source_line, tokens[3], tokens[-1])
            if not expression:
                raise HolyPythonParseError("constant expression is empty", line_no, tokens[2].column + 1)
            statements.append(Statement("const", line_no, text=expression, name=tokens[1].value))
            continue

        if first == "data":
            if len(tokens) < 6 or tokens[1].kind != "IDENT" or tokens[2].kind != "COLON" or tokens[3].kind != "IDENT" or tokens[4].kind != "EQUAL":
                raise HolyPythonParseError("expected: data NAME: u8|u16|u32 = expression", line_no, tokens[0].column)
            data_type = tokens[3].value.lower()
            if data_type not in DATA_TYPES:
                raise HolyPythonParseError(f"unsupported data type {data_type!r}; use u8, u16 or u32", line_no, tokens[3].column)
            expression = _source_slice(source_line, tokens[5], tokens[-1])
            if not expression:
                raise HolyPythonParseError("data initializer is empty", line_no, tokens[4].column + 1)
            name = tokens[1].value
            if name in defined_labels:
                raise HolyPythonParseError(f"duplicate symbol {name!r}", line_no, tokens[1].column)
            defined_labels.add(name)
            statements.append(Statement("data", line_no, text=expression, name=name, data_type=data_type))
            continue

        if first == "proc":
            if len(tokens) != 2 or tokens[1].kind != "IDENT":
                raise HolyPythonParseError("expected: proc NAME", line_no, tokens[0].column)
            if current_proc is not None:
                raise HolyPythonParseError(f"nested procedure inside {current_proc!r} is not supported", line_no, tokens[0].column)
            name = tokens[1].value
            if name in defined_labels:
                raise HolyPythonParseError(f"duplicate procedure {name!r}", line_no, tokens[1].column)
            current_proc = name
            defined_labels.add(name)
            has_main = has_main or name == "main"
            statements.append(Statement("proc", line_no, name=name))
            continue

        if first == "endproc":
            if len(tokens) != 1:
                raise HolyPythonParseError("endproc takes no operands", line_no, tokens[0].column)
            if current_proc is None:
                raise HolyPythonParseError("endproc without a matching proc", line_no, tokens[0].column)
            if control_stack:
                raise HolyPythonParseError("all if/while blocks must close before endproc", line_no, tokens[0].column)
            statements.append(Statement("endproc", line_no, name=current_proc))
            current_proc = None
            continue

        if first == "calc":
            match = _CALC.match(source_line.strip())
            if not match:
                raise HolyPythonParseError("expected: calc REGISTER = arithmetic-expression", line_no, tokens[0].column)
            destination, expression = match.groups()
            if not expression.strip():
                raise HolyPythonParseError("arithmetic expression is empty", line_no, tokens[0].column)
            statements.append(Statement("calc", line_no, text=expression.strip(), name=destination.lower()))
            continue

        if first in ("if", "while"):
            if current_proc is None:
                raise HolyPythonParseError(f"{first} is only valid inside a procedure", line_no, tokens[0].column)
            condition_text = source_line.strip()[len(first):].strip()
            condition_text = _validate_condition(condition_text, line_no, tokens[0].column)
            statements.append(Statement(first, line_no, text=condition_text))
            control_stack.append({"kind": first, "line": line_no, "else": False})
            continue

        if first == "else":
            if len(tokens) != 1 or not control_stack or control_stack[-1]["kind"] != "if":
                raise HolyPythonParseError("else without a matching if", line_no, tokens[0].column)
            if control_stack[-1]["else"]:
                raise HolyPythonParseError("an if block can contain only one else", line_no, tokens[0].column)
            control_stack[-1]["else"] = True
            statements.append(Statement("else", line_no))
            continue

        if first == "endif":
            if len(tokens) != 1 or not control_stack or control_stack[-1]["kind"] != "if":
                raise HolyPythonParseError("endif without a matching if", line_no, tokens[0].column)
            control_stack.pop()
            statements.append(Statement("endif", line_no))
            continue

        if first == "endwhile":
            if len(tokens) != 1 or not control_stack or control_stack[-1]["kind"] != "while":
                raise HolyPythonParseError("endwhile without a matching while", line_no, tokens[0].column)
            control_stack.pop()
            statements.append(Statement("endwhile", line_no))
            continue

        if first in ("extern", "global"):
            if len(tokens) != 2 or tokens[1].kind != "IDENT":
                raise HolyPythonParseError(f"expected: {first} SYMBOL", line_no, tokens[0].column)
            symbol = tokens[1].value
            if first == "extern" and symbol.lower() not in KNOWN_HP_APIS:
                raise HolyPythonParseError(
                    f"extern is limited to documented kernel API symbols; {symbol!r} is not one",
                    line_no, tokens[1].column,
                )
            statements.append(Statement(first, line_no, name=symbol))
            continue

        if first in DIRECTIVES:
            statements.append(Statement("directive", line_no, text=_source_slice(source_line, tokens[0], tokens[-1])))
            continue

        if first not in INSTRUCTIONS:
            raise HolyPythonParseError(f"unknown instruction or directive {tokens[0].value!r}", line_no, tokens[0].column)

        operands = tokens[1:]
        no_operand = {"ret", "retf", "iret", "cli", "sti", "cld", "std", "hlt", "nop", "pushf", "popf", "cbw", "cwd", "lahf", "sahf", "wait", "aaa", "aas", "daa", "das"}
        if first in no_operand and operands:
            raise HolyPythonParseError(f"{first} does not take operands in this compiler version", line_no, operands[0].column)
        if first not in no_operand and not operands:
            raise HolyPythonParseError(f"{first} requires an operand", line_no, tokens[0].column)
        statements.append(Statement("instruction", line_no, text=_source_slice(source_line, tokens[0], tokens[-1])))

    if current_proc is not None:
        line_no = statements[-1].line if statements else 1
        raise HolyPythonParseError(f"procedure {current_proc!r} is missing endproc", line_no)
    if control_stack:
        block = control_stack[-1]
        raise HolyPythonParseError(f"{block['kind']} block is missing its closing directive", int(block["line"]))
    if not statements:
        raise HolyPythonParseError("source file is empty", 1, 1)
    return Program(tuple(statements), has_main)
