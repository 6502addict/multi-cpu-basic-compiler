# Makefile of basc : the BASIC compiler
#
#   make            build basc and flexcmd here
#   make install    programs in $(BINDIR), runtimes (rt*.asm, basc6502.cfg) in $(LIBDIR)/basc
#   make uninstall
#   make clean
#
# basc finds its runtime with -r first, then in $BASC_LIB, then in the directory
# compiled in (BASC_LIBDIR = $(LIBDIR)/basc), then in the current directory.
# The settings (PREFIX, BINDIR, LIBDIR, DESTDIR) are in common.mk
#
# Also, to try a program :
#   make prog.hex         prog.bas -> INS8060 p-code      -> Intel HEX    (cpu8060asm)
#   make prog.8080.hex    prog.bas -> Intel 8080 p-code   -> Intel HEX    (z80asm -8)

include common.mk

CFLAGS  = -O2 -Wall -Wextra -std=c99

# the assemblers of the other targets, found in the PATH
CPU8060ASM ?= cpu8060asm
Z80ASM     ?= z80asm

SRCS     = basc.c lexer.c parser.c be2650.c be6800.c be6502.c be8060.c be8080.c bec.c
RUNTIMES = rt2650.asm rt6800.asm rt6809.asm rt6502.asm rt8060.asm rt8080.asm basc6502.cfg rtc.c
PROGS    = basc flexcmd cpmdisk
BASC_LIBDIR = $(LIBDIR)/basc

.PHONY: all install uninstall clean distclean FORCE

all: $(PROGS)

# the directory compiled in : rebuild when PREFIX or LIBDIR change
.libdir: FORCE
	@echo '$(BASC_LIBDIR)' | cmp -s - $@ || echo '$(BASC_LIBDIR)' > $@

FORCE:

basc: $(SRCS) basc.h .libdir
	$(CC) $(CFLAGS) -DBASC_LIBDIR='"$(BASC_LIBDIR)"' -o $@ $(SRCS) $(LDLIBS)

flexcmd: flexcmd.c
	$(CC) $(CFLAGS) -o $@ $< $(LDLIBS)

cpmdisk: cpmdisk.c
	$(CC) $(CFLAGS) -o $@ $< $(LDLIBS)

install: all
	mkdir -p $(DESTDIR)$(BINDIR) $(DESTDIR)$(BASC_LIBDIR)
	$(INSTALL) -m 755 $(PROGS) $(DESTDIR)$(BINDIR)
	$(INSTALL) -m 644 $(RUNTIMES) $(DESTDIR)$(BASC_LIBDIR)

uninstall:
	rm -f $(addprefix $(DESTDIR)$(BINDIR)/,$(PROGS))
	rm -rf $(DESTDIR)$(BASC_LIBDIR)

clean:
	rm -f $(PROGS) .libdir

distclean: clean

# make prog.hex : prog.bas -> prog.s8060 (INS8060 p-code) -> Intel HEX
%.s8060: %.bas basc
	./basc -t 8060p -r rt8060.asm -o $@ $<

%.hex: %.s8060
	$(CPU8060ASM) -x $@ $<

# make prog.8080.hex : prog.bas -> prog.s8080 (Intel 8080 p-code) -> Intel HEX
# (basc -e alcyane for the Alcyane instead of the Altair)
%.s8080: %.bas basc
	./basc -t 8080p -r rt8080.asm -o $@ $<

%.8080.hex: %.s8080
	$(Z80ASM) -8 -fh -o$@ $<
