# HolyC Language Work

HolyC is the planned low-level systems language for HolyPython OS. It is a custom language design for this repository and is not the TempleOS HolyC implementation.

The intended syntax is close to Intel-style Assembly: explicit registers, instructions, labels, memory operands, segments and data directives. The programmer controls addresses, storage layout, stack use and hardware access. The compiler must not hide allocations or insert automatic memory management.

Read the current proposal in [HOLYC_LANGUAGE.md](../docs/HOLYC_LANGUAGE.md). No HolyC compiler or runtime is implemented yet.
