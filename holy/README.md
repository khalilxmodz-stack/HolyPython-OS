# HolyPython Language

HolyPython is the planned low-level systems language for HolyPython OS.

Its syntax will be close to Intel Assembly, while remaining a distinct language with a small grammar. The programmer owns memory layout and behavior: addresses, operand widths, segment selection, registers and stack operations remain explicit.

The compiler must not add garbage collection, hidden heap allocation, implicit pointer relocation, automatic bounds checks for raw memory or hidden stack frames.

Read the current design in ../docs/HOLYPYTHON_LANGUAGE.md. The compiler is not implemented yet.
