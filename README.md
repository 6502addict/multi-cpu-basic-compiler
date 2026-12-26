# multi-cpu-basic-compiler

`basc` compiles a BASIC program with line numbers into the assembly language of
several 8 bit processors. You assemble the result and load it on the machine.

| Target (`-t`) | Processor            | Runtime      | Assembler or compiler |
|---------------|----------------------|--------------|-----------|
| `2650n` (default) | Signetics 2650, machine code | `rt2650.asm` | `cpu2650asm` |
| `2650p`       | Signetics 2650, compact code | `rt2650.asm` | `cpu2650asm` |
| `6800p`       | Motorola 6800        | `rt6800.asm` | `as68` |
| `6809p`       | Motorola 6809        | `rt6809.asm` | `as09` |
| `6502p`       | MOS 6502             | `rt6502.asm` | `ca65`, `ld65` (cc65) |
| `8060p`       | INS8060 (SC/MP II)   | `rt8060.asm` | `cpu8060asm` |
| `8080p`       | Intel 8080 and 8085  | `rt8080.asm` | `z80asm -8` (z80pack) |
| `c`           | ANSI C source        | `rtc.c`      | `gcc`, MinGW, MS-DOS compilers |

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

## Linux, Windows, MS-DOS

    basc -t c -o prog.c prog.bas
    gcc -O2 -o prog prog.c -lm                              # Linux
    x86_64-w64-mingw32-gcc -O2 -static -o prog.exe prog.c   # Windows console

The C is ANSI C (C89). With an MS-DOS compiler, big arrays of strings need
`-s 64` and a large memory model. The numbers have 6 significant digits and
the integers 16 bits, as on the 8 bit targets.

## CP/M

With `-e cpm` the 8080 program is a CP/M `.COM` file :

    basc -t 8080p -e cpm -o prog.asm prog.bas
    z80asm -8 -fb -oprog.com prog.asm

`cpmdisk`, of [retro-tools](https://github.com/6502addict/retro-tools), copies it to a disk
image of the Altair 8800 (88-DCDD, 8 inch) :

    cpmdisk -n data.dsk                 # new empty disk
    cpmdisk data.dsk prog.com
    cpmdisk -l data.dsk

The program needs the BDOS at B800 or above (`-m` changes this limit).

## Games

The [games](games/README.md) directory compiles the programs of
"BASIC Computer Games", which you download yourself.

## Download

Linux x86_64 and Windows 64 bits binaries are on the
[releases page](https://github.com/6502addict/multi-cpu-basic-compiler/releases/latest).

Linux, into `~/bin` and `~/lib` :

    tar -xzf basc-1.0-linux-x86_64.tar.gz -C ~ --strip-components=1

Windows : extract the zip, the programs are in `win32-retro-tools`.
The assemblers are in [retro-tools](https://github.com/6502addict/retro-tools).

## License

Copyright (c) Didier (6502addict).

**The compiler** is free for noncommercial use, under the
[PolyForm Noncommercial License 1.0.0](LICENSE). For commercial use, contact me.

**The runtimes** (`rt*.asm`, `rtc.c`, `basc6502.cfg`) are public domain, see
[UNLICENSE](UNLICENSE). The same applies to the code that `basc` writes into
its output: **the programs you compile are yours**, and you may sell them.