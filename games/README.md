# BASIC Computer Games

The games of the book "BASIC Computer Games" (David H. Ahl, Creative Computing)
are not part of this repository. You download them, this Makefile compiles them.

## Use

1. Download `bcg.zip` from <http://vintage-basic.net/games.html> into this
   directory.
2. Build the compiler, one level up: `make -C ..`
3. `make`

The assemblers must be in the `PATH` (or in `~/bin`):

| Target      | Result | Assembler |
|-------------|--------|-----------|
| `2650`, `2650p` | `.pip` | `cpu2650asm` (retro-tools) |
| `6800`      | `.s19` | `as68` (retro-tools) |
| `6809`      | `.s19` | `as09` (retro-tools) |
| `6800-flex`, `6809-flex` | `.cmd` | `as68`, `as09` |
| `6502`      | `.bin` | `ca65`, `ld65` (cc65) |
| `8060`      | `.hex` | `cpu8060asm` (retro-tools) |
| `8080`      | `.hex` | `z80asm` (z80pack) |

Only some targets:

    make TARGETS="8080 6809"

The results are in `build/<target>/`. The errors are in `build.log`.

## Games that are not compiled

| Game | Reason |
|------|--------|
| `chief`, `lifefortwo`, `splat` | a `GOTO` or `THEN` to a line that is not in the program |
| `amazing`, `mastermind` | `DIM` with sizes given by variables, basc wants constants |
| `stockmarket` | a string and a number in `PRINT` without `;` (line 658) |
| `test` | `RUN "MENU"` |

The target `2650` (machine code) also skips `battle`, `civilwar`, `ftball`,
`hangman`, `hockey`, `salvo` and `superstartrek`, too big for the memory: use `2650p`.

To try one of them again, remove it from `SKIP` in the `Makefile`.

A game that compiles has not necessarily been played to the end.

## Altair 8800 with ALTMON

In ALTMON type `L0`, send `build/8080/<game>.hex`, then type `G0100` (four
digits, without Enter).

The program needs RAM up to `F7FF`.

## Options of basc

    make BASCFLAGS="-w"               # for all the games

Options for one game are set in the `Makefile`, see `BASCFLAGS_animal`.