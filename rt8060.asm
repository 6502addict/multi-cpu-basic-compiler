;  rt8060.asm : runtime library of the programs compiled by basc -t 8060p.
;  basc writes this file in front of the compiled program ; the sections
;  between ;>NAME and ;<NAME are copied when needed. Assemble with scmp_asm
;  (syntax without --kas), load the Intel HEX file with the L command of the
;  monitor of the emulator.  Unlicense : free for all.
;
;  INS8060 (SC/MP) p-code target.  Same data formats as the 2650 / 6800 /
;  6502 runtimes (4 byte packed BCD floats, 16 bit little endian integers).
;  Things to know about the SC/MP :
;   - the program counter and all pointer arithmetic wrap inside a 4K page,
;     so the code never flows or jumps over a $x000 boundary : ROOM, NOCROSS
;     and PCHK (which emits the OPAD p-code) take care of it
;   - subroutines are called with XPPC P3 (target = address-1), the return
;     stack lives in RSPAGE
;   - P2 = DPAGE+$80 for ever, DPAGE = top of the memory of the program
;     (default $F800, at most $FC00), 6850 console at $FF00/$FF01
;======================================================================
;>ZP
;======================================================================
;  Variables of the runtime : one page of 256 bytes at DPAGE (the top of
;  the memory of the program).  P2 points to DPAGE+$80 for ever, so a
;  variable is read with  LD name(P2)  (the displacement is -127..+127).
;======================================================================
ASIGN    = -127
AEXP     = -126
AD       = -125
BSIGN    = -116
BEXP     = -115
BD       = -114
PD       = -105
PNUM     = -91
ERRFL    = -87
COUNT    = -86
STICKY   = -85
PRTMP    = -84
COL      = -83
CHSAV    = -82
SLEN     = -81
SLEN2    = -80
CNT      = -79
TOSTR    = -78
SIGN     = -77
MCNT     = -76
NDIG     = -75
PIDX     = -74
PLAST    = -73
PINT     = -72
PCNT     = -71
MASK     = -70
IHAVE    = -69
IMORE    = -68
NSIG     = -67
POINT    = -66
SEEN     = -65
ESIGN    = -64
EVAL     = -63
FCODE    = -62
WRAP     = -61
GSP      = -60
MX       = -59
TL       = -58
PH       = -57
PL       = -56
RH       = -54
RL       = -55
CSP      = -53
T0       = -52
T1       = -51
T2       = -50
T3       = -49
IA       = -48
IB       = -46
MA       = -44
MB       = -42
LINENO   = -40
PSRC     = -38
PDST     = -36
SWP      = -34
PIP      = -32
EA       = -30
TPA      = -28
TP       = -26
IPOS     = -24
DPTR     = -22
SDST     = -20
P        = -18
PEND     = -16
SPTR     = -14
ADESC    = -12
SEED     = -5                    ; RND : 3 bytes, high byte first
; the page of the variables : -127 .. -6 (ADESC is 7 bytes), SEED -5 .. -3, the mathematics from -2 (ZPMATH)

;----------------------------------------------------------------------
;  Macros : subroutines, 16 bit moves, alignment
;----------------------------------------------------------------------
CALL     MACRO  s
         XAE
         LDI    L(s-1)
         XPAL   P3
         LDI    H(s-1)
         XPAH   P3
         XPPC   P3
         ENDM

;  jump to s, P3 is kept
JMPF     MACRO  s
         LDI    L(s-1)
         XPAL   P1
         LDI    H(s-1)
         XPAH   P1
         XPPC   P1
         ENDM

ENTER    MACRO
         JMPF   PUSHR
         ENDM

LEAVE    MACRO
         XAE
         JMPF   POPR
         ENDM

;  P1 = the 16 bit variable v / the variable v = P1 (P1 is destroyed)
LDP      MACRO  v
         LD     v(P2)
         XPAL   P1
         LD     v+1(P2)
         XPAH   P1
         ENDM
STP      MACRO  v
         XPAL   P1
         ST     v(P2)
         XPAH   P1
         ST     v+1(P2)
         ENDM

;  v = v + n  (n = 0..127)
ADDW     MACRO  v,n
         CCL
         LD     v(P2)
         ADI    n
         ST     v(P2)
         LD     v+1(P2)
         ADI    0
         ST     v+1(P2)
         ENDM

;  d = s (16 bits)
MOVW     MACRO  d,s
         LD     s(P2)
         ST     d(P2)
         LD     s+1(P2)
         ST     d+1(P2)
         ENDM

;  go to the next page of 4 KB if less than n bytes are left in this one
ROOM     MACRO  n
         IF     ((0x1000 - (. & 0x0FFF) - n) >> 20) & 1
         ORG    ((. + 0x0FFF) & 0xF000) + 1       ; not on the first byte : a call goes to x-1, which would wrap
         ENDIF
         ENDM
;  the next object is aligned on n (a power of 2)
ALIGN    MACRO  n
         ORG    (. + n - 1) & ~(n - 1)
         ENDM
;  reserve n bytes (nothing is loaded)
RES      MACRO  n
         ORG    . + n
         ENDM

;  the return stack : 2 bytes per level, the index CSP is in the page of the variables

;  16 bit helpers on the variables of the page (CY and OV are those of the last addition)
INCW     MACRO  v
         ILD    v(P2)
         JNZ    .+4
         ILD    v+1(P2)
         ENDM
DECW     MACRO  v
         LD     v(P2)
         JNZ    .+4
         DLD    v+1(P2)
         DLD    v(P2)
         ENDM
ADDV     MACRO  d,s
         CCL
         LD     d(P2)
         ADD    s(P2)
         ST     d(P2)
         LD     d+1(P2)
         ADD    s+1(P2)
         ST     d+1(P2)
         ENDM
SUBV     MACRO  d,s
         SCL
         LD     d(P2)
         CAD    s(P2)
         ST     d(P2)
         LD     d+1(P2)
         CAD    s+1(P2)
         ST     d+1(P2)
         ENDM
SHLW     MACRO  v
         CCL
         LD     v(P2)
         ADD    v(P2)
         ST     v(P2)
         LD     v+1(P2)
         ADD    v+1(P2)
         ST     v+1(P2)
         ENDM
;  v = 0 / v = n
CLRW     MACRO  v
         LDI    0
         ST     v(P2)
         ST     v+1(P2)
         ENDM
SETW     MACRO  v,n
         LDI    L(n)
         ST     v(P2)
         LDI    H(n)
         ST     v+1(P2)
         ENDM
;  branches on the carry and on the overflow of the last addition or subtraction (AC is lost)
BCS      MACRO  s
         CSA
         ANI    $80
         JNZ    s
         ENDM
BCC      MACRO  s
         CSA
         ANI    $80
         JZ     s
         ENDM
BVS      MACRO  s
         CSA
         ANI    $40
         JNZ    s
         ENDM
;  conditional jumps to anywhere (the instruction before sets AC)
JZF      MACRO  s
         JNZ    .+9
         JMPF   s
         ENDM
JNZF     MACRO  s
         JZ     .+9
         JMPF   s
         ENDM
;  the next object has to fit in the page of 256 bytes
FIT      MACRO  n
         IF     ((0x100 - (. & 0xFF) - n) >> 20) & 1
         ORG    (. + 0xFF) & 0xFF00
         ENDIF
         ENDM
RW       = RL                    ; RL, RH : a 16 bit variable
TW       = TL                    ; TL, PH : a 16 bit variable
;  P1 = the address of the variable v of the page / of the element MX of the array v
PTR      MACRO  v
         LDI    H(DPAGE)
         XPAH   P1
         LDI    L(DPAGE+0x80+v)
         XPAL   P1
         ENDM
IDX      MACRO  v
         LDI    H(DPAGE)
         XPAH   P1
         CCL
         LD     MX(P2)
         ADI    L(0x80+v)
         XPAL   P1
         ENDM
;  the next object (n bytes) must not cross a multiple of $1000
NOCROSS  MACRO  n
         IF     ((0x1000 - (. & 0x0FFF) - n) >> 20) & 1
         ORG    (. + 0x0FFF) & 0xF000
         ENDIF
         ENDM
;  the next operation of the virtual machine (n bytes) must not cross a multiple of $1000
PCHK     MACRO  n
         IF     ((0x1000 - (. & 0x0FFF) - n) >> 20) & 1
         DB     OPAD
         ORG    (. + 0x0FFF) & 0xF000
         ENDIF
         ENDM
;<ZP
;>BARE
;======================================================================
;  The machine : a 6850 ACIA at $FF00 (status/control) and $FF01 (data)
;======================================================================
UART     = $FF00
RXRDY    = 1                     ; status : receiver data register full
TXRDY    = 2                     ; status : transmitter data register empty

;  the console is initialised : master reset, 8 bits, no parity, 1 stop, clock / 16
MINIT:   LDI    H(UART)
         XPAH   P1
         LDI    L(UART)
         XPAL   P1
         LDI    3
         ST     0(P1)
         LDI    $15
         ST     0(P1)
         XPPC   P3

;  E = the character to send (P1 and AC are destroyed)
COUT:    LDI    H(UART)
         XPAH   P1
         LDI    L(UART)
         XPAL   P1
COUT1:   LD     0(P1)
         ANI    TXRDY
         JZ     COUT1
         LDE
         ST     1(P1)
         XPPC   P3

;  AC = the next character of the keyboard (waits for it), P1 destroyed
GETC:    LDI    H(UART)
         XPAH   P1
         LDI    L(UART)
         XPAL   P1
GETC1:   LD     0(P1)
         ANI    RXRDY
         JZ     GETC1
         LD     1(P1)
         XPPC   P3

;  AC = the next character, or 0 if there is none
KEYIN:   LDI    H(UART)
         XPAH   P1
         LDI    L(UART)
         XPAL   P1
         LD     0(P1)
         ANI    RXRDY
         JZ     KEYIN1
         LD     1(P1)
KEYIN1:  XPPC   P3

;  a key waiting is Ctrl-C : the program stops (BREAK) ; JMPF'd from the VM
CHKBRK:  ENTER
         CALL   KEYIN
         XRI    CTRLC
         JNZ    CHKBR1
         JMPF   ERBRK
CHKBR1:  LEAVE

;  the end of the program : back to the monitor
MONITOR: HALT
         JMP    MONITOR
;<BARE
;>CORE
CR       = 13
LF       = 10
SPACE    = 32
CTRLC    = 3

;----------------------------------------------------------------------
;  Subroutines.  The INS8060 has no stack and no call instruction :
;
;    CALL x      P3 = x-1, XPPC P3 : P3 is the return address, the
;                routine ends with XPPC P3 (RTS) if it calls nothing
;    ENTER       first instruction of a routine that calls others :
;                P3 is pushed on the return stack (page RSPAGE)
;    LEAVE       its last instruction : pops P3 and returns
;
;  P2 is the page of the variables for ever.  P1, AC and E are free.
;  The pointers wrap in a page of 4 KB, so nothing that is walked by a
;  pointer may cross a multiple of $1000 (see ROOM, ALIGN, NOCROSS).
;----------------------------------------------------------------------
PUSHR:   XPAL   P1               ; P1 is the way back to the routine
         ST     T0(P2)
         XPAH   P1
         ST     T1(P2)
         LDI    H(RSPAGE)
         XPAH   P1
         LD     CSP(P2)
         XPAL   P1
         XPAL   P3
         ST     @1(P1)
         XPAH   P3
         ST     @1(P1)
         XPAL   P1
         ST     CSP(P2)
         LD     T0(P2)
         XPAL   P1
         LD     T1(P2)
         XPAH   P1
         XPPC   P1

POPR:    LDI    H(RSPAGE)
         XPAH   P1
         LD     CSP(P2)
         XPAL   P1
         LD     @-1(P1)
         XPAH   P3
         LD     @-1(P1)
         XPAL   P3
         XPAL   P1
         ST     CSP(P2)
         LDE
         XPPC   P3

;----------------------------------------------------------------------
;  set the state of the runtime and clear the variables of the program
;----------------------------------------------------------------------
         ROOM   160
RTINIT:  ENTER
         LDI    WRAPV              ; set by the compiler : option -w
         ST     WRAP(P2)
         CALL   MINIT              ; the console : the machine
         LDI    0
         ST     COL(P2)
         ST     TOSTR(P2)
         ST     ERRFL(P2)
         ST     GSP(P2)
         ST     SEED(P2)
         ST     SEED+1(P2)
         ST     SEED+2(P2)
         CLRW   LINENO
         SETW   P,VARBEG
         SETW   PEND,VAREND
         CALL   MEMCLR
         LEAVE

;  clear the memory from [P] to [PEND] excluded
MEMCLR:  LD     P(P2)
         XOR    PEND(P2)
         JNZ    MEMCL3
         LD     P+1(P2)
         XOR    PEND+1(P2)
         JNZ    MEMCL3
         XPPC   P3
MEMCL3:  LDP    P
         LDI    0
         ST     0(P1)
         INCW   P
         JMP    MEMCLR

;  end of the program
RTEND:   ENTER
         LD     COL(P2)
         JZ     RTEND1
         CALL   CRLF
RTEND1:  JMPF   MONITOR

;----------------------------------------------------------------------
;  Errors : the offset of the message in MSGS, then the text
;----------------------------------------------------------------------
ERBRK:   LDI    MSGBK-MSGS
         JMP    RTERR
ERMATH:  LDI    MSGMA-MSGS
         JMP    RTERR
EROVF:   LDI    MSGOV-MSGS
         JMP    RTERR
ERSTR:   LDI    MSGSL-MSGS
         JMP    RTERR
ERVAL:   LDI    MSGVA-MSGS
         JMP    RTERR
ERSTK:   LDI    MSGST-MSGS
         JMP    RTERR
ERRET:   LDI    MSGRT-MSGS
RTERR:   ST     T2(P2)
         LDI    0                  ; the return stack is no longer needed
         ST     CSP(P2)
         ST     TOSTR(P2)
         LD     COL(P2)
         JZ     RTERR1
         CALL   CRLF
RTERR1:  CALL   PRMSG
         LD     LINENO(P2)
         OR     LINENO+1(P2)
         JZ     RTERR2
         LDI    MSGIN-MSGS
         ST     T2(P2)
         CALL   PRMSG
         MOVW   IA,LINENO
         CALL   ITOF
         CALL   PRNUM
RTERR2:  CALL   CRLF
         JMPF   MONITOR

;  print the text MSGS+T2, ended by 0
PRMSG:   ENTER
PRMSG1:  LDI    H(MSGS)
         XPAH   P1
         CCL
         LD     T2(P2)
         ADI    L(MSGS)
         XPAL   P1
         LD     0(P1)
         JZ     PRMSGE
         CALL   PUTC
         ILD    T2(P2)
         JMP    PRMSG1
PRMSGE:  LEAVE

         FIT    90
MSGS:    DB     0                  ; so that no offset is 0
MSGBK:   DB     "BREAK",0
MSGMA:   DB     "MATH ERROR",0
MSGOV:   DB     "OVERFLOW ERROR",0
MSGST:   DB     "MEMORY ERROR",0
MSGRT:   DB     "RETURN ERROR",0
MSGVA:   DB     "VALUE ERROR",0
MSGIN:   DB     " IN",0
MSGSL:   DB     "STRING TOO LONG",0
MSGRE:   DB     "REDO",0
MSGOD:   DB     "OUT OF DATA",0

;----------------------------------------------------------------------
;  GOSUB stack : 32 levels of 2 bytes, in the page of the return stack from $80
;----------------------------------------------------------------------
GSTK     = $80
         ROOM   60
;  push PIP
GPUSH:   LD     GSP(P2)
         XRI    64
         JZ     GPUSHE
         LDI    H(RSPAGE)
         XPAH   P1
         CCL
         LD     GSP(P2)
         ADI    GSTK
         XPAL   P1
         LD     PIP(P2)
         ST     0(P1)
         LD     PIP+1(P2)
         ST     1(P1)
         CCL
         LD     GSP(P2)
         ADI    2
         ST     GSP(P2)
         XPPC   P3
GPUSHE:  JMPF   ERSTK
;  RETURN : PIP = the address on the stack
GRET:    LD     GSP(P2)
         JZ     GRETE
         CCL
         ADI    -2
         ST     GSP(P2)
         XAE
         LDI    H(RSPAGE)
         XPAH   P1
         CCL
         LDE
         ADI    GSTK
         XPAL   P1
         LD     0(P1)
         ST     PIP(P2)
         LD     1(P1)
         ST     PIP+1(P2)
         XPPC   P3
GRETE:   JMPF   ERRET

;----------------------------------------------------------------------
;  Floating point moves and operations
;----------------------------------------------------------------------
         ROOM   200
;  A = the number at [TPA] (4 bytes, packed)
FLDA:    LDP    TPA
         LD     0(P1)
         ST     PNUM(P2)
         LD     1(P1)
         ST     PNUM+1(P2)
         LD     2(P1)
         ST     PNUM+2(P2)
         LD     3(P1)
         ST     PNUM+3(P2)
         JMPF   UNPACK
;  B = the number at [TPA] (A is lost)
FLDB:    ENTER
         CALL   FLDA
         CALL   ATOB
         LEAVE
;  the number at [TPA] = A, after an operation
FSTA:    ENTER
         LD     ERRFL(P2)
         JZ     FSTA1
         JMPF   ERMATH
FSTA1:   CALL   PACK
         LDP    TPA
         LD     PNUM(P2)
         ST     0(P1)
         LD     PNUM+1(P2)
         ST     1(P1)
         LD     PNUM+2(P2)
         ST     2(P1)
         LD     PNUM+3(P2)
         ST     3(P1)
         LEAVE

FSUB:    ENTER
         CALL   BNEG
         CALL   FADD
         LEAVE

FNEG:    LD     AD+1(P2)
         JZ     FNEGR              ; zero has no sign
         LD     ASIGN(P2)
         XRI    $80
         ST     ASIGN(P2)
FNEGR:   XPPC   P3

BNEG:    LD     BSIGN(P2)
         XRI    $80
         ST     BSIGN(P2)
         XPPC   P3

;  compare A with B : 1 lower, 2 equal, 4 greater
FCMP:    ENTER
         CALL   FSUB
         LD     ERRFL(P2)
         JZ     FCMP1
         JMPF   ERMATH
FCMP1:   LD     AD+1(P2)
         JZ     CMPEQ1
         LD     ASIGN(P2)
         JZ     CMPGT1
         LDI    1
         LEAVE
CMPEQ1:  LDI    2
         LEAVE
CMPGT1:  LDI    4
         LEAVE
;  the answers of the leaf routines below
CMPLT:   LDI    1
         XPPC   P3
CMPEQ:   LDI    2
         XPPC   P3
CMPGT:   LDI    4
         XPPC   P3

;----------------------------------------------------------------------
;  Blocks, strings and arrays. A string is its length, then characters.
;  PSRC and PDST are the addresses of the source and the destination.
;----------------------------------------------------------------------
         ROOM   300

;  copy the string [PSRC] to [PDST], or CNT bytes with BCOPY (0 = 256)
SCOPY:   LDP    PSRC
         LDI    SMAX
         SCL
         CAD    0(P1)              ; carry : the length is not above SMAX
         BCC    SCOPYE
         CCL
         LD     0(P1)
         ADI    1
         ST     CNT(P2)
BCOPY:   XPAL   P3                 ; P3 is the second pointer : the way back is kept
         ST     T0(P2)
         XPAH   P3
         ST     T1(P2)
         LDP    PSRC
         LD     PDST(P2)
         XPAL   P3
         LD     PDST+1(P2)
         XPAH   P3
BCOPY1:  LD     @1(P1)
         ST     @1(P3)
         DLD    CNT(P2)
         JNZ    BCOPY1
         LD     T0(P2)
         XPAL   P3
         LD     T1(P2)
         XPAH   P3
         XPPC   P3
SCOPYE:  JMPF   ERSTR

;  compare the string [PSRC] with the string [PDST]
SCMP:    LDP    PSRC
         LD     0(P1)
         ST     SLEN(P2)
         LDP    PDST
         LD     0(P1)
         ST     SLEN2(P2)
SCMPL:   LD     SLEN(P2)
         JZ     SCMPE1
         LD     SLEN2(P2)
         JZ     SCGT              ; the second one is shorter
         DLD    SLEN(P2)
         DLD    SLEN2(P2)
         INCW   PSRC
         INCW   PDST
         LDP    PDST
         LD     0(P1)
         XAE
         LDP    PSRC
         LD     0(P1)
         SCL
         CAE                       ; source - destination
         XAE
         BCC    SCLT
         LDE
         JNZ    SCGT
         JMP    SCMPL
SCMPE1:  LD     SLEN2(P2)
         JZ     SCEQ
         JMP    SCLT
SCLT:    LDI    1
         XPPC   P3
SCEQ:    LDI    2
         XPPC   P3
SCGT:    LDI    4
         XPPC   P3

;  append the string [PSRC] to the string [PDST]
SAPP:    LDP    PDST
         LD     0(P1)
         ST     SLEN(P2)           ; length before
         LDP    PSRC
         LD     0(P1)
         ST     SLEN2(P2)
         CCL
         ADD    SLEN(P2)
         ST     T2(P2)
         BCS    SAPPE              ; more than 255 characters
         LDI    SMAX
         SCL
         CAD    T2(P2)
         BCC    SAPPE
         LDP    PDST
         LD     T2(P2)
         ST     0(P1)              ; the new length
         LD     SLEN2(P2)
         JZ     SAPPR
         INCW   PSRC               ; the characters of the source
         SCL                       ; PDST = PDST + SLEN + 1
         LD     PDST(P2)
         ADD    SLEN(P2)
         ST     PDST(P2)
         LD     PDST+1(P2)
         ADI    0
         ST     PDST+1(P2)
         LD     SLEN2(P2)
         ST     CNT(P2)
         JMPF   BCOPY
SAPPR:   XPPC   P3
SAPPE:   JMPF   ERSTR

;  CNT = IB, 255 at most
SCOUNT:  LD     IB+1(P2)
         JP     SCNT0
         JMPF   ERVAL
SCNT0:   JZ     SCNT1
         LDI    255
         ST     CNT(P2)
         XPPC   P3
SCNT1:   LD     IB(P2)
         ST     CNT(P2)
         XPPC   P3


;  RIGHT$ : [PDST] = the last IB characters of [PSRC]
SRIGHT:  ENTER
         CALL   SCOUNT
         LDP    PSRC
         LD     0(P1)
         ST     SLEN2(P2)
         LDI    1
         ST     MX(P2)             ; start
         SCL
         LD     CNT(P2)
         CAD    SLEN2(P2)
         BCS    SRIGHT1            ; CNT >= length : all of it
         SCL
         LD     SLEN2(P2)
         CAD    CNT(P2)
         CCL
         ADI    1
         ST     MX(P2)             ; length - CNT + 1
SRIGHT1: CALL   SSUB3A
         LEAVE

;  MID$ : [PDST] = IB characters of [PSRC] from the position IA (1...)
SSUB:    ENTER
         CALL   SCOUNT
         LD     IA+1(P2)
         JP     SSUBA
         JMPF   ERVAL
SSUBA:   OR     IA(P2)
         JNZ    SSUBB
         JMPF   ERVAL
SSUBB:   LDP    PSRC
         LD     0(P1)
         ST     SLEN2(P2)
         LD     IA(P2)
         ST     MX(P2)
         LD     IA+1(P2)
         JNZ    SSUBN              ; past 255 : nothing
         CALL   SSUB3A
         LEAVE
SSUBN:   CALL   SSUB0A
         LEAVE

;  MX = first character, SLEN2 = length of [PSRC], CNT = how many
SSUB3A:  SCL
         LD     SLEN2(P2)
         CAD    MX(P2)
         BCS    SSUB1
SSUB0A:  LDI    0
         ST     CNT(P2)
         LDI    1
         ST     MX(P2)
         JMP    SSUB2
SSUB1:   SCL
         LD     SLEN2(P2)          ; characters available
         CAD    MX(P2)
         CCL
         ADI    1
         ST     T2(P2)
         SCL
         CAD    CNT(P2)
         BCS    SSUB2              ; enough : CNT stays
         LD     T2(P2)
         ST     CNT(P2)
SSUB2:   LDP    PDST
         LD     CNT(P2)
         ST     0(P1)
         JZ     SSUBR
         CCL                       ; PSRC = PSRC + start
         LD     PSRC(P2)
         ADD    MX(P2)
         ST     PSRC(P2)
         LD     PSRC+1(P2)
         ADI    0
         ST     PSRC+1(P2)
         INCW   PDST
         JMPF   BCOPY
SSUBR:   XPPC   P3

;  IA = length of [PSRC]
SLENF:   LDP    PSRC
         LD     0(P1)
SBYTE:   ST     IA(P2)
         LDI    0
         ST     IA+1(P2)
         XPPC   P3
;  IA = code of the first character of [PSRC]
SASC:    LDP    PSRC
         LD     0(P1)
         JZ     SASCE
         LD     1(P1)
         JMP    SBYTE
SASCE:   JMPF   ERVAL

;  [PDST] = the character of code IA
SCHR:    LD     IA+1(P2)
         JNZ    SCHRE
         LDP    PDST
         LD     IA(P2)
         ST     1(P1)
         LDI    1
         ST     0(P1)
         XPPC   P3
SCHRE:   JMPF   ERVAL

;  [PDST] = the number A as PRINT writes it, without the blank
SSTR:    ENTER
         LD     ERRFL(P2)
         JZ     SSTR1
         JMPF   ERMATH
SSTR1:   MOVW   SDST,PDST
         MOVW   SWP,PDST
         INCW   SWP
         LDI    0
         ST     SLEN(P2)
         LDI    1
         ST     TOSTR(P2)
         CALL   PRNUM
         LDI    0
         ST     TOSTR(P2)
         LDP    SDST
         LD     SLEN(P2)
         ST     0(P1)
         LEAVE

;  EA = the address of the element IA (and IB) of the array described
;  at [TPA] : base (2), n1 (2), n2 (2, 0 = one subscript), log2 of the size
ARRADR:  LDP    TPA
         LD     0(P1)
         ST     ADESC(P2)
         LD     1(P1)
         ST     ADESC+1(P2)
         LD     2(P1)
         ST     ADESC+2(P2)
         LD     3(P1)
         ST     ADESC+3(P2)
         LD     4(P1)
         ST     ADESC+4(P2)
         LD     5(P1)
         ST     ADESC+5(P2)
         LD     6(P1)
         ST     ADESC+6(P2)
         SCL                       ; 0 <= IA < n1
         LD     IA(P2)
         CAD    ADESC+2(P2)
         LD     IA+1(P2)
         CAD    ADESC+3(P2)
         BCC    ARR1
ARRE:    JMPF   ERVAL
ARR1:    MOVW   EA,IA
         LD     ADESC+4(P2)
         OR     ADESC+5(P2)
         JZ     ARRSC              ; one subscript
         SCL                       ; 0 <= IB < n2
         LD     IB(P2)
         CAD    ADESC+4(P2)
         LD     IB+1(P2)
         CAD    ADESC+5(P2)
         BCS    ARRE
         CLRW   EA                 ; offset = IA * n2 + IB
         LDI    16
         ST     MCNT(P2)
ARRM:    SHLW   EA
         SHLW   IA
         BCC    ARRN
         ADDV   EA,ADESC+4
ARRN:    DLD    MCNT(P2)
         JNZ    ARRM
         ADDV   EA,IB
ARRSC:   LD     ADESC+6(P2)        ; offset in bytes
         ST     MCNT(P2)
         JZ     ARRB
ARRSH:   SHLW   EA
         DLD    MCNT(P2)
         JNZ    ARRSH
ARRB:    ADDV   EA,ADESC           ; + base
         XPPC   P3

;----------------------------------------------------------------------
;  Integers
;----------------------------------------------------------------------
         ROOM   400
;  compare IA with IB, signed : 1 lower, 2 equal, 4 greater
ICMP:    LD     IA+1(P2)
         XOR    IB+1(P2)
         JP     ICSAME
         LD     IA+1(P2)           ; not the same sign : the negative one is lower
         JP     ICGT
         JMP    ICLT
ICSAME:  SCL
         LD     IA+1(P2)
         CAD    IB+1(P2)
         XAE
         BCC    ICLT
         LDE
         JNZ    ICGT
         SCL
         LD     IA(P2)
         CAD    IB(P2)
         XAE
         BCC    ICLT
         LDE
         JNZ    ICGT
         LDI    2
         XPPC   P3
ICLT:    LDI    1
         XPPC   P3
ICGT:    LDI    4
         XPPC   P3

;  IA = IA + IB, error if the result does not fit
IADD:    ADDV   IA,IB
         BVS    IOVF
         XPPC   P3
;  IA = IA - IB
ISUB:    SUBV   IA,IB
         BVS    IOVF
         XPPC   P3
IOVF:    LD     WRAP(P2)           ; the result is wrapped
         JNZ    IOVFR
         JMPF   EROVF
IOVFR:   XPPC   P3

;  IA = -IA
INEG:    MOVW   IB,IA
         CLRW   IA
         JMP    ISUB

;  IA = ABS(IA)
IABS:    LD     IA+1(P2)
         JP     IABSR
         JMP    INEG
IABSR:   XPPC   P3
;  IA = SGN(IA)
ISGN:    LD     IA+1(P2)
         JP     ISGNP
         LDI    $FF
         ST     IA(P2)
         ST     IA+1(P2)
         XPPC   P3
ISGNP:   OR     IA(P2)
         JZ     ISGNR
         LDI    0
         ST     IA+1(P2)
         LDI    1
         ST     IA(P2)
ISGNR:   XPPC   P3

;  MA = -MA
NEGMA:   SCL
         LDI    0
         CAD    MA(P2)
         ST     MA(P2)
         LDI    0
         CAD    MA+1(P2)
         ST     MA+1(P2)
         XPPC   P3

;  IA = IA * IB : shift and add on the absolute values
         ROOM   300
IMUL:    ENTER
         LD     IA+1(P2)
         XOR    IB+1(P2)
         ST     SIGN(P2)
         MOVW   MA,IA
         LD     MA+1(P2)
         JP     IMUL1
         CALL   NEGMA
IMUL1:   MOVW   MB,MA              ; MB = MA, MA = |IB|
         MOVW   MA,IB
         LD     MA+1(P2)
         JP     IMUL2
         CALL   NEGMA
IMUL2:   CLRW   RW
         LDI    16
         ST     MCNT(P2)
IMULL:   SHLW   RW                 ; result = result * 2
         BCC    IMOK1
         LD     WRAP(P2)           ; wrap : the carry is dropped
         JNZ    IMOK1
         JMPF   EROVF
IMOK1:   SHLW   MB                 ; MB = MB * 2, the bit taken out
         BCC    IMULN              ; bit 0 : nothing to add
         ADDV   RW,MA
         BCC    IMULN
         LD     WRAP(P2)
         JNZ    IMULN
         JMPF   EROVF
IMULN:   DLD    MCNT(P2)
         JNZ    IMULL
         LD     RH(P2)
         JP     IMUL3              ; below 32768 : it fits
         LD     WRAP(P2)           ; wrap : any value is fine
         JNZ    IMUL3
         LD     SIGN(P2)           ; -32768 is the only other value
         JP     IMOVF
         LD     RH(P2)
         XRI    $80
         JNZ    IMOVF
         LD     RL(P2)
         JNZ    IMOVF
IMUL3:   MOVW   IA,RW
         LD     SIGN(P2)
         JP     IMUL4
         MOVW   MA,IA
         CALL   NEGMA
         MOVW   IA,MA
IMUL4:   LEAVE
IMOVF:   JMPF   EROVF

;----------------------------------------------------------------------
;  Records A and B : one sign byte, one exponent byte, 9 digits (11 bytes)
;----------------------------------------------------------------------
         ROOM   120
ACLR:    PTR    ASIGN
         LDI    11
         ST     T3(P2)
ACLR1:   LDI    0
         ST     @1(P1)
         DLD    T3(P2)
         JNZ    ACLR1
         XPPC   P3

ATOB:    PTR    ASIGN
         LDI    11
         ST     T3(P2)
ATOB1:   LD     @1(P1)
         ST     10(P1)
         DLD    T3(P2)
         JNZ    ATOB1
         XPPC   P3

BTOA:    PTR    ASIGN
         LDI    11
         ST     T3(P2)
BTOA1:   LD     11(P1)
         ST     @1(P1)
         DLD    T3(P2)
         JNZ    BTOA1
         XPPC   P3
SWAPAB:  PTR    ASIGN
         LDI    11
         ST     T3(P2)
SWAP1:   LD     @1(P1)
         XAE
         LD     10(P1)
         ST     -1(P1)
         LDE
         ST     10(P1)
         DLD    T3(P2)
         JNZ    SWAP1
         XPPC   P3

;----------------------------------------------------------------------
;  Conversions between the integers and the floating point numbers
;----------------------------------------------------------------------
         FIT    10
ITP:     DW     10000,1000,100,10,1
         ROOM   300
;  A = IA
ITOF:    ENTER
         CALL   ACLR
         MOVW   MA,IA
         LDI    0
         ST     SIGN(P2)
         LD     MA+1(P2)
         JP     ITOF1
         LDI    $80
         ST     SIGN(P2)
         CALL   NEGMA
ITOF1:   LDI    0
         ST     MX(P2)
ITDIG:   LDI    0                  ; the next digit of MA : the power of ten X
         ST     T3(P2)
         LDI    H(ITP)
         XPAH   P1
         CCL
         LD     MX(P2)
         ADD    MX(P2)
         ADI    L(ITP)
         XPAL   P1
ITS:     SCL
         LD     MA(P2)
         CAD    0(P1)
         ST     T0(P2)
         LD     MA+1(P2)
         CAD    1(P1)
         ST     T1(P2)
         BCC    ITN                ; MA < power
         LD     T1(P2)
         ST     MA+1(P2)
         LD     T0(P2)
         ST     MA(P2)
         ILD    T3(P2)
         JMP    ITS
ITN:     IDX    AD+1
         LD     T3(P2)
         ST     0(P1)
         ILD    MX(P2)
         XRI    5
         JNZ    ITDIG
         LDI    68                 ; the first digit is 10000
         ST     AEXP(P2)
         LD     SIGN(P2)
         ST     ASIGN(P2)
         CALL   NORM
         LEAVE

;  IA = the integer part of A (toward zero, as INT)
FTRUNC:  LD     AEXP(P2)
         SCL
         CAI    64
         BCC    FTR0
         LD     AEXP(P2)
         SCL
         CAI    69
         BCS    FTRF
         LD     AEXP(P2)
         SCL
         CAI    62                 ; first digit to drop
         ST     MX(P2)
FTRL:    IDX    AD
         LDI    0
         ST     0(P1)
         ILD    MX(P2)
         XRI    9
         JNZ    FTRL
FTRF:    JMPF   FTOI
FTR0:    CLRW   IA
         XPPC   P3

;  IA = A rounded to the nearest integer (a half goes away from zero)
FTOI:    ENTER
         LD     ERRFL(P2)
         JZ     FTOI0
         JMPF   ERMATH
FTOI0:   CLRW   MA
         LD     AEXP(P2)
         SCL
         CAI    63
         BCS    FTOI1
         CLRW   IA                 ; below 0.1 : 0
         LEAVE
FTOI1:   LD     AEXP(P2)
         SCL
         CAI    69
         BCC    FTOI2
FTOVF:   JMPF   EROVF              ; 100000 and more
FTOI2:         LD     AEXP(P2)
         SCL
         CAI    63                 ; number of digits before the point
         ST     NDIG(P2)
         LDI    1
         ST     MX(P2)
FTOID:   LD     NDIG(P2)
         JZ     FTOIR
         DLD    NDIG(P2)
         SHLW   MA                 ; magnitude = magnitude * 10 + digit
         BCS    FTOVF2
         MOVW   TW,MA              ; x2
         SHLW   MA
         BCS    FTOVF2
         SHLW   MA
         BCS    FTOVF2              ; x8
         ADDV   MA,TW
         BCS    FTOVF2              ; x10
         IDX    AD
         CCL
         LD     MA(P2)
         ADD    0(P1)
         ST     MA(P2)
         BCC    FTOIN
         ILD    MA+1(P2)
         JZ     FTOVF2
FTOIN:   ILD    MX(P2)
         JMP    FTOID
FTOVF2:  JMPF   EROVF
FTOIR:   IDX    AD                 ; first digit after the point
         LD     0(P1)
         SCL
         CAI    5
         BCC    FTOI4
         INCW   MA
         LD     MA+1(P2)
         JNZ    FTOI4
         LD     MA(P2)
         JZ     FTOVF2
FTOI4:   LD     MA+1(P2)
         JP     FTOI5
         XRI    $80                ; 32768 only if negative
         JNZ    FTOVF2
         LD     MA(P2)
         JNZ    FTOVF2
         LD     ASIGN(P2)
         JZ     FTOVF2
FTOI5:   LD     ASIGN(P2)
         JZ     FTOI6
         CALL   NEGMA
FTOI6:   MOVW   IA,MA
         LEAVE

;----------------------------------------------------------------------
;  A digits : one place right (divide by 10), left (multiply by 10)
;----------------------------------------------------------------------
         ROOM   400
SHRA:    PTR    AD+8
         LDI    8
         ST     T3(P2)
SHRA1:   LD     @-1(P1)
         ST     1(P1)
         DLD    T3(P2)
         JNZ    SHRA1
         LDI    0
         ST     0(P1)
         XPPC   P3

SHRB:    PTR    BD+8
         LDI    8
         ST     T3(P2)
SHRB1:   LD     @-1(P1)
         ST     1(P1)
         DLD    T3(P2)
         JNZ    SHRB1
         LDI    0
         ST     0(P1)
         XPPC   P3

SHLA:    PTR    AD
         LDI    8
         ST     T3(P2)
SHLA1:   LD     1(P1)
         ST     @1(P1)
         DLD    T3(P2)
         JNZ    SHLA1
         LDI    0
         ST     0(P1)
         XPPC   P3

;----------------------------------------------------------------------
;  NORM : normalise A, round to 6 digits, check the exponent
;----------------------------------------------------------------------
NORM:    ENTER
         LD     AD(P2)
         JZ     NOZERO
         CALL   SHRA
         ILD    AEXP(P2)
         CALL   ROUND
         LEAVE
NOZERO:  PTR    AD                 ; is the mantissa null ?
         LDI    9
         ST     T3(P2)
NZLOOP:  LD     @1(P1)
         JNZ    NOLEFT
         DLD    T3(P2)
         JNZ    NZLOOP
         CALL   ACLR               ; A = 0
         LEAVE
NOLEFT:  LD     AD+1(P2)
         JNZ    NOLEFT2
         CALL   SHLA
         DLD    AEXP(P2)
         JMP    NOLEFT
NOLEFT2: CALL   ROUND
         LEAVE

ROUND:   ENTER
         LD     AD+7(P2)
         SCL
         CAI    5
         BCC    CHKEXP
         PTR    AD+7               ; add 1 to the last digit
RNDLP:   LD     @-1(P1)
         CCL
         ADI    1
         XAE
         LDE
         SCL
         CAI    10
         JP     RNDZ               ; 10 : this digit is 0, the carry goes on
         LDE
         ST     0(P1)
         JMP    RNDEND
RNDZ:    LDI    0
         ST     0(P1)
         JMP    RNDLP              ; D0 is 0, the carry stops there
RNDEND:  LD     AD(P2)
         JZ     CHKEXP
         CALL   SHRA               ; 9.99999 -> 10.0000
         ILD    AEXP(P2)
CHKEXP:  LDI    0
         ST     AD+7(P2)
         ST     AD+8(P2)
;        0..127 : good, 128..191 : overflow, 192..255 : underflow
         SCL
         LD     AEXP(P2)
         CAI    128
         BCC    CHKOK
         SCL
         LD     AEXP(P2)
         CAI    192
         BCS    CHKUND
         LDI    1
         ST     ERRFL(P2)
CHKUND:  CALL   ACLR
CHKOK:   LEAVE

;----------------------------------------------------------------------
;  FADD : A = A + B
;----------------------------------------------------------------------
         ROOM   420
FADD:    ENTER
         LD     BD+1(P2)
         JNZ    FADD1
         LEAVE                     ; B = 0
FADD1:   LD     AD+1(P2)
         JNZ    FADD2
         CALL   BTOA               ; A = 0
         LEAVE
;        put the biggest magnitude in A
FADD2:   SCL
         LD     AEXP(P2)
         CAD    BEXP(P2)
         JZ     FADDEQ
         BCS    ALIGN
         JMP    DOSWAP
FADDEQ:  PTR    AD+1
         LDI    6
         ST     T3(P2)
CMPLP:   LD     @1(P1)
         SCL
         CAD    10(P1)
         JNZ    CMPNE
         DLD    T3(P2)
         JNZ    CMPLP
         JMP    ALIGN
CMPNE:   BCS    ALIGN
DOSWAP:  CALL   SWAPAB
ALIGN:   LDI    0                  ; a non zero digit was lost
         ST     STICKY(P2)
         SCL
         LD     AEXP(P2)
         CAD    BEXP(P2)
         ST     COUNT(P2)
         SCL
         CAI    9
         BCC    ALLOOP
         LEAVE                     ; B is too small to matter
ALLOOP:  LD     COUNT(P2)
         JZ     ALDONE
         DLD    COUNT(P2)
         LD     BD+8(P2)           ; digit about to be lost
         JZ     ALSHFT
         LDI    1
         ST     STICKY(P2)
ALSHFT:  CALL   SHRB
         JMP    ALLOOP
ALDONE:  LD     ASIGN(P2)
         XOR    BSIGN(P2)
         JNZ    DOSUB
         PTR    AD+9               ; digit index, from D8 to D0
         LDI    9
         ST     T3(P2)
         CCL                       ; the carry flag carries from digit to digit
ADDLP:   LD     @-1(P1)
         ADD    11(P1)
         XAE
         LDE
         SCL
         CAI    10
         JP     ADDPUT             ; 10 and more : AC = sum - 10, carry = 1
         LDE                       ; sum below 10 : carry = 0
ADDPUT:  ST     0(P1)
         DLD    T3(P2)
         JNZ    ADDLP
         CALL   NORM
         LEAVE
DOSUB:   PTR    AD+9
         LDI    9
         ST     T3(P2)
         CCL                       ; if a digit was lost the true value is lower
         LD     STICKY(P2)
         JNZ    SUBLP
         SCL
SUBLP:   LD     @-1(P1)
         CAD    11(P1)
         XAE
         CSA
         ANI    $80
         JNZ    SUBOK              ; carry : no borrow
         LDE                       ; the result was negative
         CCL
         ADI    10
         ST     0(P1)
         CCL
         JMP    SUBNX
SUBOK:   LDE
         ST     0(P1)
SUBNX:   DLD    T3(P2)
         JNZ    SUBLP
         CALL   NORM
         LEAVE

;----------------------------------------------------------------------
;  FMUL : A = A * B
;----------------------------------------------------------------------
         ROOM   300
FMUL:    ENTER
         LD     AD+1(P2)
         JZ     FMUL0
         LD     BD+1(P2)
         JNZ    FMUL1
FMUL0:   CALL   ACLR
         LEAVE
FMUL1:   LD     ASIGN(P2)
         XOR    BSIGN(P2)
         ST     ASIGN(P2)
         CCL
         LD     AEXP(P2)
         ADD    BEXP(P2)
         SCL
         CAI    64
         ST     AEXP(P2)
         PTR    PD
         LDI    14
         ST     T3(P2)
MCLR:    LDI    0
         ST     @1(P1)
         DLD    T3(P2)
         JNZ    MCLR
         LDI    6                  ; multiplier digit, from D6 to D1
         ST     MX(P2)
MDIGIT:  PTR    PD+12              ; product = product / 10
         LDI    12
         ST     T3(P2)
MSHIFT:  LD     @-1(P1)
         ST     1(P1)
         DLD    T3(P2)
         JNZ    MSHIFT
         LDI    0
         ST     0(P1)
         IDX    BD
         LD     0(P1)
         ST     COUNT(P2)
MREP:    LD     COUNT(P2)          ; add A, COUNT times
         JZ     MNEXT
         DLD    COUNT(P2)
         PTR    PD+7
         LDI    7
         ST     T3(P2)
         CCL
MADD:    LD     @-1(P1)
         ADD    AD-PD(P1)
         XAE
         LDE
         SCL
         CAI    10
         JP     MPUT
         LDE
MPUT:    ST     0(P1)
         DLD    T3(P2)
         JNZ    MADD
         JMP    MREP
MNEXT:   DLD    MX(P2)
         JNZ    MDIGIT
         CALL   PTOA
         LEAVE
PTOA:    ENTER
         PTR    PD
         LDI    9
         ST     T3(P2)
PTOA1:   LD     @1(P1)
         ST     AD-PD-1(P1)
         DLD    T3(P2)
         JNZ    PTOA1
         CALL   NORM
         LEAVE

;----------------------------------------------------------------------
;  FDIV : A = A / B     (A holds the remainder, PD the quotient)
;----------------------------------------------------------------------
         ROOM   300
FDIV:    ENTER
         LD     BD+1(P2)
         JNZ    DVOK
         LDI    1                  ; division by zero
         ST     ERRFL(P2)
         CALL   ACLR
         LEAVE
DVOK:    LD     AD+1(P2)
         JNZ    DVOK1
         LEAVE                     ; 0 / x = 0
DVOK1:   LD     ASIGN(P2)
         XOR    BSIGN(P2)
         ST     ASIGN(P2)
         SCL
         LD     AEXP(P2)
         CAD    BEXP(P2)
         CCL
         ADI    64
         ST     AEXP(P2)
         LDI    0
         ST     PD(P2)
         LDI    1                  ; quotient digit, from 1 to 8
         ST     MX(P2)
DVDIG:   LDI    0
         ST     COUNT(P2)
DVCMP:   PTR    AD                 ; remainder >= B ?
         LDI    7
         ST     T3(P2)
DVCLP:   LD     @1(P1)
         SCL
         CAD    10(P1)
         JNZ    DVNE
         DLD    T3(P2)
         JNZ    DVCLP
         JMP    DVSUB
DVNE:    BCC    DVSTOP
DVSUB:   PTR    AD+7               ; remainder = remainder - B
         LDI    7
         ST     T3(P2)
         SCL
DVSLP:   LD     @-1(P1)
         CAD    11(P1)
         XAE
         CSA
         ANI    $80
         JNZ    DVSOK
         LDE
         CCL
         ADI    10
         ST     0(P1)
         CCL
         JMP    DVSNX
DVSOK:   LDE
         ST     0(P1)
DVSNX:   DLD    T3(P2)
         JNZ    DVSLP
         ILD    COUNT(P2)
         JMP    DVCMP
DVSTOP:  IDX    PD
         LD     COUNT(P2)
         ST     0(P1)
         CALL   SHLA
         ILD    MX(P2)
         XRI    9
         JNZ    DVDIG
         CALL   PTOA
         LEAVE

;----------------------------------------------------------------------
;  PACK : A -> PNUM          UNPACK : PNUM -> A
;----------------------------------------------------------------------
         ROOM   160
PACK:    LD     AEXP(P2)
         OR     ASIGN(P2)
         ST     PNUM(P2)
         LD     AD+1(P2)
         RR
         RR
         RR
         RR
         OR     AD+2(P2)
         ST     PNUM+1(P2)
         LD     AD+3(P2)
         RR
         RR
         RR
         RR
         OR     AD+4(P2)
         ST     PNUM+2(P2)
         LD     AD+5(P2)
         RR
         RR
         RR
         RR
         OR     AD+6(P2)
         ST     PNUM+3(P2)
         XPPC   P3

UNPACK:  ENTER
         CALL   ACLR
         LD     PNUM(P2)
         ANI    $80
         ST     ASIGN(P2)
         LD     PNUM(P2)
         ANI    $7F
         ST     AEXP(P2)
         LD     PNUM+1(P2)
         ST     T0(P2)
         RR
         RR
         RR
         RR
         ANI    $0F
         ST     AD+1(P2)
         LD     T0(P2)
         ANI    $0F
         ST     AD+2(P2)
         LD     PNUM+2(P2)
         ST     T0(P2)
         RR
         RR
         RR
         RR
         ANI    $0F
         ST     AD+3(P2)
         LD     T0(P2)
         ANI    $0F
         ST     AD+4(P2)
         LD     PNUM+3(P2)
         ST     T0(P2)
         RR
         RR
         RR
         RR
         ANI    $0F
         ST     AD+5(P2)
         LD     T0(P2)
         ANI    $0F
         ST     AD+6(P2)
         LEAVE

;----------------------------------------------------------------------
;  PRINT
;----------------------------------------------------------------------
         ROOM   300
;  A, followed by a space
PRFLT:   ENTER
         LD     ERRFL(P2)
         JZ     PRFLT1
         JMPF   ERMATH
PRFLT1:  CALL   PRNUM
         LDI    SPACE
         CALL   PUTC
         LEAVE
;  the string at [TPA] (length, characters)
PRSTR:   ENTER
         LDP    TPA
         LD     0(P1)
         ST     PCNT(P2)
         JZ     PRSR
PRSL:    INCW   TPA
         LDP    TPA
         LD     0(P1)
         CALL   PUTC
         DLD    PCNT(P2)
         JNZ    PRSL
PRSR:    LEAVE
;  TAB : blanks up to the column IA (127 at most)
PRCOL:   ENTER
         LD     IA+1(P2)
         JP     PRC1
         JMPF   ERVAL
PRC1:    JNZ    PRCMAX
         SCL
         LD     IA(P2)
         CAI    128
         BCC    PRCL1
PRCMAX:  LDI    127
         ST     IA(P2)
PRCL1:   SCL
         LD     COL(P2)
         CAD    IA(P2)
         BCS    PRCR
         LDI    SPACE
         CALL   PUTC
         JMP    PRCL1
PRCR:    LEAVE

;  next column multiple of 13
PRTAB:   ENTER
PRTAB1:  LDI    SPACE
         CALL   PUTC
         LD     COL(P2)
         ST     T0(P2)
PRZONE:  SCL
         LD     T0(P2)
         CAI    13
         ST     T2(P2)
         BCC    PRZEND
         LD     T2(P2)
         ST     T0(P2)
         JMP    PRZONE
PRZEND:  LD     T0(P2)
         JNZ    PRTAB1
         LEAVE

;  print the character E and count the column, or add it to a string (STR$)
PUTC:    ENTER
         LDE
         ST     CHSAV(P2)
         LD     TOSTR(P2)
         JZ     PCCON
         LD     CHSAV(P2)
         XRI    SPACE
         JZ     PCRET
         LDP    SWP
         LD     CHSAV(P2)
         ST     0(P1)
         INCW   SWP
         ILD    SLEN(P2)
PCRET:   LD     CHSAV(P2)
         LEAVE
PCCON:   LD     CHSAV(P2)
         XRI    CR
         JZ     PCCR
         ILD    COL(P2)
         JMP    PCPUT
PCCR:    LDI    0
         ST     COL(P2)
PCPUT:   LD     CHSAV(P2)
         CALL   COUT
         LD     CHSAV(P2)
         XRI    CR
         JNZ    PCEND
         LDI    LF                 ; the terminal wants the line feed too
         CALL   COUT
PCEND:   LD     CHSAV(P2)
         LEAVE

CRLF:    LDI    CR
         XAE
         JMPF   PUTC

;----------------------------------------------------------------------
;  PRNUM : print A
;     0.1 <= |A| < 1E6 : plain, else d.dddddE+nn
;----------------------------------------------------------------------
         ROOM   420
PRNUM:   ENTER
         LD     AD+1(P2)
         JNZ    PRNZ
         LDI    SPACE
         CALL   PUTC
         LDI    '0'
         CALL   PUTC
         LEAVE
PRNZ:    LD     ASIGN(P2)
         JZ     PRBLANK
         LDI    '-'
         CALL   PUTC
         JMP    PRPOS
PRBLANK: LDI    SPACE
         CALL   PUTC
PRPOS:   LDI    6                  ; last non zero digit
         ST     MX(P2)
PRLAST:  IDX    AD
         LD     0(P1)
         JNZ    PRSEL
         DLD    MX(P2)
         JMP    PRLAST
PRSCJ:   JMPF   PRSCI
PRSEL:   LD     MX(P2)
         ST     PLAST(P2)
         SCL
         LD     AEXP(P2)
         CAI    63
         BCC    PRSCJ
         SCL
         LD     AEXP(P2)
         CAI    70
         BCS    PRSCJ
         LD     AEXP(P2)
         XRI    63
         JNZ    PRINT
         LDI    '0'                ; 0.ddd
         CALL   PUTC
         LDI    '.'
         CALL   PUTC
         LDI    1
         ST     PIDX(P2)
PRFRAC:  CALL   PRDIG
         SCL
         LD     PLAST(P2)
         CAD    PIDX(P2)
         BCS    PRFRAC
         LEAVE
PRINT:   SCL
         LD     AEXP(P2)
         CAI    63                 ; number of integer digits
         ST     PINT(P2)
         LDI    1
         ST     PIDX(P2)
PRILP:   CALL   PRDIG
         DLD    PINT(P2)
         JNZ    PRILP
         SCL                       ; something after the point ?
         LD     PLAST(P2)
         CAD    PIDX(P2)
         BCC    PRNR
         LDI    '.'
         CALL   PUTC
PRDEC:   CALL   PRDIG
         SCL
         LD     PLAST(P2)
         CAD    PIDX(P2)
         BCS    PRDEC
PRNR:    LEAVE

PRSCI:   LDI    1
         ST     PIDX(P2)
         CALL   PRDIG
         LD     PLAST(P2)
         XRI    1
         JZ     PRE
         LDI    '.'
         CALL   PUTC
         LDI    2
         ST     PIDX(P2)
PRSLP:   CALL   PRDIG
         SCL
         LD     PLAST(P2)
         CAD    PIDX(P2)
         BCS    PRSLP
PRE:     LDI    'E'
         CALL   PUTC
         SCL
         LD     AEXP(P2)
         CAI    64
         ST     PRTMP(P2)
         BCC    PRENEG
         LDI    '+'
         JMP    PRESGN
PRENEG:  SCL
         LDI    64
         CAD    AEXP(P2)
         ST     PRTMP(P2)
         LDI    '-'
PRESGN:  CALL   PUTC
         LD     PRTMP(P2)          ; two digits
         ST     T0(P2)
         LDI    '0'
         ST     T1(P2)
PRTENS:  SCL
         LD     T0(P2)
         CAI    10
         ST     T2(P2)
         BCC    PRUNIT
         LD     T2(P2)
         ST     T0(P2)
         ILD    T1(P2)
         JMP    PRTENS
PRUNIT:  LD     T0(P2)
         ST     PRTMP(P2)          ; PUTC uses T0
         LD     T1(P2)
         CALL   PUTC
         CCL
         LD     PRTMP(P2)
         ADI    '0'
         CALL   PUTC
         LEAVE

;  print the digit of index PIDX, then PIDX + 1
PRDIG:   ENTER
         LDI    H(DPAGE)
         XPAH   P1
         CCL
         LD     PIDX(P2)
         ADI    L(0x80+AD)
         XPAL   P1
         CCL
         LD     0(P1)
         ADI    '0'
         ST     T0(P2)
         ILD    PIDX(P2)
         LD     T0(P2)
         CALL   PUTC
         LEAVE
;<CORE
;>INPUT
;----------------------------------------------------------------------
;  INPUT : values are separated by commas, "? " asks for a new line.
;  The last string of a statement takes the rest of the line.
;----------------------------------------------------------------------
         ROOM   300
INPBEG:  LDI    0                  ; nothing typed yet
         ST     IHAVE(P2)
         XPPC   P3

;  TP = TP + 1
INCTP:   INCW   TP
         XPPC   P3
;  AC = the character at TP (zero at the end of the text)
TPCH:    LDP    TP
         LD     0(P1)
         XPPC   P3

;  read a line if needed, TP = the start of the next value
INPFLD:  ENTER
         LD     IHAVE(P2)
         JNZ    INPF1
         LDI    '?'
         CALL   PUTC
         LDI    SPACE
         CALL   PUTC
         CALL   GETLINE
         SETW   IPOS,INBUF
INPF1:   MOVW   TP,IPOS
INPF2:   CALL   TPCH
         XRI    SPACE
         JNZ    INPF3
         CALL   INCTP
         JMP    INPF2
INPF3:   LEAVE

;  TP = end of a value : remember whether another one follows
INEXT:   ENTER
         CALL   TPCH
         XRI    ','
         JNZ    INEXT0
         CALL   INCTP
         MOVW   IPOS,TP
         LDI    1
         ST     IHAVE(P2)
         LEAVE
INEXT0:  LDI    0
         ST     IHAVE(P2)
         LEAVE

;  string to [PDST] ; MASK = 1 when other variables follow
INPSTR:  ENTER
         LD     MASK(P2)
         ST     IMORE(P2)
         CALL   INPFLD
         MOVW   SDST,PDST
         LDI    0
         ST     CNT(P2)
         CALL   TPCH
         XRI    '"'
         JZ     IQUOT
ISRAW:   CALL   TPCH
         ST     T3(P2)
         JZF    ISDONE
         XRI    ','
         JNZ    ISPUT
         LD     IMORE(P2)
         JNZF   ISDONE
ISPUT:   LD     T3(P2)
         CALL   ISADD
         JMP    ISRAW
IQUOT:   CALL   INCTP
IQL:     CALL   TPCH
         ST     T3(P2)
         JZF    ISDONE
         XRI    '"'
         JZ     IQEND
         LD     T3(P2)
         CALL   ISADD
         JMP    IQL
IQEND:   CALL   INCTP              ; drop what follows the quote
IQE2:    CALL   TPCH
         JZF    ISDONE
         XRI    ','
         JZF    ISDONE
         CALL   INCTP
         JMP    IQE2
ISDONE:  LDP    SDST
         LD     CNT(P2)
         ST     0(P1)
         CALL   INEXT
         LEAVE
;  add the character E to the string and move TP
ISADD:   ENTER
         LDE
         ST     T2(P2)
         LD     CNT(P2)
         XRI    SMAX
         JZ     ISADD2             ; string full : the character is dropped
         ILD    CNT(P2)            ; the buffer is aligned : no carry
         CCL
         ADD    SDST(P2)
         XPAL   P1
         LD     SDST+1(P2)
         XPAH   P1
         LD     T2(P2)
         ST     0(P1)
ISADD2:  CALL   INCTP
         LEAVE

;  number to A ; MASK = 1 when other variables follow
INPNUM:  ENTER
         LD     MASK(P2)
         ST     IMORE(P2)
INPN1:   CALL   INPFLD
         CALL   PARSE
         CALL   PEEKC               ; what follows the number
         JZ     INPOK
         XRI    ','
         JNZ    INPBAD
INPOK:   LD     ERRFL(P2)
         JNZ    INPBAD
         CALL   INEXT
         LEAVE
INPBAD:  LDI    0
         ST     ERRFL(P2)
         ST     IHAVE(P2)
         LDI    MSGRE-MSGS
         ST     T2(P2)
         CALL   PRMSG
         CALL   CRLF
         JMP    INPN1

;  VAL : A = the number at the start of the string [PSRC], else 0
SVAL:    ENTER
         LDP    PSRC
         LD     0(P1)
         ST     SLEN2(P2)
         ANI    $80
         JZ     SVAL0
         LDI    127
         ST     SLEN2(P2)
SVAL0:   MOVW   SPTR,PSRC
         SETW   SWP,INBUF
         LD     SLEN2(P2)
         JZ     SVALE
SVALC:   INCW   SPTR
         LDP    SPTR
         LD     0(P1)
         ST     T2(P2)
         LDP    SWP
         LD     T2(P2)
         ST     0(P1)
         INCW   SWP
         DLD    SLEN2(P2)
         JNZ    SVALC
SVALE:   LDP    SWP
         LDI    0
         ST     0(P1)
         SETW   TP,INBUF
         CALL   PARSE
         LD     ERRFL(P2)
         JZ     SVALR
         LDI    0
         ST     ERRFL(P2)
         CALL   ACLR
SVALR:   LEAVE

;  read a line into INBUF, zero terminated, with echo
GETLINE: ENTER
         LDI    0
         ST     CNT(P2)
GLNEXT:  CALL   GETC
         ST     T3(P2)
         XRI    CTRLC
         JZF    GLBRK
         LD     T3(P2)
         XRI    CR
         JZF    GLEND
         LD     T3(P2)
         XRI    8
         JZ     GLBACK
         LD     T3(P2)
         XRI    127
         JZ     GLBACK
         LD     T3(P2)
         SCL
         CAI    SPACE
         BCC    GLNEXT             ; other control characters
         LD     CNT(P2)
         XRI    127
         JZ     GLNEXT
         LDI    H(INBUF)
         XPAH   P1
         LD     CNT(P2)
         CCL
         ADI    L(INBUF)
         XPAL   P1
         LD     T3(P2)
         ST     0(P1)
         ILD    CNT(P2)
         LD     T3(P2)
         CALL   PUTC
         JMP    GLNEXT
GLBRK:   JMPF   ERBRK
GLBACK:  LD     CNT(P2)
         JZ     GLNEXT
         DLD    CNT(P2)
         LDI    8
         CALL   COUT
         LDI    SPACE
         CALL   COUT
         LDI    8
         CALL   COUT
         JMPF   GLNEXT
GLEND:   LDI    H(INBUF)
         XPAH   P1
         LD     CNT(P2)
         CCL
         ADI    L(INBUF)
         XPAL   P1
         LDI    0
         ST     0(P1)
         CALL   CRLF
         LEAVE

;----------------------------------------------------------------------
;  PARSE : text at TP -> A     [-]123[.456][E[+-]12]
;----------------------------------------------------------------------
         ROOM   400
PARSE:   ENTER
         CALL   ACLR
         LDI    63
         ST     AEXP(P2)
         LDI    0
         ST     NSIG(P2)
         ST     POINT(P2)
         ST     SEEN(P2)
         CALL   PEEKC
         XRI    '-'
         JNZ    PALOOP
         LDI    $80
         ST     ASIGN(P2)
         CALL   INCTP
         CALL   PEEKC
PALOOP:  CALL   TPCH
         ST     T3(P2)
         XRI    '.'
         JZ     PADOT
         LD     T3(P2)
         XRI    'E'
         JZF    PAEXP
         LD     T3(P2)
         SCL
         CAI    '0'
         ST     T2(P2)
         SCL
         CAI    10
         BCS    PAENDJ             ; not a digit
         LDI    1
         ST     SEEN(P2)
         LD     NSIG(P2)
         JNZ    PASIG
         LD     T2(P2)
         JNZ    PASIG
         LD     POINT(P2)          ; leading zero
         JZ     PANEXT
         DLD    AEXP(P2)           ; 0.000x : exponent goes down
         JMP    PANEXT
PASIG:   LD     POINT(P2)
         JNZ    PASTOR
         ILD    AEXP(P2)           ; integer digit : exponent goes up
PASTOR:  LD     NSIG(P2)
         SCL
         CAI    8
         BCS    PANEXT             ; more than 8 digits : dropped
         ILD    NSIG(P2)
         ST     MX(P2)
         IDX    AD
         LD     T2(P2)
         ST     0(P1)
PANEXT:  CALL   INCTP
         JMP    PALOOP
PAENDJ:  JMPF   PAEND

PADOT:   LD     POINT(P2)
         JNZ    PAENDJ             ; second point
         LDI    1
         ST     POINT(P2)
         JMP    PANEXT

PAEXP:   CALL   INCTP
         LDI    0
         ST     ESIGN(P2)
         ST     EVAL(P2)
         CALL   TPCH
         ST     T3(P2)
         XRI    '+'
         JZ     PAESGN
         LD     T3(P2)
         XRI    '-'
         JNZ    PAEDIG
         LDI    1
         ST     ESIGN(P2)
PAESGN:  CALL   INCTP
PAEDIG:  CALL   TPCH
         SCL
         CAI    '0'
         ST     T2(P2)             ; the digit
         SCL
         CAI    10
         BCS    PAEAPP
         LD     EVAL(P2)           ; EVAL = EVAL * 10 + digit
         SCL
         CAI    7                  ; 7x would not fit : error
         BCC    PAEMUL
         LDI    7
         ST     EVAL(P2)
PAEMUL:  LD     EVAL(P2)
         CCL
         ADD    EVAL(P2)           ; x2
         ST     PRTMP(P2)
         CCL
         ADD    PRTMP(P2)          ; x4
         ST     T1(P2)
         CCL
         ADD    T1(P2)             ; x8
         CCL
         ADD    PRTMP(P2)          ; x10
         CCL
         ADD    T2(P2)
         ST     EVAL(P2)
         SCL
         CAI    65
         BCC    PAENXT
         LDI    1                  ; exponent too big
         ST     ERRFL(P2)
         LDI    0
         ST     EVAL(P2)
PAENXT:  CALL   INCTP
         JMP    PAEDIG
PAEAPP:  LD     ESIGN(P2)
         JNZ    PAENEG
         LD     AEXP(P2)
         CCL
         ADD    EVAL(P2)
         JMP    PAEPUT
PAENEG:  LD     AEXP(P2)
         SCL
         CAD    EVAL(P2)
PAEPUT:  ST     AEXP(P2)

PAEND:   LD     SEEN(P2)
         JZ     PANODIG
         CALL   NORM
         LEAVE
PANODIG: LDI    1                  ; no digit at all
         ST     ERRFL(P2)
         CALL   ACLR
         LEAVE

;  AC = next non blank character at TP (zero at the end of the text)
PEEKC:   ENTER
PEEKC1:  CALL   TPCH
         XRI    SPACE
         JNZ    PKEND
         CALL   INCTP
         JMP    PEEKC1
PKEND:   CALL   TPCH
         LEAVE
;<INPUT
;>VMINPUT
         ROOM   100
HINP:    ENTER
         CALL   GETP
         CALL   PRSTR
         CALL   INPBEG
         LEAVE
HINB:    JMPF   INPBEG
HINF:    ENTER
         CALL   GETM
         CALL   INPNUM
         CALL   VFS
         LEAVE
HINI:    ENTER
         CALL   GETM
         CALL   INPNUM
         CALL   FTOI
         CALL   VIS
         LEAVE
HINS:    ENTER
         CALL   GETM
         CALL   VDST
         CALL   INPSTR
         LEAVE
HVAL:    ENTER
         CALL   VSRC
         CALL   SVAL
         CALL   VFS
         LEAVE
;<VMINPUT
;>VM
;----------------------------------------------------------------------
;  Virtual machine of the compact target (basc -t 8060p).
;  The program is a list of operations : one byte (index in VMTAB,
;  times 2) followed by the addresses of the operands.  An operation
;  never crosses a multiple of $1000 : the compiler puts OPAD in front
;  of it, which goes on at the next page (the pointers of the INS8060
;  do not carry out of 12 bits).
;----------------------------------------------------------------------
         ROOM   420
VMLOOP:  LDP    PIP
         LD     0(P1)
         XAE
         INCW   PIP
         LDI    H(VMTAB)
         XPAH   P1
         LDE
         XPAL   P1
         LD     1(P1)              ; the address of the handler, minus 1
         XPAH   P3
         LD     0(P1)
         XPAL   P3
         XPPC   P3
         JMP    VMLOOP

;  TPA = the next address (or value) of the program
GETP:    LDP    PIP
         LD     0(P1)
         ST     TPA(P2)
         LD     1(P1)
         ST     TPA+1(P2)
         ADDW   PIP,2
         XPPC   P3
;  MASK = next byte
GETM:    LDP    PIP
         LD     0(P1)
         ST     MASK(P2)
         INCW   PIP
         XPPC   P3
;  PIP = the next page of 4 KB
HPAD:    DECW   PIP                ; the address of OPAD
         LD     PIP+1(P2)
         ORI    $0F
         ST     PIP+1(P2)
         LDI    $FF
         ST     PIP(P2)
         INCW   PIP
         XPPC   P3

;  operands : floats into A or B, integers into IA or IB
VFA:     ENTER
         CALL   GETP
         CALL   FLDA
         LEAVE
VFB:     ENTER
         CALL   GETP
         CALL   FLDB
         LEAVE
VFS:     ENTER
         CALL   GETP
         CALL   FSTA
         LEAVE
VFBA:    ENTER
         CALL   VFB
         CALL   VFA
         LEAVE
VIA:     ENTER
         CALL   GETP
         LDP    TPA
         LD     0(P1)
         ST     IA(P2)
         LD     1(P1)
         ST     IA+1(P2)
         LEAVE
VIB:     ENTER
         CALL   GETP
         LDP    TPA
         LD     0(P1)
         ST     IB(P2)
         LD     1(P1)
         ST     IB+1(P2)
         LEAVE
VIBA:    ENTER
         CALL   VIB
         CALL   VIA
         LEAVE
VIS:     ENTER
         CALL   GETP
         LDP    TPA
         LD     IA(P2)
         ST     0(P1)
         LD     IA+1(P2)
         ST     1(P1)
         LEAVE
VSRC:    ENTER
         CALL   GETP
         MOVW   PSRC,TPA
         LEAVE
VDST:    ENTER
         CALL   GETP
         MOVW   PDST,TPA
         LEAVE

         ROOM   420
;  arithmetic : b a d
HFADD:   ENTER
         CALL   VFBA
         CALL   FADD
         CALL   VFS
         LEAVE
HFSUB:   ENTER
         CALL   VFBA
         CALL   FSUB
         CALL   VFS
         LEAVE
HFMUL:   ENTER
         CALL   VFBA
         CALL   FMUL
         CALL   VFS
         LEAVE
HFDIV:   ENTER
         CALL   VFBA
         CALL   FDIV
         CALL   VFS
         LEAVE
HIADD:   ENTER
         CALL   VIBA
         CALL   IADD
         CALL   VIS
         LEAVE
HISUB:   ENTER
         CALL   VIBA
         CALL   ISUB
         CALL   VIS
         LEAVE
HIMUL:   ENTER
         CALL   VIBA
         CALL   IMUL
         CALL   VIS
         LEAVE
;  comparisons : mask b a d  (strings : mask a b d)
HFCMP:   ENTER
         CALL   GETM
         CALL   VFBA
         CALL   FCMP
         CALL   CMPEND
         LEAVE
HICMP:   ENTER
         CALL   GETM
         CALL   VIBA
         CALL   ICMP
         CALL   CMPEND
         LEAVE
HSCMP:   ENTER
         CALL   GETM
         CALL   VSRC
         CALL   VDST
         CALL   SCMP
         CALL   CMPEND
         LEAVE
CMPEND:  ENTER
         LDE
         AND    MASK(P2)
         JZ     CMPEND1
         LDI    $FF
CMPEND1: ST     IA(P2)
         ST     IA+1(P2)
         CALL   VIS
         LEAVE
HAND:    ENTER
         CALL   VIBA
         LD     IA(P2)
         AND    IB(P2)
         ST     IA(P2)
         LD     IA+1(P2)
         AND    IB+1(P2)
         ST     IA+1(P2)
         CALL   VIS
         LEAVE
HOR:     ENTER
         CALL   VIBA
         LD     IA(P2)
         OR     IB(P2)
         ST     IA(P2)
         LD     IA+1(P2)
         OR     IB+1(P2)
         ST     IA+1(P2)
         CALL   VIS
         LEAVE
HNOT:    ENTER
         CALL   VIA
         LD     IA(P2)
         XRI    $FF
         ST     IA(P2)
         LD     IA+1(P2)
         XRI    $FF
         ST     IA+1(P2)
         CALL   VIS
         LEAVE
;  one operand : a d
HFNEG:   ENTER
         CALL   VFA
         CALL   FNEG
         CALL   VFS
         LEAVE
HINEG:   ENTER
         CALL   VIA
         CALL   INEG
         CALL   VIS
         LEAVE
HIABS:   ENTER
         CALL   VIA
         CALL   IABS
         CALL   VIS
         LEAVE
HISGN:   ENTER
         CALL   VIA
         CALL   ISGN
         CALL   VIS
         LEAVE
HITOF:   ENTER
         CALL   VIA
         CALL   ITOF
         CALL   VFS
         LEAVE
HFTOI:   ENTER
         CALL   VFA
         CALL   FTOI
         CALL   VIS
         LEAVE
HTRUNC:  ENTER
         CALL   VFA
         CALL   FTRUNC
         CALL   VIS
         LEAVE
;  moves : a d
HMOV4:   ENTER
         CALL   VSRC
         CALL   VDST
         LDI    4
         ST     CNT(P2)
         CALL   BCOPY
         LEAVE
HMOV2:   ENTER
         CALL   VSRC
         CALL   VDST
         LDI    2
         ST     CNT(P2)
         CALL   BCOPY
         LEAVE
HMOVS:   ENTER
         CALL   VSRC
         CALL   VDST
         CALL   SCOPY
         LEAVE

         ROOM   420
;  arrays : IDX1 i desc, IDX2 i j desc set EA ; then GETx d or PUTx v
HIDX2:   ENTER
         CALL   VIA
         CALL   VIB
         JMP    IDX1
HIDX1:   ENTER
         CALL   VIA
IDX1:    CALL   GETP
         CALL   ARRADR
         LEAVE
EASRC:   MOVW   PSRC,EA
         XPPC   P3
EADST:   MOVW   PDST,EA
         XPPC   P3
HGET4:   ENTER
         CALL   VDST
         CALL   EASRC
         LDI    4
         ST     CNT(P2)
         CALL   BCOPY
         LEAVE
HGET2:   ENTER
         CALL   VDST
         CALL   EASRC
         LDI    2
         ST     CNT(P2)
         CALL   BCOPY
         LEAVE
HGETS:   ENTER
         CALL   VDST
         CALL   EASRC
         CALL   SCOPY
         LEAVE
HPUT4:   ENTER
         CALL   VSRC
         CALL   EADST
         LDI    4
         ST     CNT(P2)
         CALL   BCOPY
         LEAVE
HPUT2:   ENTER
         CALL   VSRC
         CALL   EADST
         LDI    2
         ST     CNT(P2)
         CALL   BCOPY
         LEAVE
HPUTS:   ENTER
         CALL   VSRC
         CALL   EADST
         CALL   SCOPY
         LEAVE
;  strings
HAPP:    ENTER
         CALL   VSRC
         CALL   VDST
         CALL   SAPP
         LEAVE
HSUB:    ENTER
         CALL   VSRC
         CALL   VIA
         CALL   VIB
         CALL   VDST
         CALL   SSUB
         LEAVE
HRIGHT:  ENTER
         CALL   VSRC
         CALL   VIB
         CALL   VDST
         CALL   SRIGHT
         LEAVE
HLEN:    ENTER
         CALL   VSRC
         CALL   SLENF
         CALL   ITOF
         CALL   VFS
         LEAVE
HASC:    ENTER
         CALL   VSRC
         CALL   SASC
         CALL   ITOF
         CALL   VFS
         LEAVE
HCHR:    ENTER
         CALL   VIA
         CALL   VDST
         CALL   SCHR
         LEAVE
HSTR:    ENTER
         CALL   VFA
         CALL   VDST
         CALL   SSTR
         LEAVE

         ROOM   300
;  control
HLINE:   ENTER
         CALL   GETP
         MOVW   LINENO,TPA
         LEAVE
SETIP:   MOVW   PIP,TPA
         XPPC   P3
HJMP:    ENTER
         CALL   GETP
         CALL   SETIP
         LEAVE
HJZ:     ENTER
         CALL   VIA
         CALL   GETP
         LD     IA(P2)
         OR     IA+1(P2)
         JNZ    HJZR
         CALL   SETIP
HJZR:    LEAVE
HJNZ:    ENTER
         CALL   VIA
         CALL   GETP
         LD     IA(P2)
         OR     IA+1(P2)
         JZ     HJNZR
         CALL   SETIP
HJNZR:   LEAVE
HBRK:    JMPF   CHKBRK
HGOSUB:  ENTER
         CALL   GETP
         CALL   GPUSH
         CALL   SETIP
         LEAVE
HRET:    JMPF   GRET
HEND:    JMPF   RTEND
;  PRINT
HPRF:    ENTER
         CALL   VFA
         CALL   PRFLT
         LEAVE
HPRI:    ENTER
         CALL   VIA
         CALL   ITOF
         CALL   PRFLT
         LEAVE
HPRS:    ENTER
         CALL   GETP
         CALL   PRSTR
         LEAVE
HTAB:    JMPF   PRTAB
HCOL:    ENTER
         CALL   VIA
         CALL   PRCOL
         LEAVE
HNL:     JMPF   CRLF
;<VM
;>READ
;----------------------------------------------------------------------
;  READ and DATA. The items are strings, one after the other ; $FF
;  and an address : the next item is there ; $FE : no more items.
;----------------------------------------------------------------------
         ROOM   140
RESTOR:  SETW   DPTR,DSTART
         XPPC   P3

;  copy the next item to the string [PDST]
SREAD:   ENTER
SREAD0:  LDP    DPTR
         LD     0(P1)
         XRI    $FE
         JZ     ERDATA
         LD     0(P1)
         XRI    $FF
         JNZ    SREAD1
         LD     1(P1)              ; follow the link
         ST     T0(P2)
         LD     2(P1)
         ST     DPTR+1(P2)
         LD     T0(P2)
         ST     DPTR(P2)
         JMP    SREAD0
SREAD1:  MOVW   PSRC,DPTR
         LD     0(P1)              ; DPTR = DPTR + length + 1
         ST     T0(P2)
         SCL
         ADD    DPTR(P2)
         ST     DPTR(P2)
         LD     DPTR+1(P2)
         ADI    0
         ST     DPTR+1(P2)
         CALL   SCOPY
         LEAVE
ERDATA:  LDI    MSGOD-MSGS
         JMPF   RTERR
;<READ
;>VMREAD
         ROOM   60
HREAD:   ENTER
         CALL   VDST
         CALL   SREAD
         LEAVE
HRESTOR: JMPF   RESTOR
;<VMREAD
;>ZPMATH
;  variables of the mathematics : the free part of the page of the variables
FRAC     = -2                    ; 3 bytes
ACC      = 1                    ; 3 bytes
DIGSAV   = 4
SQEXP    = 5
SQPOS    = 6
SQDIG    = 7
PCOUNT   = 8
PNEG     = 9
PBASE    = 10                     ; 4 bytes
PRES     = 14                     ; 4 bytes
QD       = 18                    ; 14 bytes
REMD     = 32                    ; 9 bytes
ROOT     = 41                    ; 9 bytes
TD       = 50                    ; 9 bytes
WPB      = 59                    ; 2 bytes
WTMP     = 61
WN       = 62
WI       = 63
WMO      = 64
WMI      = 65
WMC      = 66
WDST     = 67
MRET     = 68                    ; 0 : function, 1, 2 : used by ^
MJ       = 69
MK       = 70
MQ       = 71                    ; quadrant
MSC      = 72                    ; 0 : sine series, 1 : cosine
MD       = 73
MNEG     = 74
MINV     = 75
MPASS    = 76
WA       = 77                    ; the register A of the operation : offset in WPAGE
WB       = 78                    ; the register B (or the offset in a table)
;  trigonometry, logarithms : codes of the functions
FSIN     = $98
FCOS     = $99
FTAN     = $9A
FATN     = $9B
FLOG     = $9C
FEXP     = $9D
;  offsets of the 18 digit work registers in WPAGE (256 bytes, aligned)
WX       = 0
WY       = 18
WT       = 36
WS       = 54
WR       = 72
WU       = 90
WMA      = 108                   ; used by WMUL and WDIV
WZ       = 126
MNJ      = TD                    ; 6 counts, SQR is not running
MPEXP    = QD                    ; ^ : the exponent, 4 bytes
;  P1 = the address in WPAGE of the byte  v + k
WIX      MACRO  v,k
         LDI    H(WPAGE)
         XPAH   P1
         LD     v(P2)
         CCL
         ADI    k
         XPAL   P1
         ENDM
;  P1 = the address of the byte x of the array v of the page of the variables
IDXV     MACRO  v,x
         LDI    H(DPAGE)
         XPAH   P1
         LD     x(P2)
         CCL
         ADI    L(0x80+v)
         XPAL   P1
         ENDM
;  the return address of a leaf in T0, T1 : P3 is free
SAVE3    MACRO
         XPAL   P3
         ST     T0(P2)
         XPAH   P3
         ST     T1(P2)
         ENDM
REST3    MACRO
         LD     T1(P2)
         XPAH   P3
         LD     T0(P2)
         XPAL   P3
         ENDM
;  WA = ra, WB = rb, then call fn
WOP2     MACRO  fn,ra,rb
         LDI    ra
         ST     WA(P2)
         LDI    rb
         ST     WB(P2)
         CALL   fn
         ENDM
WOP1     MACRO  fn,ra
         LDI    ra
         ST     WA(P2)
         CALL   fn
         ENDM
;  copy n bytes inside the page of the variables : DCPY
DMOV     MACRO  d,s,n
         LDI    L(0x80+s)
         ST     WA(P2)
         LDI    L(0x80+d)
         ST     WB(P2)
         LDI    n
         ST     WI(P2)
         CALL   DCPY
         ENDM
;  WPAGE + k = the value v
WSET     MACRO  k,v
         LDI    H(WPAGE)
         XPAH   P1
         LDI    k
         XPAL   P1
         LDI    v
         ST     0(P1)
         ENDM
;<ZPMATH
;>VMMATH
         ROOM   300
HPOW:    ENTER
         CALL   VFBA
         CALL   RPOW
         CALL   VFS
         LEAVE
HABS:    ENTER
         CALL   VFA
         LDI    0
         ST     ASIGN(P2)
         CALL   VFS
         LEAVE
HSGN:    ENTER
         CALL   VFA
         CALL   FNSGN
         CALL   VFS
         LEAVE
HINT:    ENTER
         CALL   VFA
         CALL   FNINT
         CALL   VFS
         LEAVE
HROUND:  ENTER
         CALL   VFA
         CALL   FNROUND
         CALL   VFS
         LEAVE
HSQR:    ENTER
         CALL   VFA
         CALL   FNSQR
         CALL   VFS
         LEAVE
HRND:    ENTER
         CALL   VFA
         CALL   FNRND
         CALL   VFS
         LEAVE
HSIN:    ENTER
         CALL   VFA
         LDI    FSIN
         JMP    HMATH
HCOS:    ENTER
         CALL   VFA
         LDI    FCOS
         JMP    HMATH
HTAN:    ENTER
         CALL   VFA
         LDI    FTAN
         JMP    HMATH
HATN:    ENTER
         CALL   VFA
         LDI    FATN
         JMP    HMATH
HLOG:    ENTER
         CALL   VFA
         LDI    FLOG
         JMP    HMATH
HEXP:    ENTER
         CALL   VFA
         LDI    FEXP
HMATH:   ST     FCODE(P2)
         CALL   MATHFN
         CALL   VFS
         LEAVE
;<VMMATH
;>MATH
;----------------------------------------------------------------------
;  Mathematics
;----------------------------------------------------------------------
         ROOM   200
;  INT : the digits after the point are dropped (INT(-8.54) = -8)
FNINT:   LD     AEXP(P2)
         SCL
         CAI    64
         BCC    INTZERO            ; smaller than 1
         LD     AEXP(P2)
         SCL
         CAI    69
         BCS    INTRET             ; no digit after the point
         LD     AEXP(P2)
         SCL
         CAI    62                 ; first digit to drop
         ST     MX(P2)
         IDX    AD
         LDI    9
         SCL
         CAD    MX(P2)
         ST     T2(P2)
INTCLR:  LDI    0
         ST     @1(P1)
         DLD    T2(P2)
         JNZ    INTCLR
INTRET:  XPPC   P3
INTZERO: JMPF   ACLR

;  ROUND : nearest integer, a half goes away from zero
;  (add 0.5 with the sign of X, then drop the decimals)
FNROUND: ENTER
         LD     AEXP(P2)
         SCL
         CAI    69
         BCS    FNRRET             ; already an integer
         CALL   ATOB                ; B = X
         LD     ASIGN(P2)          ; packed 0.5 with the sign of X
         ORI    $3F
         ST     PNUM(P2)
         LDI    $50
         ST     PNUM+1(P2)
         LDI    0
         ST     PNUM+2(P2)
         ST     PNUM+3(P2)
         CALL   UNPACK
         CALL   FADD
         CALL   FNINT
FNRRET:  LEAVE

;  SGN : -1, 0 or 1
FNSGN:   LD     AD+1(P2)
         JZ     SGNRET             ; A is zero
         ENTER
         LD     ASIGN(P2)
         ST     T2(P2)
         CALL   ACLR
         LDI    1
         ST     AD+1(P2)
         LDI    64
         ST     AEXP(P2)
         LD     T2(P2)
         ST     ASIGN(P2)
         LEAVE
SGNRET:  XPPC   P3

;  copy d bytes of the page of the variables : from WA to WB, WI bytes (offsets from DPAGE)
DCPY:    SAVE3
         LDI    H(DPAGE)
         XPAH   P1
         LD     WA(P2)
         XPAL   P1
         LDI    H(DPAGE)
         XPAH   P3
         LD     WB(P2)
         XPAL   P3
DCPYL:   LD     @1(P1)
         ST     @1(P3)
         DLD    WI(P2)
         JNZ    DCPYL
         REST3
         XPPC   P3

;  PWONE : A = 1
PWONE:   ENTER
         CALL   ACLR
         LDI    1
         ST     AD+1(P2)
         LDI    64
         ST     AEXP(P2)
         LEAVE

;----------------------------------------------------------------------
;  RND(x) : 0 <= result < 1. A negative x first sets the seed.
;  SEED = SEED * $010101 + $276D3B (modulo 2 power 24), high byte first
;----------------------------------------------------------------------
         ROOM   400
FNRND:   ENTER
         LD     ASIGN(P2)
         JZ     RNDNEXT
         CALL   PACK
         DMOV   SEED,PNUM+1,3
RNDNEXT: LD     SEED(P2)           ; high byte += middle + low
         CCL
         ADD    SEED+1(P2)
         CCL
         ADD    SEED+2(P2)
         ST     SEED(P2)
         LD     SEED+1(P2)         ; middle += low
         CCL
         ADD    SEED+2(P2)
         ST     SEED+1(P2)
         LD     SEED(P2)           ; the carry goes to the high byte
         ADI    0
         ST     SEED(P2)
         LD     SEED+2(P2)         ; add the constant
         CCL
         ADI    $3B
         ST     SEED+2(P2)
         LD     SEED+1(P2)
         ADI    $6D
         ST     SEED+1(P2)
         LD     SEED(P2)
         ADI    $27
         ST     SEED(P2)
;        6 decimal digits of SEED / 2 power 24
         DMOV   FRAC,SEED,3
         CALL   ACLR
         LDI    1                  ; digit index
         ST     WMI(P2)
RNDDIG:  LDI    0                  ; ACC = FRAC * 10, DIGSAV = overflow
         ST     ACC(P2)
         ST     ACC+1(P2)
         ST     ACC+2(P2)
         ST     DIGSAV(P2)
         LDI    10
         ST     WI(P2)
RNDADD:  LD     ACC+2(P2)
         CCL
         ADD    FRAC+2(P2)
         ST     ACC+2(P2)
         LD     ACC+1(P2)
         ADD    FRAC+1(P2)
         ST     ACC+1(P2)
         LD     ACC(P2)
         ADD    FRAC(P2)
         ST     ACC(P2)
         BCC    RNDNOC
         ILD    DIGSAV(P2)
RNDNOC:  DLD    WI(P2)
         JNZ    RNDADD
         DMOV   FRAC,ACC,3
         IDXV   AD,WMI
         LD     DIGSAV(P2)
         ST     0(P1)
         ILD    WMI(P2)
         XRI    7
         JNZ    RNDDIG
         LDI    63
         ST     AEXP(P2)
         CALL   NORM
         LEAVE

;----------------------------------------------------------------------
;  A ^ B : the exponent must be an integer
;----------------------------------------------------------------------
         ROOM   450
RPOW:    ENTER
         LDI    0
         ST     PCOUNT(P2)
         ST     PNEG(P2)
         LD     BD+1(P2)
         JZF    PWGO               ; B = 0 : the result is 1
         LD     BEXP(P2)
         SCL
         CAI    64
         BCS    RPOW1              ; smaller than 1
         JMPF   POWFX
RPOW1:         LD     BEXP(P2)
         SCL
         CAI    70
         BCS    PWINT              ; no digit after the point
         LD     BEXP(P2)
         SCL
         CAI    62                 ; first digit after the point
         ST     WMI(P2)
PWSCAN:  IDXV   BD,WMI
         LD     0(P1)
         JZ     PWSC2
         JMPF   POWFX               ; not an integer
PWSC2:         ILD    WMI(P2)
         XRI    9
         JNZ    PWSCAN
PWINT:   LD     BEXP(P2)
         SCL
         CAI    67
         BCS    PWERR              ; more than 3 digits
         LD     BEXP(P2)
         SCL
         CAI    63                 ; number of integer digits
         ST     WMC(P2)
         LDI    1
         ST     WMI(P2)
PWDIG:   LD     PCOUNT(P2)         ; PCOUNT = PCOUNT * 10 + digit
         SCL
         CAI    26
         BCS    PWERR
         LD     PCOUNT(P2)
         CCL
         ADD    PCOUNT(P2)         ; x2
         ST     T2(P2)
         CCL
         ADD    T2(P2)             ; x4
         CCL
         ADD    PCOUNT(P2)         ; x5
         ST     T2(P2)
         CCL
         ADD    T2(P2)             ; x10
         ST     T2(P2)
         IDXV   BD,WMI
         LD     T2(P2)
         CCL
         ADD    0(P1)
         ST     PCOUNT(P2)
         ILD    WMI(P2)
         DLD    WMC(P2)
         JNZ    PWDIG
PWFRAC:  LD     WMI(P2)            ; no digit may follow
         XRI    9
         JZ     PWSIGN
         IDXV   BD,WMI
         LD     0(P1)
         JNZ    PWVAL
         ILD    WMI(P2)
         JMP    PWFRAC
PWVAL:   JMPF   ERVAL
PWERR:   JMPF   ERMATH
PWSIGN:  LD     BSIGN(P2)
         ST     PNEG(P2)
PWGO:    CALL   PACK               ; keep the base
         DMOV   PBASE,PNUM,4
         CALL   PWONE              ; A = 1
         CALL   PWSAVE
PWLOOP:  LD     PCOUNT(P2)
         JZ     PWDONE
         DLD    PCOUNT(P2)
         DMOV   PNUM,PBASE,4
         CALL   UNPACK
         CALL   ATOB                ; B = base
         CALL   PWLOAD              ; A = result
         CALL   FMUL
         LD     ERRFL(P2)
         JNZ    PWERR
         CALL   PWSAVE
         JMP    PWLOOP
PWDONE:  LD     PNEG(P2)
         JZ     PWRES
         CALL   PWLOAD              ; 1 / result
         CALL   ATOB
         CALL   PWONE
         CALL   FDIV
         LEAVE
PWRES:   CALL   PWLOAD
         LEAVE

         ROOM   80
PWSAVE:  ENTER
         CALL   PACK
         DMOV   PRES,PNUM,4
         LEAVE
PWLOAD:  ENTER
         DMOV   PNUM,PRES,4
         CALL   UNPACK
         LEAVE

;----------------------------------------------------------------------
;  18 digit registers : WPAGE holds 8 numbers, WX ... WZ are the offsets.
;  The digit 0 is the most significant. The register A is in WA, the
;  register B (or the offset in a table) in WB. Two pointers walk the
;  registers : P1 and P3 (the return address of the routine waits in T0, T1).
;----------------------------------------------------------------------
         ROOM   400
;  A = 0
WCLR:    WIX    WA,0
         LDI    18
         ST     WI(P2)
WCLRL:   LDI    0
         ST     @1(P1)
         DLD    WI(P2)
         JNZ    WCLRL
         XPPC   P3

;  A = B
WCPY:    SAVE3
         WIX    WA,0
         LDI    H(WPAGE)
         XPAH   P3
         LD     WB(P2)
         XPAL   P3
         LDI    18
         ST     WI(P2)
WCPYL:   LD     @1(P3)
         ST     @1(P1)
         DLD    WI(P2)
         JNZ    WCPYL
         REST3
         XPPC   P3

;  A = A + B
WADD:    SAVE3
         WIX    WA,18
         LDI    H(WPAGE)
         XPAH   P3
         LD     WB(P2)
         CCL
         ADI    18
         XPAL   P3
         LDI    18
         ST     WI(P2)
         CCL
WADDL:   LD     @-1(P3)
         ADD    @-1(P1)
         ST     0(P1)
         SCL
         CAI    10
         ST     T3(P2)
         BCC    WADDS              ; < 10 : no carry, the carry flag is clear
         LD     T3(P2)
         ST     0(P1)
WADDS:   DLD    WI(P2)
         JNZ    WADDL
         REST3
         XPPC   P3

;  A = A - B (A >= B)
WSUB:    SAVE3
         WIX    WA,18
         LDI    H(WPAGE)
         XPAH   P3
         LD     WB(P2)
         CCL
         ADI    18
         XPAL   P3
         LDI    18
         ST     WI(P2)
         SCL
WSUBL:   LD     @-1(P1)
         CAD    @-1(P3)
         ST     0(P1)
         BCS    WSUBS              ; no borrow
         LD     0(P1)
         CCL
         ADI    10
         ST     0(P1)
         CCL                       ; the borrow goes to the next digit
WSUBS:   DLD    WI(P2)
         JNZ    WSUBL
         REST3
         XPPC   P3

;  compare A with B : AC = 0 lower, 1 equal, 2 greater
WCMP:    SAVE3
         WIX    WA,0
         LDI    H(WPAGE)
         XPAH   P3
         LD     WB(P2)
         XPAL   P3
         LDI    18
         ST     WI(P2)
WCMPL:   LD     @1(P1)
         SCL
         CAD    @1(P3)
         JNZ    WCMPD
         DLD    WI(P2)
         JNZ    WCMPL
         LDI    1
         JMP    WCMPE
WCMPD:   BCS    WCMPG
         LDI    0
         JMP    WCMPE
WCMPG:   LDI    2
WCMPE:   XAE
         REST3
         LDE
         XPPC   P3

;  AC = 0 when A = 0
WTSTZ:   WIX    WA,0
         LDI    18
         ST     WI(P2)
WTSTL:   LD     @1(P1)
         JNZ    WTSTR
         DLD    WI(P2)
         JNZ    WTSTL
WTSTR:   XPPC   P3

;  A = B shifted WN places to the right (A may be B)
WSHR:    SAVE3
         WIX    WA,18
         LDI    H(WPAGE)
         XPAH   P3
         LD     WB(P2)
         CCL
         ADI    18
         SCL
         CAD    WN(P2)
         XPAL   P3
         LDI    18
         SCL
         CAD    WN(P2)
         ST     WI(P2)
         JZ     WSHRZ
WSHRL:   LD     @-1(P3)
         ST     @-1(P1)
         DLD    WI(P2)
         JNZ    WSHRL
WSHRZ:   LD     WN(P2)
         JZ     WSHRX
         ST     T2(P2)
WSHRY:   LDI    0
         ST     @-1(P1)
         DLD    T2(P2)
         JNZ    WSHRY
WSHRX:   REST3
         XPPC   P3

;  A = A * 10
WSHL:    SAVE3
         WIX    WA,0
         LDI    H(WPAGE)
         XPAH   P3
         LD     WA(P2)
         CCL
         ADI    1
         XPAL   P3
         LDI    17
         ST     WI(P2)
WSHLL:   LD     @1(P3)
         ST     @1(P1)
         DLD    WI(P2)
         JNZ    WSHLL
         LDI    0
         ST     0(P1)
         REST3
         XPPC   P3

;  A = A / WN, WN from 1 to 25
WDIVI:   LDI    0                  ; remainder
         ST     WMC(P2)
         WIX    WA,0
         LDI    18
         ST     WI(P2)
WDVL:    LD     WMC(P2)            ; remainder * 10 + digit
         CCL
         ADD    WMC(P2)
         ST     T2(P2)             ; x2
         CCL
         ADD    T2(P2)
         ST     T1(P2)             ; x4
         CCL
         ADD    T1(P2)             ; x8
         CCL
         ADD    T2(P2)             ; x10
         CCL
         ADD    0(P1)
         ST     T2(P2)
         LDI    0                  ; quotient digit
         ST     WMI(P2)
WDVS:    LD     T2(P2)
         SCL
         CAD    WN(P2)
         ST     T3(P2)
         BCC    WDVP
         LD     T3(P2)
         ST     T2(P2)
         ILD    WMI(P2)
         JMP    WDVS
WDVP:    LD     T2(P2)
         ST     WMC(P2)
         LD     WMI(P2)
         ST     @1(P1)
         DLD    WI(P2)
         JNZ    WDVL
         XPPC   P3

;  A = A * B, B < 10 : 13 digits of the multiplier
WMUL:    ENTER
         LD     WA(P2)
         ST     WDST(P2)
         LD     WB(P2)
         ST     WMO(P2)                ; multiplicand
         LD     WDST(P2)
         ST     WB(P2)
         LDI    WMA
         ST     WA(P2)
         CALL   WCPY
         LD     WDST(P2)
         ST     WA(P2)
         CALL   WCLR
         LDI    1
         ST     WN(P2)
         LDI    17                 ; digit of the multiplier
         ST     WMI(P2)
WMULD:   LD     WDST(P2)           ; product = product / 10
         ST     WA(P2)
         ST     WB(P2)
         CALL   WSHR
         LDI    H(WPAGE)
         XPAH   P1
         LD     WMO(P2)
         CCL
         ADD    WMI(P2)
         XPAL   P1
         LD     0(P1)
         ST     WMC(P2)
WMULR:   LD     WMC(P2)
         JZ     WMULN
         DLD    WMC(P2)
         LD     WDST(P2)
         ST     WA(P2)
         LDI    WMA
         ST     WB(P2)
         CALL   WADD
         JMP    WMULR
WMULN:   DLD    WMI(P2)
         XRI    4                  ; the units digit is number 5
         JNZ    WMULD
         LEAVE

;  A = A / B, the quotient must be less than 10
WDIV:    ENTER
         LD     WA(P2)
         ST     WDST(P2)
         LD     WB(P2)
         ST     WMO(P2)
         WOP1   WCLR,WMA            ; quotient
         LDI    5
         ST     WMI(P2)
WDIVD:   LDI    0
         ST     WMC(P2)
WDIVS:   LD     WDST(P2)
         ST     WA(P2)
         LD     WMO(P2)
         ST     WB(P2)
         CALL   WCMP
         JZ     WDIVN              ; A < B
         CALL   WSUB
         ILD    WMC(P2)
         JMP    WDIVS
WDIVN:   LDI    H(WPAGE)
         XPAH   P1
         LD     WMI(P2)
         CCL
         ADI    WMA
         XPAL   P1
         LD     WMC(P2)
         ST     0(P1)
         LD     WDST(P2)
         ST     WA(P2)
         CALL   WSHL
         ILD    WMI(P2)
         XRI    18
         JNZ    WDIVD
         LD     WDST(P2)
         ST     WA(P2)
         LDI    WMA
         ST     WB(P2)
         CALL   WCPY
         LEAVE

;  A = constant at offset WB of LNTAB, ATTAB, TPTAB
WLDLN:   LDI    L(LNTAB)
         ST     WPB(P2)
         LDI    H(LNTAB)
         JMP    WLDT
WLDAT:   LDI    L(ATTAB)
         ST     WPB(P2)
         LDI    H(ATTAB)
         JMP    WLDT
WLDTP:   LDI    L(TPTAB)
         ST     WPB(P2)
         LDI    H(TPTAB)
WLDT:    ST     WPB+1(P2)
         SAVE3
         LD     WB(P2)             ; P1 = table + WB
         CCL
         ADD    WPB(P2)
         XPAL   P1
         LD     WPB+1(P2)
         ADI    0
         XPAH   P1
         LDI    H(WPAGE)
         XPAH   P3
         LD     WA(P2)
         XPAL   P3
         LDI    18
         ST     WI(P2)
WLDL:    LD     @1(P1)
         ST     @1(P3)
         DLD    WI(P2)
         JNZ    WLDL
         REST3
         XPPC   P3

;  WB = 18 * MJ
MUL18:   LD     MJ(P2)
         CCL
         ADD    MJ(P2)
         ST     T2(P2)             ; x2
         CCL
         ADD    T2(P2)
         ST     T3(P2)             ; x4
         CCL
         ADD    T3(P2)             ; x8
         ST     T3(P2)
         CCL
         ADD    T3(P2)             ; x16
         CCL
         ADD    T2(P2)             ; x18
         ST     WB(P2)
         XPPC   P3

;  register WA = |A|, A < 1E6
FTOW:    ENTER
         LD     WA(P2)
         ST     WDST(P2)
         CALL   WCLR
         LDI    68                 ; WN + k = place of the digit k
         SCL
         CAD    AEXP(P2)
         ST     WN(P2)
         LDI    1
         ST     WMI(P2)
FTOWL:   LD     WMI(P2)
         CCL
         ADD    WN(P2)
         ST     T2(P2)
         SCL
         CAI    18                 ; outside : too small
         BCS    FTOWN
         IDXV   AD,WMI
         LD     0(P1)
         ST     T3(P2)
         LDI    H(WPAGE)
         XPAH   P1
         LD     T2(P2)
         CCL
         ADD    WDST(P2)
         XPAL   P1
         LD     T3(P2)
         ST     0(P1)
FTOWN:   ILD    WMI(P2)
         XRI    7
         JNZ    FTOWL
         LEAVE

;  A = register WA, rounded to 6 digits, positive
WTOF:    ENTER
         LD     WA(P2)
         ST     WDST(P2)
         CALL   ACLR
         LDI    0                  ; first non zero digit
         ST     WN(P2)
WTOFS:   LDI    H(WPAGE)
         XPAH   P1
         LD     WN(P2)
         CCL
         ADD    WDST(P2)
         XPAL   P1
         LD     0(P1)
         JNZ    WTOFF
         ILD    WN(P2)
         XRI    18
         JNZ    WTOFS
         LEAVE                     ; zero
WTOFF:   LDI    69
         SCL
         CAD    WN(P2)
         ST     AEXP(P2)
         LDI    1                  ; 6 digits and one to round
         ST     WMI(P2)
WTOFC:   LD     WMI(P2)
         CCL
         ADD    WN(P2)
         SCL
         CAI    1
         ST     T2(P2)
         SCL
         CAI    18
         BCS    WTOFE
         LDI    H(WPAGE)
         XPAH   P1
         LD     T2(P2)
         CCL
         ADD    WDST(P2)
         XPAL   P1
         LD     0(P1)
         ST     T3(P2)
         IDXV   AD,WMI
         LD     T3(P2)
         ST     0(P1)
WTOFE:   ILD    WMI(P2)
         XRI    8
         JNZ    WTOFC
         CALL   NORM
         LEAVE

;  ln(1 + 10^-0), ... ln(1 + 10^-5), ln 10
         NOCROSS 126
LNTAB:   DB     0,0,0,0,0,0,6,9,3,1,4,7,1,8,0,5,6,0
         DB     0,0,0,0,0,0,0,9,5,3,1,0,1,7,9,8,0,4
         DB     0,0,0,0,0,0,0,0,9,9,5,0,3,3,0,8,5,3
         DB     0,0,0,0,0,0,0,0,0,9,9,9,5,0,0,3,3,3
         DB     0,0,0,0,0,0,0,0,0,0,9,9,9,9,5,0,0,0
         DB     0,0,0,0,0,0,0,0,0,0,0,9,9,9,9,9,5,0
         DB     0,0,0,0,0,2,3,0,2,5,8,5,0,9,2,9,9,4
;  atan(10^-0), ... atan(10^-5), pi / 2
         NOCROSS 126
ATTAB:   DB     0,0,0,0,0,0,7,8,5,3,9,8,1,6,3,3,9,7
         DB     0,0,0,0,0,0,0,9,9,6,6,8,6,5,2,4,9,1
         DB     0,0,0,0,0,0,0,0,9,9,9,9,6,6,6,6,8,7
         DB     0,0,0,0,0,0,0,0,0,9,9,9,9,9,9,6,6,7
         DB     0,0,0,0,0,0,0,0,0,1,0,0,0,0,0,0,0,0
         DB     0,0,0,0,0,0,0,0,0,0,1,0,0,0,0,0,0,0
         DB     0,0,0,0,0,1,5,7,0,7,9,6,3,2,6,7,9,5
;  2 pi : 5 zeros, then 17 digits, read from any of the first places
         NOCROSS 22
TPTAB:   DB     0,0,0,0,0,6,2,8,3,1,8
         DB     5,3,0,7,1,7,9,5,8,6,5

;----------------------------------------------------------------------
;  SQR : exact square root, one digit at a time.
;  The digits of X are taken two by two ; for each pair the odd
;  numbers 20*ROOT+1, 20*ROOT+3 ... are subtracted from the remainder,
;  the number of subtractions is the next digit of the root.
;----------------------------------------------------------------------
         ROOM   400
FNSQR:   LD     AD+1(P2)
         JZ     SGNRET2            ; SQR(0) = 0
         LD     ASIGN(P2)
         JZ     SQ1
         JMPF   ERVAL              ; negative
SGNRET2: XPPC   P3
SQ1:     ENTER
         LDI    H(DPAGE)           ; clear the pairs, the remainder, the root and T
         XPAH   P1
         LDI    L(0x80+QD)
         XPAL   P1
         LDI    41
         ST     WI(P2)
SQCLQ:   LDI    0
         ST     @1(P1)
         DLD    WI(P2)
         JNZ    SQCLQ
         LD     AEXP(P2)           ; odd exponent : first pair is D1 D2
         ANI    1                  ; even exponent : it is 0 D1
         JZ     SQEVEN
         DMOV   QD,AD+1,6
         JMP    SQEXPO
SQEVEN:  DMOV   QD+1,AD+1,6
SQEXPO:  LD     AEXP(P2)           ; exponent of the root : half of it
         CCL
         ADI    64
         ANI    $FE
         RR
         ST     SQEXP(P2)
         LDI    0
         ST     SQPOS(P2)          ; position of the pair
;        REM = REM * 100 + pair
SQPAIR:  DMOV   REMD,REMD+2,7
         IDXV   QD,SQPOS
         LD     0(P1)
         ST     REMD+7(P2)
         LD     1(P1)
         ST     REMD+8(P2)
;        T = 20 * ROOT + 1
         CALL   SQTWO
         DMOV   TD,TD+1,8
         LDI    1
         ST     TD+8(P2)
         LDI    0                  ; the next digit of the root
         ST     SQDIG(P2)
SQCMP:   CALL   SQSUBT             ; REM = REM - T, AC = 0 when it was less
         JNZ    SQSUB
         CALL   SQADDT              ; too far : back
         JMP    SQSTOP
SQSUB:   LDI    H(DPAGE)           ; T = T + 2
         XPAH   P1
         LDI    L(0x80+TD+8)
         XPAL   P1
         LD     0(P1)
         CCL
         ADI    2
SQINC:   ST     T2(P2)
         SCL
         CAI    10
         ST     T3(P2)
         BCC    SQINCE
         LD     T3(P2)
         ST     0(P1)
         LD     @-1(P1)
         CCL
         ADI    1
         JMP    SQINC
SQINCE:  LD     T2(P2)
         ST     0(P1)
         ILD    SQDIG(P2)
         JMP    SQCMP
SQSTOP:  DMOV   ROOT,ROOT+1,8      ; ROOT = ROOT * 10 + digit
         LD     SQDIG(P2)
         ST     ROOT+8(P2)
         LD     SQPOS(P2)
         CCL
         ADI    2
         ST     SQPOS(P2)
         XRI    14                 ; 7 digits : one more for the rounding
         JZ     SQDONE
         JMPF   SQPAIR
SQDONE:  CALL   ACLR
         DMOV   AD+1,ROOT+2,7
         LD     SQEXP(P2)
         ST     AEXP(P2)
         CALL   NORM
         LEAVE

;  TD = 2 * ROOT (the carry of the digit on the right comes in)
SQTWO:   SAVE3
         LDI    H(DPAGE)
         XPAH   P1
         LDI    L(0x80+ROOT+9)
         XPAL   P1
         LDI    H(DPAGE)
         XPAH   P3
         LDI    L(0x80+TD+9)
         XPAL   P3
         LDI    9
         ST     WI(P2)
         CCL
SQDBL:   LD     @-1(P1)
         ADD    0(P1)
         ST     @-1(P3)
         SCL
         CAI    10
         ST     T3(P2)
         BCC    SQDBLP
         LD     T3(P2)
         ST     0(P3)
SQDBLP:  DLD    WI(P2)
         JNZ    SQDBL
         REST3
         XPPC   P3

;  REM = REM - T : AC = 0 when the result is negative (REM is then wrong)
SQSUBT:  SAVE3
         LDI    H(DPAGE)
         XPAH   P1
         LDI    L(0x80+REMD+9)
         XPAL   P1
         LDI    H(DPAGE)
         XPAH   P3
         LDI    L(0x80+TD+9)
         XPAL   P3
         LDI    9
         ST     WI(P2)
         SCL
SQSLP:   LD     @-1(P1)
         CAD    @-1(P3)
         ST     0(P1)
         BCS    SQSPUT
         LD     0(P1)
         CCL
         ADI    10
         ST     0(P1)
         CCL
SQSPUT:  DLD    WI(P2)
         JNZ    SQSLP
         CSA                       ; the carry : 1 when no borrow
         ANI    $80
         XAE
         REST3
         LDE
         XPPC   P3

;  REM = REM + T
SQADDT:  SAVE3
         LDI    H(DPAGE)
         XPAH   P1
         LDI    L(0x80+REMD+9)
         XPAL   P1
         LDI    H(DPAGE)
         XPAH   P3
         LDI    L(0x80+TD+9)
         XPAL   P3
         LDI    9
         ST     WI(P2)
         CCL
SQAL:    LD     @-1(P3)
         ADD    @-1(P1)
         ST     0(P1)
         SCL
         CAI    10
         ST     T3(P2)
         BCC    SQAS
         LD     T3(P2)
         ST     0(P1)
SQAS:    DLD    WI(P2)
         JNZ    SQAL
         REST3
         XPPC   P3

;----------------------------------------------------------------------
;  SIN COS TAN ATN LOG EXP : the argument is in A, FCODE is the function
;----------------------------------------------------------------------
         ROOM   400
MATHFN:  ENTER
         LDI    0
         ST     MRET(P2)
         ST     MPASS(P2)
         LD     ASIGN(P2)
         ST     MNEG(P2)
         LD     FCODE(P2)
         XRI    FEXP
         JNZ    MF1
         JMPF   MEXP
MF1:     LD     FCODE(P2)
         XRI    FLOG
         JNZ    MF2
         JMPF   MLOG
MF2:     LD     FCODE(P2)
         XRI    FCOS
         JZ     MCOS
;        SIN TAN ATN : x itself when it is very small
         LD     AD+1(P2)
         JNZ    MF3
         LEAVE
MF3:     LD     AEXP(P2)
         SCL
         CAI    61
         BCS    MF4
         LEAVE
MF4:     LD     FCODE(P2)
         XRI    FATN
         JNZF   MTRIG
         JMPF   MATN

MCOS:    LD     AD+1(P2)
         JZ     MONE
         LD     AEXP(P2)
         SCL
         CAI    61
         BCC    MONE
         JMPF   MTRIG
MONE:    CALL   PWONE
         LEAVE

;  WX = |x| modulo 2 pi, then the quadrant
         ROOM   900
MTRIG:   LD     AEXP(P2)
         SCL
         CAI    70                 ; 1000000 and more : no digit left
         BCC    MTR1
         JMPF   ERVAL
MTR1:    WOP1   FTOW,WX
         LDI    4                  ; 2 pi * 10000, then * 1000 ...
         ST     MK(P2)
MRED:    LD     MK(P2)
         ST     WB(P2)
         LDI    WT
         ST     WA(P2)
         CALL   WLDTP
MREDS:   WOP2   WCMP,WX,WT
         JZ     MREDN
         CALL   WSUB
         JMP    MREDS
MREDN:   DLD    MK(P2)
         JP     MRED
         WOP2   WLDAT,WT,108       ; pi / 2
         LDI    0
         ST     MQ(P2)
MQUAD:   WOP2   WCMP,WX,WT
         JZ     MQDONE
         CALL   WSUB
         ILD    MQ(P2)
         JMP    MQUAD
MQDONE:  LD     FCODE(P2)          ; COS(x) = SIN(x + pi / 2)
         XRI    FCOS
         JNZ    MOCT
         ILD    MQ(P2)
         LDI    0                  ; and COS(-x) = COS(x)
         ST     MNEG(P2)
MOCT:    LD     MQ(P2)             ; in the odd quadrants SIN <-> COS
         ANI    1
         ST     MSC(P2)            ; series used : 0 sine, 1 cosine
         WOP2   WLDAT,WT,0         ; above pi / 4 : use pi / 2 - x
         WOP2   WCMP,WX,WT
         ANI    2
         JZ     MSIGN
         WOP2   WLDAT,WT,108
         WOP2   WSUB,WT,WX
         WOP2   WCPY,WX,WT
         LD     MSC(P2)
         XRI    1
         ST     MSC(P2)
MSIGN:   WOP2   WCPY,WR,WX         ; WR = x
         WOP2   WCPY,WU,WX         ; WU = x * x
         WOP2   WMUL,WU,WR
;        sine, cosine : negative in the quadrants 2 and 3
;        tangent      : negative in the quadrants 1 and 3
         LD     MQ(P2)
         ANI    2
         ST     WTMP(P2)
         LD     FCODE(P2)
         XRI    FTAN
         JNZ    MSNEG
         LD     MQ(P2)
         ANI    1
         ST     WTMP(P2)
MSNEG:   LD     WTMP(P2)
         JZ     MSER
         LD     MNEG(P2)
         XRI    $80
         ST     MNEG(P2)
;        WS = sum, WT = term of the series
MSER:    LD     MSC(P2)
         JZ     MSSIN
         WOP1   WCLR,WT            ; cosine : first term 1
         WSET   WT+5,1
         LDI    1                  ; then / (1 * 2), / (3 * 4) ...
         JMP    MSGO
MSSIN:   WOP2   WCPY,WT,WR         ; sine : first term x
         LDI    2                  ; then / (2 * 3), / (4 * 5) ...
MSGO:    ST     MD(P2)
         WOP2   WCPY,WS,WT
         LDI    0                  ; 0 : subtract the next term
         ST     MK(P2)
MSLOOP:  WOP2   WMUL,WT,WU
         LD     MD(P2)
         ST     WN(P2)
         WOP1   WDIVI,WT
         LD     MD(P2)
         CCL
         ADI    1
         ST     WN(P2)
         CALL   WDIVI
         WOP1   WTSTZ,WT
         JZ     MSEND
         LDI    WS
         ST     WA(P2)
         LDI    WT
         ST     WB(P2)
         LD     MK(P2)
         JNZ    MSADD
         CALL   WSUB
         JMP    MSNEXT
MSADD:   CALL   WADD
MSNEXT:  LD     MK(P2)
         XRI    1
         ST     MK(P2)
         LD     MD(P2)
         CCL
         ADI    2
         ST     MD(P2)
         JMP    MSLOOP
MSEND:   LD     FCODE(P2)
         XRI    FTAN
         JZ     MTAN
         WOP1   WTOF,WS
         JMPF   MFIN
;        TAN : first the sine or cosine of the denominator
MTAN:    LD     MPASS(P2)
         JNZ    MTAN2
         LDI    1
         ST     MPASS(P2)
         WOP2   WCPY,WZ,WS         ; keep the first one
         LD     MSC(P2)            ; and compute the other one
         XRI    1
         ST     MSC(P2)
         JMPF   MSER
;        WZ = the series asked first, WS = the other one
MTAN2:   WOP1   WTOF,WS
         CALL   ATOB                ; B = divisor
         WOP1   WTOF,WZ
         CALL   FDIV
         LD     ERRFL(P2)
         JNZ    MTERR
         JMPF   MFIN
MTERR:   JMPF   ERMATH

;        give A the sign MNEG, unless it is zero
MFIN:    LD     AD+1(P2)
         JZ     MFRET
         LD     MNEG(P2)
         ST     ASIGN(P2)
MFRET:   LEAVE

;  ATN : rotate (WX, WY) = (1, x) down to angle 0, sum the angles
         ROOM   300
MATN:    LDI    0
         ST     MINV(P2)
         ST     ASIGN(P2)
         LD     AEXP(P2)
         SCL
         CAI    64
         BCC    MATSM
         CALL   ATOB                ; x >= 1 : use 1 / x
         CALL   PWONE
         CALL   FDIV
         LDI    1
         ST     MINV(P2)
MATSM:   WOP1   FTOW,WY
         WOP1   WCLR,WX
         WSET   WX+5,1
         WOP1   WCLR,WS            ; the angle
         LDI    0
         ST     MJ(P2)
MATJ:    LD     MJ(P2)             ; WT = X * 10^-j
         ST     WN(P2)
         WOP2   WSHR,WT,WX
         WOP2   WCMP,WY,WT
         JZ     MATNX
         LD     MJ(P2)             ; WU = Y * 10^-j
         ST     WN(P2)
         WOP2   WSHR,WU,WY
         WOP2   WSUB,WY,WT
         WOP2   WADD,WX,WU
         CALL   MUL18               ; angle = angle + atan(10^-j)
         WOP1   WLDAT,WT
         WOP2   WADD,WS,WT
         JMPF   MATJ
MATNX:   ILD    MJ(P2)
         XRI    6
         JZ     MATEND
         JMPF   MATJ
MATEND:  WOP2   WDIV,WY,WX         ; what is left is Y / X
         WOP2   WADD,WS,WY
         LD     MINV(P2)
         JZ     MATOUT
         WOP2   WLDAT,WT,108       ; pi / 2 - angle
         WOP2   WSUB,WT,WS
         WOP2   WCPY,WS,WT
MATOUT:  WOP1   WTOF,WS
         JMPF   MFIN

;  LOG : x = m * 10^e. m is multiplied by (1 + 10^-j) up to 10
         ROOM   600
MLOG:    LD     AD+1(P2)
         JNZ    ML1
         JMPF   ERVAL
ML1:     LD     ASIGN(P2)
         JZ     ML2
         JMPF   ERVAL
ML2:     LD     AEXP(P2)
         ST     MQ(P2)             ; e + 64
         LDI    64                 ; A = m
         ST     AEXP(P2)
         WOP1   FTOW,WY
         WOP1   WCLR,WS            ; ln m = 0 when m = 1
         WOP1   WCLR,WT
         WSET   WT+5,1
         WOP2   WCMP,WY,WT
         XRI    1
         JNZ    ML3
         JMPF   MLEXP
ML3:     WOP2   WLDLN,WS,108       ; WS = ln 10
         WOP1   WCLR,WZ            ; WZ = 10
         WSET   WZ+4,1
         LDI    0
         ST     MJ(P2)
MLJ:     LD     MJ(P2)             ; WT = y * (1 + 10^-j)
         ST     WN(P2)
         WOP2   WSHR,WT,WY
         WOP2   WADD,WT,WY
         WOP2   WCMP,WT,WZ
         ANI    2
         JNZ    MLNX               ; greater than 10
MLOK:    WOP2   WCPY,WY,WT
         CALL   MUL18
         WOP1   WLDLN,WT
         WOP2   WSUB,WS,WT
         JMP    MLJ
MLNX:    ILD    MJ(P2)
         XRI    6
         JZ     MLREST
         JMP    MLJ
MLREST:  WOP2   WSUB,WZ,WY         ; what is left : (10 - y) / 10
         LDI    1
         ST     WN(P2)
         WOP2   WSHR,WZ,WZ
         WOP2   WSUB,WS,WZ
;        add e * ln 10
MLEXP:   WOP2   WLDLN,WT,108
         WOP1   WCLR,WX             ; |e| * ln 10
         LDI    0
         ST     MNEG(P2)
         LD     MQ(P2)
         SCL
         CAI    64
         ST     MK(P2)
         BCS    MLEMUL
         LDI    64
         SCL
         CAD    MQ(P2)
         ST     MK(P2)
         LDI    $80
         ST     MNEG(P2)
MLEMUL:  LD     MK(P2)
         JZ     MLESUM
         DLD    MK(P2)
         WOP2   WADD,WX,WT
         JMP    MLEMUL
MLESUM:  LD     MNEG(P2)
         JNZ    MLENEG
         WOP2   WADD,WS,WX
         JMP    MLOUT
MLENEG:  WOP2   WSUB,WX,WS         ; - (|e| * ln 10 - ln m)
         WOP2   WCPY,WS,WX
MLOUT:   LD     MRET(P2)
         XRI    1
         JZF    PWMUL
         WOP1   WTOF,WS
         JMPF   MFIN

;  ^ : WS = |LOG(A)|, with all its digits. WX = WS * |B|
         ROOM   300
PWMUL:   DMOV   PNUM,MPEXP,4
         CALL   UNPACK              ; A = B
         LD     ASIGN(P2)
         XOR    MNEG(P2)
         ST     MNEG(P2)           ; sign of the product
         LD     AEXP(P2)
         ST     MK(P2)
         WOP1   WCLR,WX
PWMUP:   LD     MK(P2)             ; WS = WS * 10^e
         SCL
         CAI    65
         BCC    PWMDN
         LD     MK(P2)
         SCL
         CAI    1
         ST     MK(P2)
         LDI    H(WPAGE)           ; no room left : too big anyway
         XPAH   P1
         LDI    WS
         XPAL   P1
         LD     0(P1)
         JZ     PWMUP2
         JMPF   MEBIG
PWMUP2:  WOP1   WSHL,WS
         JMP    PWMUP
PWMDN:   LD     MK(P2)
         SCL
         CAI    64
         BCS    PWMGO
         ILD    MK(P2)
         LDI    1
         ST     WN(P2)
         WOP2   WSHR,WS,WS
         JMP    PWMDN
PWMGO:   LDI    1                  ; the 6 digits of B
         ST     MJ(P2)
PWMDIG:  IDXV   AD,MJ
         LD     0(P1)
         ST     MK(P2)
PWMADD:  LD     MK(P2)
         JZ     PWMNX
         DLD    MK(P2)
         WOP2   WADD,WX,WS
         JMP    PWMADD
PWMNX:   LDI    1
         ST     WN(P2)
         WOP2   WSHR,WS,WS
         ILD    MJ(P2)
         XRI    7
         JNZ    PWMDIG
         LDI    2
         ST     MRET(P2)
         LDI    H(WPAGE)           ; 1000 and more
         XPAH   P1
         LDI    WX
         XPAL   P1
         LD     0(P1)
         OR     1(P1)
         OR     2(P1)
         JZF    MEXPW
         JMPF   MEBIG

;  EXP : |x| = k * ln 10 + r
         ROOM   800
MEXP:    LD     AD+1(P2)
         JNZ    MEXP1
         JMPF   MEONE
MEXP1:   LD     AEXP(P2)
         SCL
         CAI    67
         BCC    MEXP2
         JMPF   MEBIG               ; 1000 and more
MEXP2:   WOP1   FTOW,WX
MEXPW:   WOP2   WLDLN,WT,108       ; 100 * ln 10
         CALL   WSHL                ; (WA = WT)
         CALL   WSHL
         LDI    0
         ST     MK(P2)             ; k
         ST     MJ(P2)             ; 0, 1, 2 : hundreds, tens, units
MEKS:    WOP2   WCMP,WX,WT
         JZ     MEKN
         CALL   WSUB
         LD     MJ(P2)
         JZ     MEK100
         XRI    1
         JZ     MEK10
         LDI    1
         JMP    MEKADD
MEK100:  LDI    100
         JMP    MEKADD
MEK10:   LDI    10
MEKADD:  CCL
         ADD    MK(P2)
         ST     MK(P2)
         SCL
         CAI    151
         BCS    MEKBIG
         JMP    MEKS
MEKBIG:  JMPF   MEBIG
MEKN:    LDI    1
         ST     WN(P2)
         WOP2   WSHR,WT,WT
         ILD    MJ(P2)
         XRI    3
         JNZ    MEKS
         LD     MNEG(P2)           ; e^-x = 10^-(k+1) * e^(ln 10 - r)
         JZ     MEDIG
         WOP1   WTSTZ,WX
         JZ     MEDIG
         ILD    MK(P2)
         WOP2   WLDLN,WT,108
         WOP2   WSUB,WT,WX
         WOP2   WCPY,WX,WT
;        r = sum of nj * ln(1 + 10^-j) + rest
MEDIG:   LDI    0
         ST     MJ(P2)
MEDJ:    IDXV   MNJ,MJ
         LDI    0
         ST     0(P1)
         CALL   MUL18
         WOP1   WLDLN,WT
MEDS:    WOP2   WCMP,WX,WT
         JZ     MEDN
         CALL   WSUB
         IDXV   MNJ,MJ
         ILD    0(P1)
         JMP    MEDS
MEDN:    ILD    MJ(P2)
         XRI    6
         JNZ    MEDJ
         LDI    H(WPAGE)           ; y = 1 + rest
         XPAH   P1
         LDI    WX+5
         XPAL   P1
         LD     0(P1)
         CCL
         ADI    1
         ST     0(P1)
         LDI    0
         ST     MJ(P2)
MEMJ:    IDXV   MNJ,MJ              ; then y = y * (1 + 10^-j), nj times
         LD     0(P1)
         JZ     MEMN
         SCL
         CAI    1
         ST     0(P1)
         LD     MJ(P2)
         ST     WN(P2)
         WOP2   WSHR,WT,WX
         WOP2   WADD,WX,WT
         JMP    MEMJ
MEMN:    ILD    MJ(P2)
         XRI    6
         JNZ    MEMJ
         WOP1   WTOF,WX
;        add k to the exponent, or subtract it
         LD     MNEG(P2)
         JZ     MEPOS
         LD     AEXP(P2)
         SCL
         CAD    MK(P2)
         ST     T2(P2)
         BCS    MEOK
         JMPF   MEZERO
MEOK:    LD     T2(P2)
         ST     AEXP(P2)
         LEAVE
MEPOS:   LD     MK(P2)
         SCL
         CAI    65
         BCS    MEERR
         LD     MK(P2)
         CCL
         ADD    AEXP(P2)
         ST     T2(P2)
         SCL
         CAI    128
         BCS    MEERR
         LD     T2(P2)
         ST     AEXP(P2)
         LEAVE
MEERR:   JMPF   ERMATH
MEBIG:   LD     MNEG(P2)
         JNZ    MEZERO
         JMPF   ERMATH
MEZERO:  CALL   ACLR
         LEAVE
MEONE:   CALL   PWONE
         LEAVE

;  A ^ B with B not an integer : EXP(B * LOG(A)), A must be positive
         ROOM   150
POWFX:   LD     AD+1(P2)
         JNZ    POWF1
         LD     BSIGN(P2)          ; 0 ^ B = 0 for B > 0
         JNZ    POWFV
         LEAVE
POWFV:   JMPF   ERVAL
POWF1:   LD     ASIGN(P2)
         JNZ    POWFV
         CALL   PACK                ; keep A
         DMOV   PBASE,PNUM,4
         CALL   BTOA
         CALL   PACK                ; keep B
         DMOV   MPEXP,PNUM,4
         DMOV   PNUM,PBASE,4
         CALL   UNPACK
         LDI    1
         ST     MRET(P2)
         JMPF   MLOG
;<MATH
