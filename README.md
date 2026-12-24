# multi-cpu-basic-compiler

`basc` compiles a BASIC program with line numbers into the assembly language of
several 8 bit processors. You assemble the result and load it on the machine.

| Target (`-t`) | Processor            | Runtime      | Assembler |
|---------------|----------------------|--------------|-----------|
| `2650n` (default) | Signetics 2650, machine code | `rt2650.asm` | `cpu2650asm` |
| `2650p`       | Signetics 2650, compact code | `rt2650.asm` | `cpu2650asm` |
| `6800p`       | Motorola 6800        | `rt6800.asm` | `as68` |
| `6809p`       | Motorola 6809        | `rt6809.asm` | `as09` |
| `6502p`       | MOS 6502             | `rt6502.asm` | `ca65`, `ld65` (cc65) |
| `8060p`       | INS8060 (SC/MP II)   | `rt8060.asm` | `cpu8060asm` |
| `8080p`       | Intel 8080 and 8085  | `rt8080.asm` | `z80asm -8` (z80pack) |

`cpu2650asm`, `as68`, `as09` and `cpu8060asm` are in
[retro-tools](https://github.com/6502addict/retro-tools).

## Build

Linux, with `gcc` and `make`.

    make
    make install        # programs in ~/bin, runtimes in ~/lib/basc

## Use

    basc -t 8080p -o prog.asm prog.bas
    z80asm -8 -fh -oprog.hex prog.asm

More details (in French) in [basc.md](basc.md).

## Games

The [games](games/README.md) directory compiles the programs of
"BASIC Computer Games", which you download yourself.

## License

Copyright (c) Didier (6502addict).

**The compiler** is free for noncommercial use, under the
[PolyForm Noncommercial License 1.0.0](LICENSE). For commercial use, contact me.

**The runtimes** (`rt*.asm`, `basc6502.cfg`) are public domain, see
[UNLICENSE](UNLICENSE). The same applies to the code that `basc` writes into
its output: **the programs you compile are yours**, and you may sell them.