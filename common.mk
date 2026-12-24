# common.mk : the settings shared by every Makefile of tools/
#
# Each directory has its own Makefile, which starts with
#
#       include ../common.mk
#
# Nothing is built into the install directories : "make" builds in the source
# directory, "make install" copies.  Every variable can be given on the command
# line or in the environment :
#
#   make install                      into ~/bin and ~/lib   (default)
#   make PREFIX=/usr/local install    for the whole system   (as root)
#   make DESTDIR=/tmp/pkg install     for a package          (the prefix is not changed)
#
# A directory that only has programs, each built from one source  NAME.c , just says
#
#       PROGS = name1 name2
#       include ../common.mk
#
# and gets  all  install  uninstall  clean  from the rules at the end of this file.

PREFIX  ?= $(HOME)
BINDIR  ?= $(PREFIX)/bin
LIBDIR  ?= $(PREFIX)/lib
DESTDIR ?=

CC      ?= cc
CFLAGS  ?= -O2 -Wall -Wextra
LDLIBS  ?= -lm
INSTALL ?= install

MAKEFLAGS += --no-builtin-rules
.SUFFIXES:
.DELETE_ON_ERROR:

ifdef PROGS

.PHONY: all install uninstall clean distclean

all: $(PROGS)

$(PROGS): %: %.c
	$(CC) $(CFLAGS) $(LDFLAGS) -o $@ $< $(LDLIBS)

install: all
	mkdir -p $(DESTDIR)$(BINDIR)
	$(INSTALL) -m 755 $(PROGS) $(DESTDIR)$(BINDIR)

uninstall:
	rm -f $(addprefix $(DESTDIR)$(BINDIR)/,$(PROGS))

clean:
	rm -f $(PROGS) *.o

distclean: clean

endif
