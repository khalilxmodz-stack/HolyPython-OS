"""Line-aware HolyPython lexer."""

from __future__ import annotations

from dataclasses import dataclass
from typing import Iterable


@dataclass(frozen=True)
class Token:
    kind: str
    value: str
    line: int
    column: int


class HolyPythonLexError(ValueError):
    def __init__(self, message: str, line: int, column: int) -> None:
        self.message = message
        self.line = line
        self.column = column
        super().__init__(f"{line}:{column}: {message}")


_HEX = "0123456789abcdefABCDEF"
_BIN = "01"
_ID_START = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_.$"
_ID_BODY = _ID_START + "0123456789"
_PUNCTUATION = {
    ",": "COMMA", ":": "COLON", "[": "LBRACKET", "]": "RBRACKET",
    "(": "LPAREN", ")": "RPAREN", "+": "PLUS", "-": "MINUS",
    "*": "STAR", "/": "SLASH", "%": "PERCENT", "=": "EQUAL",
    "<": "LESS", ">": "GREATER", "&": "AMP", "|": "PIPE", "^": "CARET",
}


def _read_quoted(source: str, index: int, quote: str, line: int, column: int) -> tuple[str, int]:
    start = index
    index += 1
    while index < len(source):
        char = source[index]
        if char == "\\":
            index += 1
            if index >= len(source):
                raise HolyPythonLexError("unterminated escape sequence", line, column)
            if source[index] == "x":
                if index + 2 >= len(source) or any(c not in _HEX for c in source[index + 1:index + 3]):
                    raise HolyPythonLexError("\\x escape requires two hexadecimal digits", line, column)
                index += 3
                continue
            if source[index] not in "\\\"'nrt0":
                raise HolyPythonLexError(f"unknown escape sequence \\{source[index]}", line, column)
            index += 1
            continue
        if char == quote:
            return source[start:index + 1], index + 1
        if char == "\n":
            raise HolyPythonLexError("newline inside quoted literal", line, column)
        index += 1
    raise HolyPythonLexError("unterminated quoted literal", line, column)


def tokenize(source: str) -> list[Token]:
    """Return tokens with 1-based source line and column coordinates."""
    tokens: list[Token] = []
    index = 0
    line = 1
    column = 1
    while index < len(source):
        char = source[index]
        if char in " \t\r":
            index += 1
            column += 1
            continue
        if char == "\n":
            tokens.append(Token("NEWLINE", "\n", line, column))
            index += 1
            line += 1
            column = 1
            continue
        if char in ";#":
            while index < len(source) and source[index] != "\n":
                index += 1
                column += 1
            continue
        if char in "\"'":
            quote_line, quote_column = line, column
            value, next_index = _read_quoted(source, index, char, line, column)
            tokens.append(Token("STRING" if char == '"' else "CHAR", value, quote_line, quote_column))
            column += next_index - index
            index = next_index
            continue
        if char.isdigit():
            start = index
            if source.startswith(("0x", "0X"), index):
                index += 2
                digits = index
                while index < len(source) and source[index] in _HEX:
                    index += 1
                if index == digits:
                    raise HolyPythonLexError("hexadecimal literal requires digits", line, column)
            elif source.startswith(("0b", "0B"), index):
                index += 2
                digits = index
                while index < len(source) and source[index] in _BIN:
                    index += 1
                if index == digits:
                    raise HolyPythonLexError("binary literal requires digits", line, column)
            else:
                while index < len(source) and source[index].isdigit():
                    index += 1
            value = source[start:index]
            tokens.append(Token("NUMBER", value, line, column))
            column += index - start
            continue
        if char in _ID_START:
            start = index
            while index < len(source) and source[index] in _ID_BODY:
                index += 1
            value = source[start:index]
            tokens.append(Token("IDENT", value, line, column))
            column += index - start
            continue
        two = source[index:index + 2]
        two_kind = {"==": "CMP_EQ", "!=": "CMP_NE", "<=": "CMP_LE", ">=": "CMP_GE", "<<": "LSHIFT", ">>": "RSHIFT"}.get(two)
        if two_kind:
            tokens.append(Token(two_kind, two, line, column))
            index += 2
            column += 2
            continue
        if char == "!":
            raise HolyPythonLexError("expected '!=' comparison operator", line, column)
        kind = _PUNCTUATION.get(char)
        if kind:
            tokens.append(Token(kind, char, line, column))
            index += 1
            column += 1
            continue
        raise HolyPythonLexError(f"unexpected character {char!r}", line, column)
    tokens.append(Token("EOF", "", line, column))
    return tokens


def split_lines(tokens: Iterable[Token]) -> list[list[Token]]:
    """Group tokens by source line, omitting blank lines and EOF."""
    lines: list[list[Token]] = []
    current: list[Token] = []
    for token in tokens:
        if token.kind in ("NEWLINE", "EOF"):
            if current:
                lines.append(current)
                current = []
            continue
        current.append(token)
    if current:
        lines.append(current)
    return lines
