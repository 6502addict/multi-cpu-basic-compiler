# Makefile of games/ : compiles the programs of "BASIC Computer Games" with basc
#
#   1. download bcg.zip into this directory (see README.md)
#   2. make                            all the games for all the targets
#      make TARGETS="8080 6809"        only for some targets
#      make disks                      CP/M disks with the games of 8080-cpm
#      make clean                      removes build/
#      make distclean                  removes build/ and src/
#
# The results are in build/<target>/.  A game that does not compile or does not
# fit in the memory does not stop the others, the summary lists it.

BASC    ?= ../basc
FLEXCMD ?= ../flexcmd
CPMDISK ?= ../cpmdisk
RT      ?= ..

# the assemblers, found in the PATH
ASM2650 ?= cpu2650asm
AS68    ?= as68
AS09    ?= as09
CA65    ?= ca65
LD65    ?= ld65
ASM8060 ?= cpu8060asm
Z80ASM  ?= z80asm

TARGETS ?= 2650 2650p 6800 6800-flex 6809 6809-flex 6502 8060 8080 8080-cpm c linux

# options given to basc, for all the games and for one game
BASCFLAGS ?=
# animal has DIM A$(200) : the strings must be shorter
BASCFLAGS_animal = -s 64
# hangman and love have big arrays of strings
BASCFLAGS_hangman = -s 64
BASCFLAGS_love = -s 64
FLAGS = $(BASCFLAGS) $(BASCFLAGS_$*)

# the file made for each target
EXT_2650      = pip
EXT_2650p     = pip
EXT_6800      = s19
EXT_6800-flex = cmd
EXT_6809      = s19
EXT_6809-flex = cmd
EXT_6502      = bin
EXT_8060      = hex
EXT_8080      = hex
EXT_8080-cpm  = com
EXT_c         = c
EXT_linux     = run

SOURCES = $(wildcard src/*.bas)
GAMES   = $(SOURCES:src/%.bas=%)
# the games that are not compiled, see README.md
SKIP      = amazing chief lifefortwo mastermind splat stockmarket test
# too big for the 2650 machine code (they are built by the target 2650p)
SKIP_2650 = battle civilwar ftball hangman hockey salvo superstartrek

# the games of one target
games_of = $(filter-out $(SKIP) $(SKIP_$(1)),$(GAMES))
FILES    = $(foreach t,$(TARGETS),$(patsubst %,build/$(t)/%.$(EXT_$(t)),$(call games_of,$(t))))

.PHONY: all build summary disks clean distclean
.DELETE_ON_ERROR:
.SECONDARY:

all: src/.unzipped
	@$(MAKE) --no-print-directory -k build > build.log 2>&1 || true
	@$(MAKE) --no-print-directory summary

# the sources : all the .bas of the zip file, without its directories
src/.unzipped: bcg.zip
	mkdir -p src
	unzip -q -o -j bcg.zip '*.bas' -d src
	touch $@

bcg.zip:
	@echo "bcg.zip is missing : see README.md" ; false

build: $(FILES)

summary:
	@$(foreach t,$(TARGETS), \
	    ok=0; bad=""; \
	    for g in $(call games_of,$(t)); do \
	        if [ -f build/$(t)/$$g.$(EXT_$(t)) ]; then ok=$$((ok+1)); else bad="$$bad $$g"; fi; \
	    done; \
	    printf '%-10s %3d of %d\n' "$(t)" $$ok $(words $(call games_of,$(t))); \
	    if [ -n "$$bad" ]; then echo "    failed :$$bad"; fi; )
	@echo "details of the errors : build.log"

# ---------------------------------------------------------------- 2650
build/2650/%.pip: src/%.bas
	@mkdir -p $(dir $@)
	$(BASC) -t 2650n $(FLAGS) -r $(RT)/rt2650.asm -o build/2650/$*.asm $<
	$(ASM2650) -x -p $@ build/2650/$*.asm

build/2650p/%.pip: src/%.bas
	@mkdir -p $(dir $@)
	$(BASC) -t 2650p $(FLAGS) -r $(RT)/rt2650.asm -o build/2650p/$*.asm $<
	$(ASM2650) -x -p $@ build/2650p/$*.asm

# ---------------------------------------------------------------- 6800, 6809
build/6800/%.s19: src/%.bas
	@mkdir -p $(dir $@)
	$(BASC) -t 6800p $(FLAGS) -r $(RT)/rt6800.asm -o build/6800/$*.asm $<
	$(AS68) build/6800/$*.asm -o $@

build/6800-flex/%.cmd: src/%.bas
	@mkdir -p $(dir $@)
	$(BASC) -t 6800p $(FLAGS) -e flex -r $(RT)/rt6800.asm -o build/6800-flex/$*.asm $<
	$(AS68) build/6800-flex/$*.asm -o build/6800-flex/$*.s19
	$(FLEXCMD) -o $@ build/6800-flex/$*.s19

build/6809/%.s19: src/%.bas
	@mkdir -p $(dir $@)
	$(BASC) -t 6809p $(FLAGS) -r $(RT)/rt6809.asm -o build/6809/$*.asm $<
	$(AS09) build/6809/$*.asm -o $@

build/6809-flex/%.cmd: src/%.bas
	@mkdir -p $(dir $@)
	$(BASC) -t 6809p $(FLAGS) -e flex -r $(RT)/rt6809.asm -o build/6809-flex/$*.asm $<
	$(AS09) build/6809-flex/$*.asm -o build/6809-flex/$*.s19
	$(FLEXCMD) -o $@ build/6809-flex/$*.s19

# ---------------------------------------------------------------- 6502
build/6502/%.bin: src/%.bas
	@mkdir -p $(dir $@)
	$(BASC) -t 6502p $(FLAGS) -r $(RT)/rt6502.asm -o build/6502/$*.s $<
	$(CA65) build/6502/$*.s -o build/6502/$*.o
	$(LD65) -C $(RT)/basc6502.cfg build/6502/$*.o -o $@

# ---------------------------------------------------------------- INS8060
build/8060/%.hex: src/%.bas
	@mkdir -p $(dir $@)
	$(BASC) -t 8060p $(FLAGS) -r $(RT)/rt8060.asm -o build/8060/$*.asm $<
	$(ASM8060) -x $@ build/8060/$*.asm

# ---------------------------------------------------------------- 8080
build/8080/%.hex: src/%.bas
	@mkdir -p $(dir $@)
	$(BASC) -t 8080p $(FLAGS) -r $(RT)/rt8080.asm -o build/8080/$*.asm $<
	$(Z80ASM) -8 -fh -o$@ build/8080/$*.asm

build/8080-cpm/%.com: src/%.bas
	@mkdir -p $(dir $@)
	$(BASC) -t 8080p $(FLAGS) -e cpm -r $(RT)/rt8080.asm -o build/8080-cpm/$*.asm $<
	$(Z80ASM) -8 -fb -o$@ build/8080-cpm/$*.asm

# ---------------------------------------------------------------- C sources
# one portable C file for each game, to compile on any machine
build/c/%.c: src/%.bas
	@mkdir -p $(dir $@)
	$(BASC) -t c $(FLAGS) -r $(RT)/rtc.c -o $@ $<

# ---------------------------------------------------------------- Linux
build/linux/%.run: src/%.bas
	@mkdir -p $(dir $@)
	$(BASC) -t c $(FLAGS) -r $(RT)/rtc.c -o build/linux/$*.c $<
	$(CC) -O1 -o $@ build/linux/$*.c -lm

# ---------------------------------------------------------------- CP/M disks
# the games do not fit on one disk : build/disks/games1.dsk, games2.dsk ...
# CP/M cuts the names to 8 characters : these ones would be the same
SHORT = superstartrek)    name=sstartrk ;; \
        superstartrekins) name=sstrkins ;; \
        tictactoe1)       name=tictac1  ;; \
        tictactoe2)       name=tictac2  ;;

disks:
	@ls build/8080-cpm/*.com > /dev/null 2>&1 || { echo "run make first" ; false ; }
	@rm -rf build/disks ; mkdir -p build/disks/names
	@n=1 ; $(CPMDISK) -n build/disks/games1.dsk || exit 1 ; \
	for c in build/8080-cpm/*.com; do \
	    name=$$(basename $$c .com) ; \
	    case $$name in $(SHORT) esac ; \
	    f=build/disks/names/$$name.com ; cp $$c $$f ; \
	    $(CPMDISK) build/disks/games$$n.dsk $$f 2> /dev/null ; s=$$? ; \
	    if [ $$s = 3 ]; then \
	        n=$$((n+1)) ; $(CPMDISK) -n build/disks/games$$n.dsk ; \
	        $(CPMDISK) build/disks/games$$n.dsk $$f || exit 1 ; \
	    elif [ $$s != 0 ]; then exit 1 ; fi ; \
	done ; rm -rf build/disks/names
	@for d in build/disks/*.dsk; do echo "== $$d" ; $(CPMDISK) -l $$d ; done

clean:
	rm -rf build build.log

distclean: clean
	rm -rf src
