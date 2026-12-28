from __future__ import annotations

import unittest

from holy.compiler import compile_source
from holy.lexer import HolyPythonLexError, tokenize
from holy.parser import HolyPythonParseError, parse


class LexerTests(unittest.TestCase):
    def test_numbers_strings_and_locations(self) -> None:
        tokens = tokenize('mov ax, 0xBEEF ; comment\nlabel: db "x", 0\n')
        values = [(token.kind, token.value) for token in tokens if token.kind != "EOF"]
        self.assertIn(("NUMBER", "0xBEEF"), values)
        self.assertIn(("STRING", '"x"'), values)
        label = next(token for token in tokens if token.value == "label")
        self.assertEqual((label.line, label.column), (2, 1))

    def test_unterminated_string_is_reported(self) -> None:
        with self.assertRaises(HolyPythonLexError):
            tokenize('db "not closed\n')


class ParserTests(unittest.TestCase):
    def test_proc_main_and_data(self) -> None:
        program = parse('proc main\n mov ax, 1\n ret\nendproc\nmessage: db "OK", 0\n')
        self.assertTrue(program.has_main)
        self.assertEqual(
            [node.kind for node in program.statements],
            ["proc", "instruction", "instruction", "endproc", "label", "directive"],
        )

    def test_memory_operands_and_kernel_api_are_kept(self) -> None:
        source = "proc main\n mov [buffer + 2], al\n call hp_vga_print_at\n ret\nendproc\n"
        program = parse(source)
        asm = compile_source(source, require_main=True)
        self.assertIn("mov [buffer + 2], al", asm)
        self.assertIn("call hp_vga_print_at", asm)
        self.assertTrue(program.has_main)

    def test_nested_or_unclosed_procedure_is_rejected(self) -> None:
        with self.assertRaises(HolyPythonParseError):
            parse("proc main\nproc child\nendproc\nendproc\n")
        with self.assertRaises(HolyPythonParseError):
            parse("proc main\nret\n")

    def test_unknown_instruction_and_bad_brackets_are_rejected(self) -> None:
        with self.assertRaises(HolyPythonParseError):
            parse("proc main\nmovxx ax, bx\nendproc\n")
        with self.assertRaises(HolyPythonParseError):
            parse("proc main\nmov ax, [bx\nendproc\n")

    def test_constants_and_explicit_data(self) -> None:
        asm = compile_source("const SCREEN = 0xA000\ndata pixel: u8 = 0x0F\nproc main\n mov ax, SCREEN\n ret\nendproc\n")
        self.assertIn("SCREEN equ 0xA000", asm)
        self.assertIn("pixel: db 0x0F", asm)

    def test_no_hidden_stack_frame_or_implicit_return(self) -> None:
        asm = compile_source("proc main\nmov ax, 1\nendproc\n", require_main=True)
        self.assertNotIn("push bp", asm.lower())
        self.assertNotIn("mov bp, sp", asm.lower())
        self.assertNotIn("    ret", asm.lower())


if __name__ == "__main__":
    unittest.main()
