from __future__ import annotations

import struct
import tempfile
import unittest
from pathlib import Path

from holy.compiler import (
    HPX_HEADER,
    HPX_MAGIC,
    HolyPythonCompileError,
    assemble_hpx,
    compile_source,
)
from holy.lexer import HolyPythonLexError, tokenize
from holy.parser import HolyPythonParseError, parse


class LexerTests(unittest.TestCase):
    def test_numbers_strings_comparisons_and_locations(self) -> None:
        tokens = tokenize('mov ax, 0xBEEF ; comment\nif ax >= 4\nlabel: db "x", 0\n')
        values = [(token.kind, token.value) for token in tokens if token.kind != "EOF"]
        self.assertIn(("NUMBER", "0xBEEF"), values)
        self.assertIn(("CMP_GE", ">="), values)
        self.assertIn(("STRING", '"x"'), values)
        label = next(token for token in tokens if token.value == "label")
        self.assertEqual((label.line, label.column), (3, 1))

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

    def test_if_else_while_blocks(self) -> None:
        program = parse(
            "proc main\n"
            " mov ax, 4\n"
            "while ax > 0\n"
            " calc ax = ax - 1\n"
            "endwhile\n"
            "if ax == 0\n"
            " mov bx, 1\n"
            "else\n"
            " mov bx, 2\n"
            "endif\n"
            " ret\nendproc\n"
        )
        kinds = [node.kind for node in program.statements]
        self.assertIn("while", kinds)
        self.assertIn("endwhile", kinds)
        self.assertIn("if", kinds)
        self.assertIn("else", kinds)
        self.assertIn("endif", kinds)

    def test_bad_control_flow_is_rejected(self) -> None:
        invalid = (
            "proc main\nelse\nendproc\n",
            "proc main\nif ax == 0\nendproc\n",
            "proc main\nwhile ax > 0\nendif\nendproc\n",
            "proc main\nif ax == 0\nelse\nelse\nendif\nendproc\n",
        )
        for source in invalid:
            with self.subTest(source=source), self.assertRaises(HolyPythonParseError):
                parse(source)

    def test_arithmetic_destination_is_a_16_bit_register(self) -> None:
        with self.assertRaises(HolyPythonParseError):
            parse("proc main\ncalc eax = 4 + 2\nendproc\n")

    def test_memory_operands_and_kernel_api_are_kept(self) -> None:
        source = "proc main\n mov [buffer + 2], al\n call hp_vga_print_at\n ret\nendproc\n"
        program = parse(source)
        asm = compile_source(source, require_main=True)
        self.assertIn("mov [buffer + 2], al", asm)
        self.assertIn("call hp_vga_print_at", asm)
        self.assertTrue(program.has_main)

    def test_unclosed_procedure_is_rejected(self) -> None:
        with self.assertRaises(HolyPythonParseError):
            parse("proc main\nret\n")

    def test_unknown_instruction_and_bad_brackets_are_rejected(self) -> None:
        with self.assertRaises(HolyPythonParseError):
            parse("proc main\nmovxx ax, bx\nendproc\n")
        with self.assertRaises(HolyPythonParseError):
            parse("proc main\nmov ax, [bx\nendproc\n")


class CompilerTests(unittest.TestCase):
    def test_constant_expression_folding(self) -> None:
        asm = compile_source("proc main\ncalc ax = 2 + 3 * 4\nret\nendproc\n", require_main=True)
        self.assertIn("mov ax, 14", asm)

    def test_register_arithmetic_and_multiply(self) -> None:
        asm = compile_source(
            "proc main\ncalc ax = bx + 5\ncalc ax = ax * 3\nret\nendproc\n"
        )
        self.assertIn("add ax, 5", asm)
        self.assertIn("mov bx, 3", asm)
        self.assertIn("mul bx", asm)

    def test_division_and_modulo_use_explicit_registers(self) -> None:
        asm = compile_source(
            "proc main\ncalc ax = bx / cx\ncalc dx = bx % cx\nret\nendproc\n"
        )
        self.assertEqual(asm.count("div "), 2)
        self.assertIn("xor dx, dx", asm)

    def test_if_else_while_lower_to_x86_jumps(self) -> None:
        source = (
            "proc main\ncalc ax = 5\n"
            "while ax > 0\ncalc ax = ax - 1\nendwhile\n"
            "if ax == 0\nmov bx, 1\nelse\nmov bx, 2\nendif\nret\nendproc\n"
        )
        asm = compile_source(source, require_main=True)
        self.assertIn("cmp ax, 0", asm)
        self.assertIn("jbe __hp_while_end_", asm)
        self.assertIn("jne __hp_if_false_", asm)
        self.assertIn("jmp __hp_if_end_", asm)

    def test_hpx_emission_uses_syscalls_and_fixed_origin(self) -> None:
        source = "proc main\ncall hp_vga_fill_rect\nret\nendproc\n"
        asm = compile_source(source, require_main=True, origin=0x8000, syscalls=True)
        self.assertIn("ORG 0x8000", asm)
        self.assertIn("mov di, 3", asm)
        self.assertIn("int 0x80", asm)
        self.assertIn("jmp __hp_program_entry", asm)

    def test_no_hidden_stack_frame_or_implicit_return(self) -> None:
        asm = compile_source("proc main\nmov ax, 1\nendproc\n", require_main=True)
        self.assertNotIn("push bp", asm.lower())
        self.assertNotIn("mov bp, sp", asm.lower())
        self.assertNotIn("    ret", asm.lower())

    def test_hpx_container_header(self) -> None:
        source = "proc main\nmov ax, 1\nret\nendproc\n"
        asm = compile_source(source, require_main=True, origin=0x8000, syscalls=True)
        with tempfile.TemporaryDirectory() as temp_dir:
            path = Path(temp_dir) / "test.hpx"
            assemble_hpx(asm, path)
            data = path.read_bytes()
        magic, entry, size = HPX_HEADER.unpack(data[:HPX_HEADER.size])
        self.assertEqual(magic, HPX_MAGIC)
        self.assertEqual(entry, 0)
        self.assertEqual(len(data) - HPX_HEADER.size, size)
        self.assertGreater(size, 0)


if __name__ == "__main__":
    unittest.main()
