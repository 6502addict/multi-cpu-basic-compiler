;  rt8080.asm : runtime library of the programs compiled by basc -t 8080p.
;  basc writes this file in front of the compiled program ; the sections
;  between ;>NAME and ;<NAME are copied when needed.  Assemble with
;  z80asm -8 (z80pack), no other option is needed for the source.
;  Unlicense : free for all.
;
;  Only 8080 instructions are used, so the programs run on the 8085 too.
;  Same data formats as the other runtimes (little endian, like the 6502) :
;    floating point : 4 bytes packed BCD in memory, 6 digits
;      byte 0 = sign (bit 7) and exponent (64 = units), then 6 digits.
;      A = first operand and result, B = second operand : one digit per
;      byte (ASIGN AEXP AD0..AD8, BSIGN BEXP BD0..BD8).
;    integers : 2 bytes, low byte first, operands IA and IB, result IA.
;    strings : length byte, then the characters (255 at most).
;    addresses of the program : 2 bytes, low byte first.
;  The variables of the runtime are ordinary bytes in the memory (labels),
;  the addresses are kept in 16 bit variables and loaded in HL when needed.
;  PUTC, COUT, CHIN and CRLF keep B, C, D, E, H and L.
;  A comparison returns A = 1 (less), 2 (equal) or 4 (greater).
;
;>ZP
;======================================================================
;  Variables of the runtime
;======================================================================
ASIGN:   DS     1
AEXP:    DS     1
AD:      DS     9
BSIGN:   DS     1
BEXP:    DS     1
BD:      DS     9
PD:      DS     14
PNUM:    DS     4
ERRFL:   DS     1
COUNT:   DS     1
STICKY:  DS     1
PRTMP:   DS     1
COL:     DS     1
CHSAV:   DS     1
SLEN:    DS     1
SLEN2:   DS     1
CNT:     DS     1
TOSTR:   DS     1
SIGN:    DS     1
MCNT:    DS     1
NDIG:    DS     1
PIDX:    DS     1
PLAST:   DS     1
PINT:    DS     1
PCNT:    DS     1
MASK:    DS     1
IHAVE:   DS     1
IMORE:   DS     1
NSIG:    DS     1
POINT:   DS     1
SEEN:    DS     1
ESIGN:   DS     1
EVAL:    DS     1
FCODE:   DS     1
WRAP:    DS     1                  ; not 0 : integers wrap around instead of OVERFLOW ERROR
GSP:     DS     1                  ; index in the GOSUB stack
MX:      DS     1
TL:      DS     1
PH:      DS     1
PL:      DS     1
IA:      DS     2
IB:      DS     2
MA:      DS     2
MB:      DS     2
RH:      DS     1
RL:      DS     1
LINENO:  DS     2
PSRC:    DS     2
PDST:    DS     2
SWP:     DS     2
PIP:     DS     2
EA:      DS     2
TPA:     DS     2
TP:      DS     2
IPOS:    DS     2
DPTR:    DS     2
SDST:    DS     2
P:       DS     2
PEND:    DS     2
VJ:      DS     2
ADESC:   DS     7
SEED:    DS     3                  ; RND : 3 bytes, high byte first, cleared at start
;<ZP
;>BARE
;======================================================================
;  MACHINE INTERFACE : the console.  ALCYANE = 0 : Altair 8800 with a
;  88-2SIO (the serial board of ALTMON), 1 : Alcyane A6E with an 8251.
;  CPM = 1 : the console of CP/M.  The compiler defines ALCYANE and CPM.  CHIN, COUT and CHKBRK keep B, C, D, E, H, L.
;======================================================================
CR       EQU    13
LF       EQU    10
SPACE    EQU    32
CTRLC    EQU    3

         IF     CPM
;  CP/M : the console through the BDOS, the program runs on any machine
BDOS     EQU    0005H
DIRCON   EQU    6                  ; direct console input / output
PRTXT    EQU    9                  ; print a text ended by $

MINIT:   RET

MONITOR: JMP    0000H              ; warm boot

;  the BDOS starts at the address found at 0006H : it must be above MEMTOP
CPMMEM:  LDA    0007H
         CPI    MEMTOP/256
         RNC
         LXI    D,CPMMSG
         MVI    C,PRTXT
         CALL   BDOS
         JMP    MONITOR
CPMMSG:  DB     'NOT ENOUGH MEMORY',CR,LF,'$'

;  A = the character typed, 0 if there is none
CPMKEY:  PUSH   B
         PUSH   D
         PUSH   H
         MVI    C,DIRCON
         MVI    E,0FFH
         CALL   BDOS
         POP    H
         POP    D
         POP    B
         ANI    7FH
         RET

CHIN:    CALL   CPMKEY
         JZ     CHIN
         RET

;  send A, a CR is followed by a LF
COUT:    CPI    CR
         JNZ    COUT1
         CALL   COUT1
         MVI    A,LF
COUT1:   PUSH   PSW
         PUSH   B
         PUSH   D
         PUSH   H
         MOV    E,A
         MVI    C,DIRCON
         CALL   BDOS
         POP    H
         POP    D
         POP    B
         POP    PSW
         RET

;  stop if Ctrl-C has been typed
CHKBRK:  CALL   CPMKEY
         CPI    CTRLC
         RNZ
         JMP    ERBRK
         ELSE
         IF     ALCYANE
SIOD     EQU    90H                ; 8251 data
SIOC     EQU    0D0H               ; 8251 command (write) and status (read)
TXEMPTY  EQU    04H                ; status bit 2 : the transmitter is empty
RXREADY  EQU    02H                ; status bit 1 : a character waits

;  the sequence INIT51 of the documentation : whatever the state of the 8251 was
MINIT:   MVI    A,03H
         OUT    SIOC
         OUT    SIOC
         MVI    A,50H              ; reset
         OUT    SIOC
         MVI    A,0CEH             ; mode : 2 stop bits, no parity, 8 bits, divider 16
         OUT    SIOC
         MVI    A,35H              ; command : RTS, error reset, receiver and transmitter enabled
         OUT    SIOC
         RET

MONITOR: JMP    0000H              ; the reset

CHIN:    IN     SIOC
         ANI    RXREADY
         JZ     CHIN
         IN     SIOD
         ANI    7FH
         RET

;  send A, a CR is followed by a LF
COUT:    CPI    CR
         JNZ    COUT1
         CALL   COUT1
         MVI    A,LF
COUT1:   PUSH   PSW
COUT2:   IN     SIOC
         ANI    TXEMPTY
         JZ     COUT2
         POP    PSW
         OUT    SIOD
         RET

;  stop if Ctrl-C has been typed
CHKBRK:  IN     SIOC
         ANI    RXREADY
         RZ
         IN     SIOD
         ANI    7FH
         CPI    CTRLC
         RNZ
         JMP    ERBRK
         ELSE
SIOS     EQU    10H                ; 88-2SIO : status (read), control (write)
SIOD     EQU    11H                ; data
RXREADY  EQU    01H                ; status bit 0 : a character waits
TXREADY  EQU    02H                ; status bit 1 : the transmitter is empty

MINIT:   MVI    A,03H              ; master reset
         OUT    SIOS
         MVI    A,15H              ; divider 16, 8 bits, no parity, 1 stop bit
         OUT    SIOS
         RET

MONITOR: JMP    0F800H             ; ALTMON

CHIN:    IN     SIOS
         ANI    RXREADY
         JZ     CHIN
         IN     SIOD
         ANI    7FH
         RET

;  send A, a CR is followed by a LF
COUT:    CPI    CR
         JNZ    COUT1
         CALL   COUT1
         MVI    A,LF
COUT1:   PUSH   PSW
COUT2:   IN     SIOS
         ANI    TXREADY
         JZ     COUT2
         POP    PSW
         OUT    SIOD
         RET

;  stop if Ctrl-C has been typed
CHKBRK:  IN     SIOS
         ANI    RXREADY
         RZ
         IN     SIOD
         ANI    7FH
         CPI    CTRLC
         RNZ
         JMP    ERBRK
         ENDIF
         ENDIF
;<BARE
;>CORE
;  set the state of the runtime and clear the variables of the program
RTINIT:  MVI    A,WRAPV            ; set by the compiler : option -w
         STA    WRAP
         CALL   MINIT              ; the console : the machine
         XRA    A
         STA    COL
         STA    TOSTR
         STA    ERRFL
         STA    GSP
         LXI    H,0
         SHLD   LINENO
         SHLD   SEED
         STA    SEED+2
         LXI    H,VARBEG
         SHLD   P
         LXI    H,VAREND
         SHLD   PEND
;  clear the memory from [P] to [PEND] excluded
MEMCLR:  LHLD   P
         XCHG                      ; DE = P
         LHLD   PEND               ; HL = PEND
MEMCL1:  MOV    A,D
         CMP    H
         JNZ    MEMCL2
         MOV    A,E
         CMP    L
         RZ
MEMCL2:  XRA    A
         STAX   D
         INX    D
         JMP    MEMCL1

;  copy B bytes from [HL] to [DE] (0 = 256)
MOVBLK:  MOV    A,M
         STAX   D
         INX    H
         INX    D
         DCR    B
         JNZ    MOVBLK
         RET

;  fill B bytes at [HL] with 0
ZFILL:   XRA    A
ZFILL1:  MOV    M,A
         INX    H
         DCR    B
         JNZ    ZFILL1
         RET

;  HL = -HL
NEGHL:   MOV    A,L
         CMA
         MOV    L,A
         MOV    A,H
         CMA
         MOV    H,A
         INX    H
         RET

;  end of the program
RTEND:   LDA    COL
         ORA    A
         CNZ    CRLF
         JMP    MONITOR

;----------------------------------------------------------------------
;  Errors : A = the offset of the message in MSGS
;----------------------------------------------------------------------
ERBRK:   MVI    A,MSGBK-MSGS
         JMP    RTERR
ERMATH:  MVI    A,MSGMA-MSGS
         JMP    RTERR
EROVF:   MVI    A,MSGOV-MSGS
         JMP    RTERR
ERSTR:   MVI    A,MSGSL-MSGS
         JMP    RTERR
ERVAL:   MVI    A,MSGVA-MSGS
         JMP    RTERR
ERSTK:   MVI    A,MSGST-MSGS
         JMP    RTERR
ERRET:   MVI    A,MSGRT-MSGS
RTERR:   MOV    C,A
         LDA    COL
         ORA    A
         CNZ    CRLF
         MOV    A,C
         CALL   PRMSG
         LHLD   LINENO
         MOV    A,H
         ORA    L
         JZ     RTERR2
         MVI    A,MSGIN-MSGS
         CALL   PRMSG
         LHLD   LINENO
         SHLD   IA
         CALL   ITOF
         CALL   PRNUM
RTERR2:  CALL   CRLF
         JMP    MONITOR

;  print the text MSGS+A, ended by 0
PRMSG:   MOV    E,A
         MVI    D,0
         LXI    H,MSGS
         DAD    D
PRMSG1:  MOV    A,M
         ORA    A
         RZ
         CALL   PUTC
         INX    H
         JMP    PRMSG1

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
;  GOSUB stack : 32 levels of 2 bytes
;----------------------------------------------------------------------
GSTK:    DS     64

;  push PIP
GPUSH:   LDA    GSP
         CPI    64
         JZ     ERSTK
         LXI    H,GSTK
         MOV    E,A
         MVI    D,0
         DAD    D                  ; HL = the slot
         XCHG
         LHLD   PIP
         XCHG                      ; HL = the slot, DE = PIP
         MOV    M,E
         INX    H
         MOV    M,D
         LDA    GSP
         ADI    2
         STA    GSP
         RET
;  RETURN : PIP = the address on the stack
GRET:    LDA    GSP
         ORA    A
         JZ     ERRET
         SUI    2
         STA    GSP
         LXI    H,GSTK
         MOV    E,A
         MVI    D,0
         DAD    D
         MOV    E,M
         INX    H
         MOV    D,M
         XCHG
         SHLD   PIP
         RET

;----------------------------------------------------------------------
;  Floating point moves and operations
;----------------------------------------------------------------------
;  A = the number at [TPA]
FLDA:    LHLD   TPA
         LXI    D,PNUM
         MVI    B,4
         CALL   MOVBLK
         JMP    UNPACK
;  B = the number at [TPA] (A is lost)
FLDB:    CALL   FLDA
         JMP    ATOB
;  the number at [TPA] = A, after an operation
FSTA:    LDA    ERRFL
         ORA    A
         JNZ    ERMATH
         CALL   PACK
         LHLD   TPA
         XCHG
         LXI    H,PNUM
         MVI    B,4
         JMP    MOVBLK

FSUB:    CALL   BNEG
         JMP    FADD

FNEG:    LDA    AD+1
         ORA    A
         RZ                        ; zero has no sign
         LDA    ASIGN
         XRI    80H
         STA    ASIGN
         RET

BNEG:    LDA    BSIGN
         XRI    80H
         STA    BSIGN
         RET

;  compare A with B
FCMP:    CALL   FSUB
         LDA    ERRFL
         ORA    A
         JNZ    ERMATH
         LDA    AD+1
         ORA    A
         JZ     CMPEQ
         LDA    ASIGN
         ORA    A
         JZ     CMPGT
CMPLT:   MVI    A,1
         RET
CMPEQ:   MVI    A,2
         RET
CMPGT:   MVI    A,4
         RET

;----------------------------------------------------------------------
;  Blocks, strings and arrays. A string is its length, then characters.
;  PSRC and PDST are the addresses of the source and the destination.
;----------------------------------------------------------------------
;  copy the string [PSRC] to [PDST], or B bytes with BCOPY (0 = 256)
SCOPY:   LHLD   PSRC
         MOV    A,M
         CPI    SMAX               ; longer than a string of the program
         JZ     SCOPY1
         JNC    ERSTR
SCOPY1:  INR    A
         MOV    B,A
BCOPY:   LHLD   PDST
         XCHG
         LHLD   PSRC
         JMP    MOVBLK

;  compare the string [PSRC] with the string [PDST]
SCMP:    LHLD   PSRC
         XCHG                      ; DE = source
         LHLD   PDST               ; HL = destination
         LDAX   D
         MOV    B,A                ; B = length of the source
         MOV    C,M                ; C = length of the destination
SCMPL:   MOV    A,B
         ORA    A
         JZ     SCMPE1
         MOV    A,C
         ORA    A
         JZ     CMPGT              ; the second one is shorter
         DCR    B
         DCR    C
         INX    D
         INX    H
         LDAX   D
         CMP    M
         JC     CMPLT
         JNZ    CMPGT
         JMP    SCMPL
SCMPE1:  MOV    A,C
         ORA    A
         JZ     CMPEQ
         JMP    CMPLT

;  append the string [PSRC] to the string [PDST]
SAPP:    LHLD   PDST
         MOV    A,M
         STA    SLEN               ; length before
         LHLD   PSRC
         MOV    A,M
         STA    SLEN2
         LXI    H,SLEN
         ADD    M
         JC     SAPPE              ; more than 255 characters
         CPI    SMAX
         JZ     SAPP0
         JNC    SAPPE
SAPP0:   LHLD   PDST
         MOV    M,A                ; the new length
         LDA    SLEN2
         ORA    A
         RZ
         LHLD   PSRC               ; the characters of the source
         INX    H
         SHLD   PSRC
         LHLD   PDST               ; PDST = PDST + SLEN + 1
         LDA    SLEN
         MOV    E,A
         MVI    D,0
         DAD    D
         INX    H
         SHLD   PDST
         LDA    SLEN2
         MOV    B,A
         JMP    BCOPY
SAPPE:   JMP    ERSTR

;  RIGHT$ : [PDST] = the last IB characters of [PSRC]
SRIGHT:  CALL   SCOUNT
         LHLD   PSRC
         MOV    A,M
         STA    SLEN2
         MVI    C,1                ; start
         LDA    CNT
         LXI    H,SLEN2
         CMP    M
         JNC    SSUB3              ; all of it
         LDA    SLEN2
         LXI    H,CNT
         SUB    M
         INR    A
         MOV    C,A
         JMP    SSUB3
;  CNT = IB, 255 at most
SCOUNT:  LDA    IB+1
         ORA    A
         JM     SCNTE
         JZ     SCNT1
         MVI    A,255
         STA    CNT
         RET
SCNT1:   LDA    IB
         STA    CNT
         RET
SCNTE:   JMP    ERVAL

;  MID$ : [PDST] = IB characters of [PSRC] from the position IA (1...)
SSUB:    CALL   SCOUNT
         LDA    IA+1
         ORA    A
         JM     SCNTE
         LXI    H,IA
         ORA    M
         JZ     SCNTE
         LHLD   PSRC
         MOV    A,M
         STA    SLEN2
         LDA    IA
         MOV    C,A                ; C = start
         LDA    IA+1
         ORA    A
         JNZ    SSUB0              ; past 255 : nothing
SSUB3:   LDA    SLEN2              ; the start must be <= the length
         CMP    C
         JNC    SSUB1
SSUB0:   XRA    A
         STA    CNT
         MVI    C,1
         JMP    SSUB2
SSUB1:   LDA    SLEN2              ; characters available
         SUB    C
         INR    A
         LXI    H,CNT
         CMP    M
         JNC    SSUB2
         STA    CNT
SSUB2:   LHLD   PDST
         LDA    CNT
         MOV    M,A
         ORA    A
         RZ
         LHLD   PSRC               ; PSRC = PSRC + start
         MOV    E,C
         MVI    D,0
         DAD    D
         SHLD   PSRC
         LHLD   PDST
         INX    H
         SHLD   PDST
         LDA    CNT
         MOV    B,A
         JMP    BCOPY

;  IA = length of [PSRC]
SLENF:   LHLD   PSRC
         MOV    A,M
         JMP    SBYTE
;  IA = code of the first character of [PSRC]
SASC:    LHLD   PSRC
         MOV    A,M
         ORA    A
         JZ     SASCE
         INX    H
         MOV    A,M
SBYTE:   STA    IA
         XRA    A
         STA    IA+1
         RET
SASCE:   JMP    ERVAL

;  [PDST] = the character of code IA
SCHR:    LDA    IA+1
         ORA    A
         JNZ    SCHRE
         LHLD   PDST
         MVI    M,1
         INX    H
         LDA    IA
         MOV    M,A
         RET
SCHRE:   JMP    ERVAL

;  [PDST] = the number A as PRINT writes it, without the blank
SSTR:    LDA    ERRFL
         ORA    A
         JNZ    ERMATH
         LHLD   PDST
         SHLD   SDST
         INX    H
         SHLD   SWP
         XRA    A
         STA    SLEN
         INR    A
         STA    TOSTR
         CALL   PRNUM
         XRA    A
         STA    TOSTR
         LHLD   SDST
         LDA    SLEN
         MOV    M,A
         RET

;  EA = the address of the element IA (and IB) of the array described
;  at [TPA] : base (2), n1 (2), n2 (2, 0 = one subscript), log2 of the size
ARRADR:  LHLD   TPA
         LXI    D,ADESC
         MVI    B,7
         CALL   MOVBLK
         LHLD   ADESC+2            ; 0 <= IA < n1
         XCHG
         LHLD   IA
         MOV    A,L
         SUB    E
         MOV    A,H
         SBB    D
         JNC    ARRE
         SHLD   EA
         LHLD   ADESC+4            ; n2 : 0 = one subscript
         MOV    A,H
         ORA    L
         JZ     ARRSC
         XCHG                      ; DE = n2
         LHLD   IB                 ; 0 <= IB < n2
         MOV    A,L
         SUB    E
         MOV    A,H
         SBB    D
         JNC    ARRE
         LHLD   IA                 ; offset = IA * n2 + IB
         MOV    B,H
         MOV    C,L                ; BC = IA, the multiplier
         LXI    H,0
ARRM:    MOV    A,B
         ORA    C
         JZ     ARRN
         MOV    A,B                ; BC = BC / 2, the bit taken out
         ORA    A
         RAR
         MOV    B,A
         MOV    A,C
         RAR
         MOV    C,A
         JNC    ARRS
         DAD    D
ARRS:    XCHG                      ; DE = DE * 2
         DAD    H
         XCHG
         JMP    ARRM
ARRN:    XCHG
         LHLD   IB
         DAD    D
         SHLD   EA
ARRSC:   LHLD   EA                 ; offset in bytes
         LDA    ADESC+6
         ORA    A
         JZ     ARRB
ARRSH:   DAD    H
         DCR    A
         JNZ    ARRSH
ARRB:    XCHG                      ; + base
         LHLD   ADESC
         DAD    D
         SHLD   EA
         RET
ARRE:    JMP    ERVAL

;----------------------------------------------------------------------
;  Integers
;----------------------------------------------------------------------
;  compare IA with IB, signed
ICMP:    LHLD   IB
         XCHG                      ; DE = IB
         LHLD   IA                 ; HL = IA
         MOV    A,H
         XRA    D
         JP     ICSAME
         MOV    A,H                ; not the same sign : the negative one is lower
         ORA    A
         JM     ICLT
         JMP    ICGT
ICSAME:  MOV    A,L
         SUB    E
         MOV    A,H
         SBB    D
         JC     ICLT
         MOV    A,H
         CMP    D
         JNZ    ICGT
         MOV    A,L
         CMP    E
         JNZ    ICGT
         MVI    A,2
         RET
ICLT:    MVI    A,1
         RET
ICGT:    MVI    A,4
         RET

;  IA = IA + IB, error if the result does not fit
IADD:    LDA    IA+1
         MOV    B,A
         LDA    IB+1
         XRA    B
         MOV    C,A                ; bit 7 : the signs are different
         LHLD   IA
         XCHG
         LHLD   IB
         DAD    D
         MOV    A,H                ; overflow : same signs, the sign of the result is not
         XRA    B
         MOV    D,A
         MOV    A,C
         CMA
         ANA    D
         JP     ISTORE
         JMP    IOVF
;  IA = IA - IB
ISUB:    LDA    IA+1
         MOV    B,A
         LDA    IB+1
         XRA    B
         MOV    C,A
         LHLD   IB
         XCHG
         LHLD   IA
         MOV    A,L
         SUB    E
         MOV    L,A
         MOV    A,H
         SBB    D
         MOV    H,A
         XRA    B                  ; overflow : different signs, the sign of the result is not the sign of IA
         ANA    C
         JP     ISTORE
IOVF:    LDA    WRAP               ; the result is in HL, wrapped
         ORA    A
         JZ     EROVF
ISTORE:  SHLD   IA
         RET

;  IA = -IA
INEG:    LHLD   IA
         SHLD   IB
         LXI    H,0
         SHLD   IA
         JMP    ISUB

;  IA = ABS(IA)
IABS:    LDA    IA+1
         ORA    A
         JM     INEG
         RET
;  IA = SGN(IA)
ISGN:    LDA    IA+1
         ORA    A
         JM     ISGNM
         LXI    H,IA
         ORA    M
         RZ
         LXI    H,1
         SHLD   IA
         RET
ISGNM:   LXI    H,0FFFFH
         SHLD   IA
         RET

;  IA = IA * IB : shift and add on the absolute values
IMUL:    LDA    IA+1
         LXI    H,IB+1
         XRA    M
         STA    SIGN
         LHLD   IA
         MOV    A,H
         ORA    A
         CM     NEGHL
         MOV    B,H
         MOV    C,L                ; BC = |IA|
         LHLD   IB
         MOV    A,H
         ORA    A
         CM     NEGHL
         XCHG                      ; DE = |IB|
         LXI    H,0                ; HL = the result
         MVI    A,16
         STA    MCNT
IMULL:   DAD    H                  ; result = result * 2
         JNC    IMOK1
         LDA    WRAP               ; wrap : the carry is dropped
         ORA    A
         JZ     IMOVF
IMOK1:   MOV    A,C                ; BC = BC * 2, the bit taken out
         ADD    A
         MOV    C,A
         MOV    A,B
         RAL
         MOV    B,A
         JNC    IMULN              ; bit 0 : nothing to add
         DAD    D
         JNC    IMULN
         LDA    WRAP
         ORA    A
         JZ     IMOVF
IMULN:   LDA    MCNT
         DCR    A
         STA    MCNT
         JNZ    IMULL
         MOV    A,H
         ORA    A
         JP     IMUL3              ; below 32768 : it fits
         LDA    WRAP               ; wrap : any value is fine
         ORA    A
         JNZ    IMUL3
         LDA    SIGN               ; -32768 is the only other value
         ORA    A
         JP     IMOVF
         MOV    A,H
         CPI    80H
         JNZ    IMOVF
         MOV    A,L
         ORA    A
         JNZ    IMOVF
IMUL3:   LDA    SIGN
         ORA    A
         JP     IMUL4
         CALL   NEGHL
IMUL4:   SHLD   IA
         RET
IMOVF:   JMP    EROVF

;  A = IA
ITOF:    CALL   ACLR
         XRA    A
         STA    SIGN
         LHLD   IA
         MOV    A,H
         ORA    A
         JP     ITOF1
         MVI    A,80H
         STA    SIGN
         CALL   NEGHL
ITOF1:   MVI    A,5
         STA    MCNT
         LXI    D,ITP              ; DE = the power of ten
         LXI    B,AD+1             ; BC = the digit
ITDIG:   PUSH   B
         PUSH   D
         LDAX   D
         MOV    C,A
         INX    D
         LDAX   D
         MOV    B,A                ; BC = the power
         MVI    E,0                ; E = the digit
ITS:     MOV    A,L
         SUB    C
         MOV    A,H
         SBB    B
         JC     ITN                ; HL < power
         MOV    A,L
         SUB    C
         MOV    L,A
         MOV    A,H
         SBB    B
         MOV    H,A
         INR    E
         JMP    ITS
ITN:     MOV    A,E
         POP    D
         POP    B
         STAX   B
         INX    B
         INX    D
         INX    D
         LDA    MCNT
         DCR    A
         STA    MCNT
         JNZ    ITDIG
         MVI    A,68               ; the first digit is 10000
         STA    AEXP
         LDA    SIGN
         STA    ASIGN
         JMP    NORM
ITP:     DW     10000,1000,100,10,1

;  IA = the integer part of A (toward zero, as INT)
FTRUNC:  LDA    AEXP
         CPI    64
         JC     FTR0
         CPI    69
         JNC    FTOI
         SUI    62                 ; first digit to drop
         MOV    E,A
         MVI    D,0
         LXI    H,AD
         DAD    D
         MVI    A,9
         SUB    E
         MOV    B,A                ; number of digits to clear
         XRA    A
FTRL:    MOV    M,A
         INX    H
         DCR    B
         JNZ    FTRL
         JMP    FTOI
FTR0:    LXI    H,0
         SHLD   IA
         RET

;  IA = A rounded to the nearest integer (a half goes away from zero)
FTOI:    LDA    ERRFL
         ORA    A
         JNZ    ERMATH
         LXI    H,0                ; HL = the magnitude
         LDA    AEXP
         CPI    63
         JC     FTOI4              ; below 0.1 : 0
         CPI    69
         JNC    FTOVF              ; 100000 and more
         SUI    63                 ; number of digits before the point
         STA    NDIG
         LXI    D,AD+1
FTOID:   LDA    NDIG
         ORA    A
         JZ     FTOIR
         DCR    A
         STA    NDIG
         DAD    H                  ; magnitude = magnitude * 10 + digit
         JC     FTOVF
         MOV    B,H
         MOV    C,L                ; x2
         DAD    H
         JC     FTOVF
         DAD    H
         JC     FTOVF              ; x8
         DAD    B
         JC     FTOVF              ; x10
         LDAX   D
         ADD    L
         MOV    L,A
         JNC    FTOIN
         INR    H
         JZ     FTOVF
FTOIN:   INX    D
         JMP    FTOID
FTOIR:   LDAX   D                  ; first digit after the point
         CPI    5
         JC     FTOI4
         INX    H
         MOV    A,H
         ORA    L
         JZ     FTOVF
FTOI4:   MOV    A,H
         ORA    A
         JP     FTOI5
         CPI    80H                ; 32768 only if negative
         JNZ    FTOVF
         MOV    A,L
         ORA    A
         JNZ    FTOVF
         LDA    ASIGN
         ORA    A
         JZ     FTOVF
FTOI5:   LDA    ASIGN
         ORA    A
         CNZ    NEGHL
         SHLD   IA
         RET
FTOVF:   JMP    EROVF

;----------------------------------------------------------------------
;  PRINT
;----------------------------------------------------------------------
;  A, followed by a space
PRFLT:   LDA    ERRFL
         ORA    A
         JNZ    ERMATH
         CALL   PRNUM
         MVI    A,SPACE
         JMP    PUTC
;  the string at [TPA] (length, characters)
PRSTR:   LHLD   TPA
         MOV    A,M
         ORA    A
         RZ
         MOV    B,A
PRSL:    INX    H
         MOV    A,M
         CALL   PUTC
         DCR    B
         JNZ    PRSL
         RET
;  TAB : blanks up to the column IA (127 at most)
PRCOL:   LDA    IA+1
         ORA    A
         JM     PRCE
         JNZ    PRCMAX
         LDA    IA
         CPI    128
         JC     PRCL1
PRCMAX:  MVI    A,127
         STA    IA
PRCL1:   LDA    COL
         LXI    H,IA
         CMP    M
         RNC
         MVI    A,SPACE
         CALL   PUTC
         JMP    PRCL1
PRCE:    JMP    ERVAL

;  next column multiple of 13
PRTAB:   MVI    A,SPACE
         CALL   PUTC
         LDA    COL
PRZONE:  CPI    13
         JC     PRZEND
         SUI    13
         JMP    PRZONE
PRZEND:  ORA    A
         JNZ    PRTAB
         RET

;  print A and count the column, or add it to a string (STR$)
PUTC:    STA    CHSAV
         LDA    TOSTR
         ORA    A
         JZ     PCCON
         LDA    CHSAV
         CPI    SPACE
         RZ
         PUSH   H
         LHLD   SWP
         MOV    M,A
         INX    H
         SHLD   SWP
         LDA    SLEN
         INR    A
         STA    SLEN
         POP    H
         LDA    CHSAV
         RET
PCCON:   LDA    CHSAV
         CPI    CR
         JZ     PCCR
         LDA    COL
         INR    A
         STA    COL
         JMP    PCPUT
PCCR:    XRA    A
         STA    COL
PCPUT:   LDA    CHSAV
         JMP    COUT

CRLF:    MVI    A,CR
         JMP    PUTC

;----------------------------------------------------------------------
;  Records A and B : one sign byte, one exponent byte, 9 digits
;----------------------------------------------------------------------
ACLR:    LXI    H,ASIGN
         MVI    B,11
         XRA    A
ACLR1:   MOV    M,A
         INX    H
         DCR    B
         JNZ    ACLR1
         RET

ATOB:    LXI    H,ASIGN
         LXI    D,BSIGN
         MVI    B,11
         JMP    MOVBLK

BTOA:    LXI    H,BSIGN
         LXI    D,ASIGN
         MVI    B,11
         JMP    MOVBLK

SWAPAB:  LXI    H,ASIGN
         LXI    D,BSIGN
         MVI    B,11
SWAP1:   MOV    C,M
         LDAX   D
         MOV    M,A
         MOV    A,C
         STAX   D
         INX    H
         INX    D
         DCR    B
         JNZ    SWAP1
         RET

;  A digits : one place right (divide by 10)
SHRA:    LXI    H,AD+8
         MVI    B,8
SHRA1:   DCX    H
         MOV    A,M
         INX    H
         MOV    M,A
         DCX    H
         DCR    B
         JNZ    SHRA1
         MVI    M,0
         RET

SHRB:    LXI    H,BD+8
         MVI    B,8
SHRB1:   DCX    H
         MOV    A,M
         INX    H
         MOV    M,A
         DCX    H
         DCR    B
         JNZ    SHRB1
         MVI    M,0
         RET

;  A digits : one place left (multiply by 10)
SHLA:    LXI    H,AD
         MVI    B,8
SHLA1:   INX    H
         MOV    A,M
         DCX    H
         MOV    M,A
         INX    H
         DCR    B
         JNZ    SHLA1
         MVI    M,0
         RET

;----------------------------------------------------------------------
;  NORM : normalise A, round to 6 digits, check the exponent
;----------------------------------------------------------------------
NORM:    LDA    AD
         ORA    A
         JZ     NOZERO
         CALL   SHRA
         LXI    H,AEXP
         INR    M
         JMP    ROUND
NOZERO:  LXI    H,AD               ; is the mantissa null ?
         MVI    B,9
NZLOOP:  MOV    A,M
         ORA    A
         JNZ    NOLEFT
         INX    H
         DCR    B
         JNZ    NZLOOP
         JMP    ACLR               ; A = 0
NOLEFT:  LDA    AD+1
         ORA    A
         JNZ    ROUND
         CALL   SHLA
         LXI    H,AEXP
         DCR    M
         JMP    NOLEFT

ROUND:   LDA    AD+7
         CPI    5
         JC     CHKEXP
         LXI    H,AD+6             ; add 1 to the last digit
RNDLP:   MOV    A,M
         INR    A
         CPI    10
         JC     RNDPUT
         MVI    M,0
         DCX    H                  ; D0 is 0, the carry stops there
         JMP    RNDLP
RNDPUT:  MOV    M,A
         LDA    AD
         ORA    A
         JZ     CHKEXP
         CALL   SHRA               ; 9.99999 -> 10.0000
         LXI    H,AEXP
         INR    M
CHKEXP:  XRA    A
         STA    AD+7
         STA    AD+8
;        0..127 : good, 128..191 : overflow, 192..255 : underflow
         LDA    AEXP
         CPI    128
         JC     CHKOK
         CPI    192
         JNC    CHKUND
         MVI    A,1
         STA    ERRFL
CHKUND:  JMP    ACLR
CHKOK:   RET

;----------------------------------------------------------------------
;  FADD : A = A + B
;----------------------------------------------------------------------
FADD:    LDA    BD+1
         ORA    A
         RZ                        ; B = 0
         LDA    AD+1
         ORA    A
         JZ     BTOA               ; A = 0
;        put the biggest magnitude in A
         LDA    AEXP
         LXI    H,BEXP
         CMP    M
         JZ     FADDEQ
         JNC    ALIGN
         JMP    DOSWAP
FADDEQ:  LXI    H,AD+1
         LXI    D,BD+1
         MVI    B,6
CMPLP:   LDAX   D
         MOV    C,A
         MOV    A,M
         CMP    C
         JNZ    CMPNE
         INX    H
         INX    D
         DCR    B
         JNZ    CMPLP
         JMP    ALIGN
CMPNE:   JNC    ALIGN
DOSWAP:  CALL   SWAPAB
ALIGN:   XRA    A                  ; a non zero digit was lost
         STA    STICKY
         LDA    AEXP
         LXI    H,BEXP
         SUB    M
         CPI    9
         RNC                       ; B is too small to matter
         STA    COUNT
ALLOOP:  LDA    COUNT
         ORA    A
         JZ     ALDONE
         DCR    A
         STA    COUNT
         LDA    BD+8               ; digit about to be lost
         ORA    A
         JZ     ALSHFT
         MVI    A,1
         STA    STICKY
ALSHFT:  CALL   SHRB
         JMP    ALLOOP
ALDONE:  LDA    ASIGN
         LXI    H,BSIGN
         CMP    M
         JNZ    DOSUB
         LXI    H,AD+8             ; digit index, from D8 to D0
         LXI    D,BD+8
         MVI    B,9
         XRA    A                  ; the carry flag carries from digit to digit
ADDLP:   LDAX   D
         ADC    M
         CPI    10
         JC     ADDNC
         SUI    10
         MOV    M,A
         STC
         JMP    ADDNX
ADDNC:   MOV    M,A
         ORA    A
ADDNX:   DCX    H
         DCX    D
         DCR    B
         JNZ    ADDLP
         JMP    NORM
DOSUB:   LXI    H,AD+8
         LXI    D,BD+8
         MVI    B,9
         LDA    STICKY             ; then the true value is lower : a borrow
         RAR
SUBLP:   LDAX   D
         MOV    C,A
         MOV    A,M
         SBB    C
         JNC    SUBPUT
         ADI    10                 ; the result was negative
SUBPUT:  MOV    M,A
         DCX    H
         DCX    D
         DCR    B
         JNZ    SUBLP
         JMP    NORM

;----------------------------------------------------------------------
;  FMUL : A = A * B
;----------------------------------------------------------------------
FMUL:    LDA    AD+1
         ORA    A
         JZ     FMUL0
         LDA    BD+1
         ORA    A
         JNZ    FMUL1
FMUL0:   JMP    ACLR
FMUL1:   LDA    ASIGN
         LXI    H,BSIGN
         XRA    M
         STA    ASIGN
         LDA    AEXP
         LXI    H,BEXP
         ADD    M
         SUI    64
         STA    AEXP
         LXI    H,PD
         MVI    B,14
         CALL   ZFILL
         MVI    A,6                ; multiplier digit, from D6 to D1
         STA    MX
MDIGIT:  LXI    H,PD+12            ; product = product / 10
         MVI    B,12
MSHIFT:  DCX    H
         MOV    A,M
         INX    H
         MOV    M,A
         DCX    H
         DCR    B
         JNZ    MSHIFT
         MVI    M,0
         LDA    MX
         MOV    E,A
         MVI    D,0
         LXI    H,BD
         DAD    D
         MOV    A,M
         STA    COUNT
MREP:    LDA    COUNT              ; add A, COUNT times
         ORA    A
         JZ     MNEXT
         DCR    A
         STA    COUNT
         LXI    H,PD+6
         LXI    D,AD+6
         MVI    B,7
         XRA    A
MADD:    LDAX   D
         ADC    M
         CPI    10
         JC     MNC
         SUI    10
         MOV    M,A
         STC
         JMP    MNX
MNC:     MOV    M,A
         ORA    A
MNX:     DCX    H
         DCX    D
         DCR    B
         JNZ    MADD
         JMP    MREP
MNEXT:   LDA    MX
         DCR    A
         STA    MX
         JNZ    MDIGIT
PTOA:    LXI    H,PD
         LXI    D,AD
         MVI    B,9
         CALL   MOVBLK
         JMP    NORM

;----------------------------------------------------------------------
;  FDIV : A = A / B     (A holds the remainder, PD the quotient)
;----------------------------------------------------------------------
FDIV:    LDA    BD+1
         ORA    A
         JNZ    DVOK
         MVI    A,1                ; division by zero
         STA    ERRFL
         JMP    ACLR
DVOK:    LDA    AD+1
         ORA    A
         RZ                        ; 0 / x = 0
         LDA    ASIGN
         LXI    H,BSIGN
         XRA    M
         STA    ASIGN
         LDA    AEXP
         LXI    H,BEXP
         SUB    M
         ADI    64
         STA    AEXP
         XRA    A
         STA    PD
         MVI    A,1                ; quotient digit, from 1 to 8
         STA    MX
DVDIG:   XRA    A
         STA    COUNT
DVCMP:   LXI    H,AD               ; remainder >= B ?
         LXI    D,BD
         MVI    B,7
DVCLP:   LDAX   D
         MOV    C,A
         MOV    A,M
         CMP    C
         JNZ    DVNE
         INX    H
         INX    D
         DCR    B
         JNZ    DVCLP
         JMP    DVSUB
DVNE:    JC     DVSTOP
DVSUB:   LXI    H,AD+6             ; remainder = remainder - B
         LXI    D,BD+6
         MVI    B,7
         ORA    A
DVSLP:   LDAX   D
         MOV    C,A
         MOV    A,M
         SBB    C
         JNC    DVSPUT
         ADI    10
DVSPUT:  MOV    M,A
         DCX    H
         DCX    D
         DCR    B
         JNZ    DVSLP
         LXI    H,COUNT
         INR    M
         JMP    DVCMP
DVSTOP:  LDA    MX
         MOV    E,A
         MVI    D,0
         LXI    H,PD
         DAD    D
         LDA    COUNT
         MOV    M,A
         CALL   SHLA
         LXI    H,MX
         INR    M
         MOV    A,M
         CPI    9
         JNZ    DVDIG
         JMP    PTOA

;----------------------------------------------------------------------
;  PACK : A -> PNUM          UNPACK : PNUM -> A
;----------------------------------------------------------------------
PACK:    LDA    AEXP
         LXI    H,ASIGN
         ORA    M
         STA    PNUM
         LXI    H,AD+1
         LXI    D,PNUM+1
         MVI    B,3
PACKL:   MOV    A,M
         ADD    A
         ADD    A
         ADD    A
         ADD    A
         INX    H
         ORA    M
         STAX   D
         INX    H
         INX    D
         DCR    B
         JNZ    PACKL
         RET

UNPACK:  CALL   ACLR
         LDA    PNUM
         ANI    80H
         STA    ASIGN
         LDA    PNUM
         ANI    7FH
         STA    AEXP
         LXI    H,AD+1
         LXI    D,PNUM+1
         MVI    B,3
UNPKL:   LDAX   D
         MOV    C,A
         RRC
         RRC
         RRC
         RRC
         ANI    0FH
         MOV    M,A
         INX    H
         MOV    A,C
         ANI    0FH
         MOV    M,A
         INX    H
         INX    D
         DCR    B
         JNZ    UNPKL
         RET

;----------------------------------------------------------------------
;  PRNUM : print A
;     0.1 <= |A| < 1E6 : plain, else d.dddddE+nn
;----------------------------------------------------------------------
PRNUM:   LDA    AD+1
         ORA    A
         JNZ    PRNZ
         MVI    A,SPACE
         CALL   PUTC
         MVI    A,'0'
         JMP    PUTC
PRNZ:    LDA    ASIGN
         ORA    A
         JZ     PRBLANK
         MVI    A,'-'
         CALL   PUTC
         JMP    PRPOS
PRBLANK: MVI    A,SPACE
         CALL   PUTC
PRPOS:   LXI    H,AD+6             ; last non zero digit
         MVI    B,6
PRLAST:  MOV    A,M
         ORA    A
         JNZ    PRSEL
         DCX    H
         DCR    B
         JMP    PRLAST
PRSEL:   MOV    A,B
         STA    PLAST
         LDA    AEXP
         CPI    63
         JC     PRSCI
         CPI    70
         JNC    PRSCI
         CPI    63
         JNZ    PRINT
         MVI    A,'0'              ; 0.ddd
         CALL   PUTC
         MVI    A,'.'
         CALL   PUTC
         MVI    A,1
         STA    PIDX
PRFRAC:  CALL   PRDIG
         LDA    PLAST
         LXI    H,PIDX
         CMP    M
         JNC    PRFRAC
         RET
PRINT:   SUI    63                 ; number of integer digits
         STA    PINT
         MVI    A,1
         STA    PIDX
PRILP:   CALL   PRDIG
         LDA    PINT
         DCR    A
         STA    PINT
         JNZ    PRILP
         LDA    PLAST              ; something after the point ?
         LXI    H,PIDX
         CMP    M
         RC
         MVI    A,'.'
         CALL   PUTC
PRDEC:   CALL   PRDIG
         LDA    PLAST
         LXI    H,PIDX
         CMP    M
         JNC    PRDEC
         RET

PRSCI:   MVI    A,1
         STA    PIDX
         CALL   PRDIG
         LDA    PLAST
         CPI    1
         JZ     PRE
         MVI    A,'.'
         CALL   PUTC
         MVI    A,2
         STA    PIDX
PRSLP:   CALL   PRDIG
         LDA    PLAST
         LXI    H,PIDX
         CMP    M
         JNC    PRSLP
PRE:     MVI    A,'E'
         CALL   PUTC
         LDA    AEXP
         CPI    64
         JC     PRENEG
         SUI    64
         STA    PRTMP
         MVI    A,'+'
         JMP    PRESGN
PRENEG:  MVI    A,64
         LXI    H,AEXP
         SUB    M
         STA    PRTMP
         MVI    A,'-'
PRESGN:  CALL   PUTC
         LDA    PRTMP              ; two digits
         MVI    B,'0'
PRTENS:  CPI    10
         JC     PRUNIT
         SUI    10
         INR    B
         JMP    PRTENS
PRUNIT:  STA    PRTMP
         MOV    A,B
         CALL   PUTC
         LDA    PRTMP
         ADI    '0'
         JMP    PUTC

;  print the digit of index PIDX, then PIDX + 1
PRDIG:   LDA    PIDX
         MOV    E,A
         MVI    D,0
         LXI    H,AD
         DAD    D
         MOV    A,M
         ADI    '0'
         LXI    H,PIDX
         INR    M
         JMP    PUTC
;<CORE
;>INPUT
;----------------------------------------------------------------------
;  INPUT : values are separated by commas, "? " asks for a new line.
;  The last string of a statement takes the rest of the line.
;----------------------------------------------------------------------
INPBEG:  XRA    A                  ; nothing typed yet
         STA    IHAVE
         RET

;  TP = TP + 1 (A is kept)
INCTP:   PUSH   PSW
         LHLD   TP
         INX    H
         SHLD   TP
         POP    PSW
         RET
;  A = the character at TP (Z set at the end of the text)
TPCH:    LHLD   TP
         MOV    A,M
         ORA    A
         RET

;  read a line if needed, TP = the start of the next value
INPFLD:  LDA    IHAVE
         ORA    A
         JNZ    INPF1
         MVI    A,'?'
         CALL   PUTC
         MVI    A,SPACE
         CALL   PUTC
         CALL   GETLINE
         LXI    H,INBUF
         SHLD   IPOS
INPF1:   LHLD   IPOS
         SHLD   TP
INPF2:   CALL   TPCH
         CPI    SPACE
         RNZ
         CALL   INCTP
         JMP    INPF2

;  TP = end of a value : remember whether another one follows
INEXT:   CALL   TPCH
         CPI    ','
         JNZ    INEXT0
         CALL   INCTP
         LHLD   TP
         SHLD   IPOS
         MVI    A,1
         STA    IHAVE
         RET
INEXT0:  XRA    A
         STA    IHAVE
         RET

;  string to [PDST] ; MASK = 1 when other variables follow
INPSTR:  LDA    MASK
         STA    IMORE
         CALL   INPFLD
         LHLD   PDST
         SHLD   SDST
         XRA    A
         STA    CNT
         CALL   TPCH
         CPI    '"'
         JZ     IQUOT
ISRAW:   CALL   TPCH
         JZ     ISDONE
         CPI    ','
         JNZ    ISPUT
         LDA    IMORE
         ORA    A
         JNZ    ISDONE
         MVI    A,','
ISPUT:   CALL   ISADD
         JMP    ISRAW
IQUOT:   CALL   INCTP
IQL:     CALL   TPCH
         JZ     ISDONE
         CPI    '"'
         JZ     IQEND
         CALL   ISADD
         JMP    IQL
IQEND:   CALL   INCTP              ; drop what follows the quote
IQE2:    CALL   TPCH
         JZ     ISDONE
         CPI    ','
         JZ     ISDONE
         CALL   INCTP
         JMP    IQE2
ISDONE:  LHLD   SDST
         LDA    CNT
         MOV    M,A
         JMP    INEXT
;  add the character A to the string and move TP
ISADD:   MOV    B,A
         LDA    CNT
         CPI    SMAX
         JZ     ISADD2             ; string full : the character is dropped
         INR    A
         STA    CNT
         LHLD   SDST
         MOV    E,A
         MVI    D,0
         DAD    D
         MOV    M,B
ISADD2:  JMP    INCTP

;  number to A ; MASK = 1 when other variables follow
INPNUM:  LDA    MASK
         STA    IMORE
INPN1:   CALL   INPFLD
         CALL   PARSE
         CALL   PEEKC              ; what follows the number
         JZ     INPOK
         CPI    ','
         JNZ    INPBAD
INPOK:   LDA    ERRFL
         ORA    A
         JNZ    INPBAD
         JMP    INEXT
INPBAD:  XRA    A
         STA    ERRFL
         STA    IHAVE
         MVI    A,MSGRE-MSGS
         CALL   PRMSG
         CALL   CRLF
         JMP    INPN1

;  VAL : A = the number at the start of the string [PSRC], else 0
SVAL:    LHLD   PSRC
         MOV    A,M
         CPI    128
         JC     SVAL0
         MVI    A,127
SVAL0:   MOV    B,A
         INX    H
         LXI    D,INBUF
         ORA    A
         CNZ    MOVBLK
         XRA    A
         STAX   D
         LXI    H,INBUF
         SHLD   TP
         CALL   PARSE
         LDA    ERRFL
         ORA    A
         RZ
         XRA    A
         STA    ERRFL
         JMP    ACLR

;  read a line into INBUF, zero terminated, with echo
GETLINE: XRA    A
         STA    CNT
GLNEXT:  CALL   CHIN
         CPI    CTRLC
         JZ     GLBRK
         CPI    CR
         JZ     GLEND
         CPI    8
         JZ     GLBACK
         CPI    127
         JZ     GLBACK
         CPI    SPACE
         JC     GLNEXT             ; other control characters
         MOV    B,A
         LDA    CNT
         CPI    127
         JZ     GLNEXT
         LXI    H,INBUF
         MOV    E,A
         MVI    D,0
         DAD    D
         MOV    M,B
         INR    A
         STA    CNT
         MOV    A,B
         CALL   PUTC
         JMP    GLNEXT
GLBRK:   JMP    ERBRK
GLBACK:  LDA    CNT
         ORA    A
         JZ     GLNEXT
         DCR    A
         STA    CNT
         MVI    A,8
         CALL   COUT
         MVI    A,SPACE
         CALL   COUT
         MVI    A,8
         CALL   COUT
         JMP    GLNEXT
GLEND:   LDA    CNT
         MOV    E,A
         MVI    D,0
         LXI    H,INBUF
         DAD    D
         MVI    M,0
         JMP    CRLF

;----------------------------------------------------------------------
;  PARSE : text at TP -> A     [-]123[.456][E[+-]12]
;----------------------------------------------------------------------
PARSE:   CALL   ACLR
         MVI    A,63
         STA    AEXP
         XRA    A
         STA    NSIG
         STA    POINT
         STA    SEEN
         CALL   PEEKC
         CPI    '-'
         JNZ    PALOOP
         MVI    A,80H
         STA    ASIGN
         CALL   INCTP
         CALL   PEEKC
PALOOP:  CALL   TPCH
         CPI    '.'
         JZ     PADOT
         CPI    'E'
         JZ     PAEXP
         SUI    '0'
         CPI    10
         JC     PADIG
         JMP    PAEND              ; not a digit
PADIG:   MOV    B,A                ; B = the digit
         MVI    A,1
         STA    SEEN
         LDA    NSIG
         ORA    A
         JNZ    PASIG
         MOV    A,B
         ORA    A
         JNZ    PASIG
         LDA    POINT              ; leading zero
         ORA    A
         JZ     PANEXT
         LXI    H,AEXP             ; 0.000x : exponent goes down
         DCR    M
         JMP    PANEXT
PASIG:   LDA    POINT
         ORA    A
         JNZ    PASTOR
         LXI    H,AEXP             ; integer digit : exponent goes up
         INR    M
PASTOR:  LDA    NSIG
         CPI    8
         JNC    PANEXT             ; more than 8 digits : dropped
         INR    A
         STA    NSIG
         MOV    E,A
         MVI    D,0
         LXI    H,AD
         DAD    D
         MOV    M,B
PANEXT:  CALL   INCTP
         JMP    PALOOP

PADOT:   LDA    POINT
         ORA    A
         JNZ    PAEND              ; second point
         MVI    A,1
         STA    POINT
         JMP    PANEXT

PAEXP:   CALL   INCTP
         XRA    A
         STA    ESIGN
         STA    EVAL
         CALL   TPCH
         CPI    '+'
         JZ     PAESGN
         CPI    '-'
         JNZ    PAEDIG
         STA    ESIGN
PAESGN:  CALL   INCTP
PAEDIG:  CALL   TPCH
         SUI    '0'
         CPI    10
         JNC    PAEAPP
         MOV    B,A                ; B = the digit
         LDA    EVAL               ; EVAL = EVAL * 10 + digit
         CPI    7                  ; 7x would not fit : error
         JC     PAEMUL
         MVI    A,7
PAEMUL:  MOV    C,A
         ADD    A
         ADD    A
         ADD    C                  ; x5
         ADD    A                  ; x10
         ADD    B
         STA    EVAL
         CPI    65
         JC     PAENXT
         MVI    A,1                ; exponent too big
         STA    ERRFL
         XRA    A
         STA    EVAL
PAENXT:  CALL   INCTP
         JMP    PAEDIG
PAEAPP:  LDA    ESIGN
         CPI    '-'
         JZ     PAENEG
         LDA    AEXP
         LXI    H,EVAL
         ADD    M
         JMP    PAEPUT
PAENEG:  LDA    AEXP
         LXI    H,EVAL
         SUB    M
PAEPUT:  STA    AEXP

PAEND:   LDA    SEEN
         ORA    A
         JZ     PANODIG
         JMP    NORM
PANODIG: MVI    A,1                ; no digit at all
         STA    ERRFL
         JMP    ACLR

;  A = next non blank character at TP (Z set at the end of the text)
PEEKC:   CALL   TPCH
         CPI    SPACE
         JNZ    PKEND
         CALL   INCTP
         JMP    PEEKC
PKEND:   ORA    A
         RET
;<INPUT
;>VM
;----------------------------------------------------------------------
;  Virtual machine of the compact target (basc -t 8080p).
;  The program is a list of operations : one byte (index in VMTAB,
;  times 2) followed by the addresses of the operands.
;----------------------------------------------------------------------
VMLOOP:  LHLD   PIP
         MOV    E,M
         MVI    D,0
         INX    H
         SHLD   PIP
         LXI    H,VMTAB
         DAD    D
         MOV    E,M
         INX    H
         MOV    D,M
         XCHG                      ; HL = the handler
         LXI    D,VMLOOP
         PUSH   D                  ; the handler returns to VMLOOP
         PCHL

;  TPA = the next address (or value) of the program
GETP:    LHLD   PIP
         MOV    E,M
         INX    H
         MOV    D,M
         INX    H
         SHLD   PIP
         XCHG
         SHLD   TPA
         RET
;  MASK = next byte
GETM:    LHLD   PIP
         MOV    A,M
         STA    MASK
         INX    H
         SHLD   PIP
         RET
;  operands : floats into A or B, integers into IA or IB
VFA:     CALL   GETP
         JMP    FLDA
VFB:     CALL   GETP
         JMP    FLDB
VFS:     CALL   GETP
         JMP    FSTA
VFBA:    CALL   VFB
         JMP    VFA
VIA:     CALL   GETP
         MOV    E,M
         INX    H
         MOV    D,M
         XCHG
         SHLD   IA
         RET
VIB:     CALL   GETP
         MOV    E,M
         INX    H
         MOV    D,M
         XCHG
         SHLD   IB
         RET
VIBA:    CALL   VIB
         JMP    VIA
VIS:     CALL   GETP
         XCHG
         LHLD   IA
         XCHG
         MOV    M,E
         INX    H
         MOV    M,D
         RET
VSRC:    CALL   GETP
         SHLD   PSRC
         RET
VDST:    CALL   GETP
         SHLD   PDST
         RET
;  arithmetic : b a d
HFADD:   CALL   VFBA
         CALL   FADD
         JMP    VFS
HFSUB:   CALL   VFBA
         CALL   FSUB
         JMP    VFS
HFMUL:   CALL   VFBA
         CALL   FMUL
         JMP    VFS
HFDIV:   CALL   VFBA
         CALL   FDIV
         JMP    VFS
HIADD:   CALL   VIBA
         CALL   IADD
         JMP    VIS
HISUB:   CALL   VIBA
         CALL   ISUB
         JMP    VIS
HIMUL:   CALL   VIBA
         CALL   IMUL
         JMP    VIS
;  comparisons : mask b a d  (strings : mask a b d)
HFCMP:   CALL   GETM
         CALL   VFBA
         CALL   FCMP
         JMP    CMPEND
HICMP:   CALL   GETM
         CALL   VIBA
         CALL   ICMP
         JMP    CMPEND
HSCMP:   CALL   GETM
         CALL   VSRC
         CALL   VDST
         CALL   SCMP
CMPEND:  LXI    H,MASK
         ANA    M
         JZ     CMPEND1
         MVI    A,0FFH
CMPEND1: STA    IA
         STA    IA+1
         JMP    VIS
HAND:    CALL   VIBA
         LHLD   IA
         XCHG
         LHLD   IB
         MOV    A,H
         ANA    D
         MOV    H,A
         MOV    A,L
         ANA    E
         MOV    L,A
         SHLD   IA
         JMP    VIS
HOR:     CALL   VIBA
         LHLD   IA
         XCHG
         LHLD   IB
         MOV    A,H
         ORA    D
         MOV    H,A
         MOV    A,L
         ORA    E
         MOV    L,A
         SHLD   IA
         JMP    VIS
HNOT:    CALL   VIA
         LHLD   IA
         MOV    A,H
         CMA
         MOV    H,A
         MOV    A,L
         CMA
         MOV    L,A
         SHLD   IA
         JMP    VIS
;  one operand : a d
HFNEG:   CALL   VFA
         CALL   FNEG
         JMP    VFS
HINEG:   CALL   VIA
         CALL   INEG
         JMP    VIS
HIABS:   CALL   VIA
         CALL   IABS
         JMP    VIS
HISGN:   CALL   VIA
         CALL   ISGN
         JMP    VIS
HITOF:   CALL   VIA
         CALL   ITOF
         JMP    VFS
HFTOI:   CALL   VFA
         CALL   FTOI
         JMP    VIS
;  moves : a d
HMOV4:   CALL   VSRC
         CALL   VDST
         MVI    B,4
         JMP    BCOPY
HMOV2:   CALL   VSRC
         CALL   VDST
         MVI    B,2
         JMP    BCOPY
HMOVS:   CALL   VSRC
         CALL   VDST
         JMP    SCOPY
;  arrays : IDX1 i desc, IDX2 i j desc set EA ; then GETx d or PUTx v
HIDX2:   CALL   VIA
         CALL   VIB
         JMP    IDX
HIDX1:   CALL   VIA
IDX:     CALL   GETP
         JMP    ARRADR
EASRC:   LHLD   EA
         SHLD   PSRC
         RET
EADST:   LHLD   EA
         SHLD   PDST
         RET
HGET4:   CALL   VDST
         CALL   EASRC
         MVI    B,4
         JMP    BCOPY
HGET2:   CALL   VDST
         CALL   EASRC
         MVI    B,2
         JMP    BCOPY
HGETS:   CALL   VDST
         CALL   EASRC
         JMP    SCOPY
HPUT4:   CALL   VSRC
         CALL   EADST
         MVI    B,4
         JMP    BCOPY
HPUT2:   CALL   VSRC
         CALL   EADST
         MVI    B,2
         JMP    BCOPY
HPUTS:   CALL   VSRC
         CALL   EADST
         JMP    SCOPY
;  strings
HAPP:    CALL   VSRC
         CALL   VDST
         JMP    SAPP
HSUB:    CALL   VSRC
         CALL   VIA
         CALL   VIB
         CALL   VDST
         JMP    SSUB
HRIGHT:  CALL   VSRC
         CALL   VIB
         CALL   VDST
         JMP    SRIGHT
HLEN:    CALL   VSRC
         CALL   SLENF
         CALL   ITOF
         JMP    VFS
HASC:    CALL   VSRC
         CALL   SASC
         CALL   ITOF
         JMP    VFS
HCHR:    CALL   VIA
         CALL   VDST
         JMP    SCHR
HSTR:    CALL   VFA
         CALL   VDST
         JMP    SSTR
HTRUNC:  CALL   VFA
         CALL   FTRUNC
         JMP    VIS
;  control
HLINE:   CALL   GETP
         SHLD   LINENO
         RET
SETIP:   LHLD   TPA
         SHLD   PIP
         RET
HJMP:    CALL   GETP
         JMP    SETIP
HJZ:     CALL   VIA
         CALL   GETP
         LDA    IA
         LXI    H,IA+1
         ORA    M
         JZ     SETIP
         RET
HJNZ:    CALL   VIA
         CALL   GETP
         LDA    IA
         LXI    H,IA+1
         ORA    M
         JNZ    SETIP
         RET
HBRK:    JMP    CHKBRK
HGOSUB:  CALL   GETP
         CALL   GPUSH
         JMP    SETIP
HRET:    JMP    GRET
HEND:    JMP    RTEND
;  PRINT
HPRF:    CALL   VFA
         JMP    PRFLT
HPRI:    CALL   VIA
         CALL   ITOF
         JMP    PRFLT
HPRS:    CALL   GETP
         JMP    PRSTR
HTAB:    JMP    PRTAB
HCOL:    CALL   VIA
         JMP    PRCOL
HNL:     JMP    CRLF
;<VM
;>VMINPUT
HINP:    CALL   GETP
         CALL   PRSTR
         JMP    INPBEG
HINB:    JMP    INPBEG
HINF:    CALL   GETM
         CALL   INPNUM
         JMP    VFS
HINI:    CALL   GETM
         CALL   INPNUM
         CALL   FTOI
         JMP    VIS
HINS:    CALL   GETM
         CALL   VDST
         JMP    INPSTR
HVAL:    CALL   VSRC
         CALL   SVAL
         JMP    VFS
;<VMINPUT
;>READ
;----------------------------------------------------------------------
;  READ and DATA. The items are strings, one after the other ;
;  $FE : no more items.
;----------------------------------------------------------------------
RESTOR:  LXI    H,DSTART
         SHLD   DPTR
         RET

;  copy the next item to the string [PDST]
SREAD:   LHLD   DPTR
         MOV    A,M
         CPI    0FEH
         JZ     ERDATA
         SHLD   PSRC
         MOV    E,A                ; DPTR = DPTR + length + 1
         MVI    D,0
         INX    H
         DAD    D
         SHLD   DPTR
         JMP    SCOPY
ERDATA:  MVI    A,MSGOD-MSGS
         JMP    RTERR
;<READ
;>VMREAD
HREAD:   CALL   VDST
         JMP    SREAD
HRESTOR: JMP    RESTOR
;<VMREAD
;>ZPMATH
;  variables of the mathematics
FRAC:    DS     3
ACC:     DS     3
DIGSAV:  DS     1
SQEXP:   DS     1
SQPOS:   DS     1
SQDIG:   DS     1
PCOUNT:  DS     1
PNEG:    DS     1
PBASE:   DS     4
PRES:    DS     4
QD:      DS     14
REMD:    DS     9
ROOT:    DS     9
TD:      DS     9
;  trigonometry, logarithms : codes of the functions
FSIN     EQU    98H
FCOS     EQU    99H
FTAN     EQU    9AH
FATN     EQU    9BH
FLOG     EQU    9CH
FEXP     EQU    9DH
;  offsets of the 18 digit work registers in WREG
WX       EQU    0
WY       EQU    18
WT       EQU    36
WS       EQU    54
WR       EQU    72
WU       EQU    90
WMA      EQU    108               ; used by WMUL and WDIV
WZ       EQU    126
WREG:    DS     144
WTMP:    DS     1
WN:      DS     1
WI:      DS     1
WMO:     DS     1                 ; WMUL, WDIV
WMI:     DS     1
WMC:     DS     1
WDST:    DS     1
MRET:    DS     1                 ; 0 : function, 1, 2 : used by ^
MJ:      DS     1
MK:      DS     1
MQ:      DS     1                 ; quadrant
MSC:     DS     1                 ; 0 : sine series, 1 : cosine
MD:      DS     1
MNEG:    DS     1
MINV:    DS     1
MPASS:   DS     1
MNJ      EQU    TD                ; 6 counts, SQR is not running
MPEXP    EQU    QD                ; ^ : the exponent, 4 bytes
;<ZPMATH
;>VMMATH
HPOW:    CALL   VFBA
         CALL   RPOW
         JMP    VFS
HABS:    CALL   VFA
         XRA    A
         STA    ASIGN
         JMP    VFS
HSGN:    CALL   VFA
         CALL   FNSGN
         JMP    VFS
HINT:    CALL   VFA
         CALL   FNINT
         JMP    VFS
HROUND:  CALL   VFA
         CALL   FNROUND
         JMP    VFS
HSQR:    CALL   VFA
         CALL   FNSQR
         JMP    VFS
HRND:    CALL   VFA
         CALL   FNRND
         JMP    VFS
HSIN:    CALL   VFA
         MVI    A,FSIN
         JMP    HMATH
HCOS:    CALL   VFA
         MVI    A,FCOS
         JMP    HMATH
HTAN:    CALL   VFA
         MVI    A,FTAN
         JMP    HMATH
HATN:    CALL   VFA
         MVI    A,FATN
         JMP    HMATH
HLOG:    CALL   VFA
         MVI    A,FLOG
         JMP    HMATH
HEXP:    CALL   VFA
         MVI    A,FEXP
HMATH:   STA    FCODE
         CALL   MATHFN
         JMP    VFS
;<VMMATH
;>MATH
;----------------------------------------------------------------------
;  Mathematics
;  The registers WX ... WZ are 18 digit numbers in WREG, the digit 0 is
;  the most significant.  The primitives W... take the offset of the
;  register A in B and the offset of the register B (or of the constant
;  in a table) in C ; all the registers are lost.
;----------------------------------------------------------------------
;  B = ry, C = rx
WYX      MACRO  ry,rx
         MVI    B,ry
         MVI    C,rx
         ENDM
;  B = ry
WY1      MACRO  ry
         MVI    B,ry
         ENDM

;  INT : the digits after the point are dropped (INT(-8.54) = -8)
FNINT:   LDA    AEXP
         CPI    64
         JC     INTZERO            ; smaller than 1
         CPI    69
         RNC                       ; no digit after the point
         SUI    62                 ; first digit to drop
         MOV    E,A
         MVI    D,0
         LXI    H,AD
         DAD    D
         MVI    A,9
         SUB    E
         MOV    B,A
         XRA    A
INTCLR:  MOV    M,A
         INX    H
         DCR    B
         JNZ    INTCLR
         RET
INTZERO: JMP    ACLR

;  ROUND : nearest integer, a half goes away from zero
;  (add 0.5 with the sign of X, then drop the decimals)
FNROUND: LDA    AEXP
         CPI    69
         RNC                       ; already an integer
         CALL   ATOB               ; B = X
         LDA    ASIGN              ; packed 0.5 with the sign of X
         ORI    3FH
         STA    PNUM
         MVI    A,50H
         STA    PNUM+1
         XRA    A
         STA    PNUM+2
         STA    PNUM+3
         CALL   UNPACK
         CALL   FADD
         JMP    FNINT

;  SGN : -1, 0 or 1
FNSGN:   LDA    AD+1
         ORA    A
         RZ                        ; A is zero
         LDA    ASIGN
         PUSH   PSW
         CALL   ACLR
         MVI    A,1
         STA    AD+1
         MVI    A,64
         STA    AEXP
         POP    PSW
         STA    ASIGN
         RET

;  SQR : exact square root, one digit at a time.
;  The digits of X are taken two by two ; for each pair the odd
;  numbers 20*ROOT+1, 20*ROOT+3 ... are subtracted from the remainder,
;  the number of subtractions is the next digit of the root.
FNSQR:   LDA    AD+1
         ORA    A
         RZ                        ; SQR(0) = 0
         LDA    ASIGN
         ORA    A
         JNZ    ERVAL              ; negative
         LXI    H,QD               ; clear the pairs
         MVI    B,14
         CALL   ZFILL
         LXI    H,REMD             ; clear remainder and root
         MVI    B,9
         CALL   ZFILL
         LXI    H,ROOT
         MVI    B,9
         CALL   ZFILL
         LDA    AEXP               ; odd exponent : first pair is D1 D2
         ANI    1                  ; even exponent : it is 0 D1
         JZ     SQEVEN
         LXI    H,AD+1
         LXI    D,QD
         MVI    B,6
         CALL   MOVBLK
         JMP    SQEXPO
SQEVEN:  LXI    H,AD+1
         LXI    D,QD+1
         MVI    B,6
         CALL   MOVBLK
SQEXPO:  LDA    AEXP               ; exponent of the root : half of it
         ADI    64
         ANI    0FEH
         RAR
         STA    SQEXP
         XRA    A
         STA    SQPOS              ; position of the pair
;        REM = REM * 100 + pair
SQPAIR:  LXI    H,REMD+2
         LXI    D,REMD
         MVI    B,7
         CALL   MOVBLK
         LDA    SQPOS
         MOV    E,A
         MVI    D,0
         LXI    H,QD
         DAD    D
         MOV    A,M
         STA    REMD+7
         INX    H
         MOV    A,M
         STA    REMD+8
;        T = 20 * ROOT + 1
         LXI    H,ROOT+8
         LXI    D,TD+8
         MVI    B,9
         ORA    A
SQDBL:   MOV    A,M                ; the carry of the digit on the right comes in
         ADC    A
         CPI    10
         JC     SQDNC
         SUI    10
         STAX   D
         STC
         JMP    SQDX
SQDNC:   STAX   D
         ORA    A
SQDX:    DCX    H
         DCX    D
         DCR    B
         JNZ    SQDBL
         LXI    H,TD+1
         LXI    D,TD
         MVI    B,8
         CALL   MOVBLK
         MVI    A,1
         STA    TD+8
         XRA    A                  ; the next digit of the root
         STA    SQDIG
SQCMP:   LXI    H,REMD             ; REM >= T ?
         LXI    D,TD
         MVI    B,9
SQCLP:   LDAX   D
         MOV    C,A
         MOV    A,M
         CMP    C
         JNZ    SQNE
         INX    H
         INX    D
         DCR    B
         JNZ    SQCLP
         JMP    SQSUB
SQNE:    JC     SQSTOP
SQSUB:   LXI    H,REMD+8           ; REM = REM - T
         LXI    D,TD+8
         MVI    B,9
         ORA    A
SQSLP:   LDAX   D
         MOV    C,A
         MOV    A,M
         SBB    C
         JNC    SQSPUT
         ADI    10
SQSPUT:  MOV    M,A
         DCX    H
         DCX    D
         DCR    B
         JNZ    SQSLP
         LDA    TD+8               ; T = T + 2
         ADI    2
         LXI    H,TD+8
SQINC:   CPI    10
         JC     SQINCE
         SUI    10
         MOV    M,A
         DCX    H
         MOV    A,M
         INR    A
         JMP    SQINC
SQINCE:  MOV    M,A
         LXI    H,SQDIG
         INR    M
         JMP    SQCMP
SQSTOP:  LXI    H,ROOT+1           ; ROOT = ROOT * 10 + digit
         LXI    D,ROOT
         MVI    B,8
         CALL   MOVBLK
         LDA    SQDIG
         STA    ROOT+8
         LDA    SQPOS
         ADI    2
         STA    SQPOS
         CPI    14                 ; 7 digits : one more for the rounding
         JZ     SQDONE
         JMP    SQPAIR
SQDONE:  CALL   ACLR
         LXI    H,ROOT+2
         LXI    D,AD+1
         MVI    B,7
         CALL   MOVBLK
         LDA    SQEXP
         STA    AEXP
         JMP    NORM

;  RND(x) : 0 <= result < 1. A negative x first sets the seed.
;  SEED = SEED * $010101 + $276D3B (modulo 2 power 24), high byte first
FNRND:   LDA    ASIGN
         ORA    A
         JZ     RNDNEXT
         CALL   PACK
         LDA    PNUM+1
         STA    SEED
         LDA    PNUM+2
         STA    SEED+1
         LDA    PNUM+3
         STA    SEED+2
RNDNEXT: LDA    SEED               ; high byte += middle + low
         LXI    H,SEED+1
         ADD    M
         LXI    H,SEED+2
         ADD    M
         STA    SEED
         LDA    SEED+1             ; middle += low
         LXI    H,SEED+2
         ADD    M
         STA    SEED+1
         LDA    SEED
         ACI    0
         STA    SEED
         LDA    SEED+2             ; add the constant
         ADI    3BH
         STA    SEED+2
         LDA    SEED+1
         ACI    6DH
         STA    SEED+1
         LDA    SEED
         ACI    27H
         STA    SEED
;        6 decimal digits of SEED / 2 power 24
         LHLD   SEED
         SHLD   FRAC
         LDA    SEED+2
         STA    FRAC+2
         CALL   ACLR
         MVI    A,1                ; digit index
         STA    PIDX
RNDDIG:  XRA    A                  ; ACC = FRAC * 10, DIGSAV = overflow
         STA    ACC
         STA    ACC+1
         STA    ACC+2
         STA    DIGSAV
         MVI    A,10
         STA    COUNT
RNDADD:  LDA    ACC+2
         LXI    H,FRAC+2
         ADD    M
         STA    ACC+2
         LDA    ACC+1
         LXI    H,FRAC+1
         ADC    M
         STA    ACC+1
         LDA    ACC
         LXI    H,FRAC
         ADC    M
         STA    ACC
         JNC    RNDNOC
         LXI    H,DIGSAV
         INR    M
RNDNOC:  LXI    H,COUNT
         DCR    M
         JNZ    RNDADD
         LHLD   ACC
         SHLD   FRAC
         LDA    ACC+2
         STA    FRAC+2
         LDA    PIDX
         MOV    E,A
         MVI    D,0
         LXI    H,AD
         DAD    D
         LDA    DIGSAV
         MOV    M,A
         LXI    H,PIDX
         INR    M
         MOV    A,M
         CPI    7
         JNZ    RNDDIG
         MVI    A,63
         STA    AEXP
         JMP    NORM

;  A ^ B : the exponent must be an integer
RPOW:    XRA    A
         STA    PCOUNT
         STA    PNEG
         LDA    BD+1
         ORA    A
         JZ     PWGO               ; B = 0 : the result is 1
         LDA    BEXP
         CPI    64
         JC     POWF               ; smaller than 1
         CPI    70
         JNC    PWINT              ; no digit after the point
         SUI    62                 ; first digit after the point
         MOV    E,A
         MVI    D,0
         LXI    H,BD
         DAD    D
         MVI    A,9
         SUB    E
         MOV    B,A
PWSCAN:  MOV    A,M
         ORA    A
         JNZ    POWF               ; not an integer
         INX    H
         DCR    B
         JNZ    PWSCAN
PWINT:   LDA    BEXP
         CPI    67
         JNC    PWERR              ; more than 3 digits
         SUI    63                 ; number of integer digits
         STA    PINT
         LXI    H,BD+1
PWDIG:   LDA    PCOUNT             ; PCOUNT = PCOUNT * 10 + digit
         CPI    26
         JNC    PWERR
         MOV    C,A
         ADD    A
         ADD    A
         ADD    C                  ; x5
         ADD    A                  ; x10
         ADD    M
         STA    PCOUNT
         INX    H
         LDA    PINT
         DCR    A
         STA    PINT
         JNZ    PWDIG
         LDA    BEXP               ; no digit may follow : 71 - BEXP of them
         CMA
         ADI    72
         MOV    B,A
PWFRAC:  MOV    A,M
         ORA    A
         JNZ    PWVAL
         INX    H
         DCR    B
         JNZ    PWFRAC
         LDA    BSIGN
         STA    PNEG
PWGO:    CALL   PACK               ; keep the base
         LXI    H,PNUM
         LXI    D,PBASE
         MVI    B,4
         CALL   MOVBLK
         CALL   PWONE              ; A = 1
         CALL   PWSAVE
PWLOOP:  LDA    PCOUNT
         ORA    A
         JZ     PWDONE
         DCR    A
         STA    PCOUNT
         LXI    H,PBASE
         LXI    D,PNUM
         MVI    B,4
         CALL   MOVBLK
         CALL   UNPACK
         CALL   ATOB               ; B = base
         CALL   PWLOAD             ; A = result
         CALL   FMUL
         LDA    ERRFL
         ORA    A
         JNZ    PWERR
         CALL   PWSAVE
         JMP    PWLOOP
PWDONE:  LDA    PNEG
         ORA    A
         JZ     PWRES
         CALL   PWLOAD             ; 1 / result
         CALL   ATOB
         CALL   PWONE
         JMP    FDIV
PWRES:   JMP    PWLOAD
PWVAL:   JMP    ERVAL
PWERR:   JMP    ERMATH
POWF:    JMP    POWFX              ; not an integer exponent

PWONE:   CALL   ACLR
         MVI    A,1
         STA    AD+1
         MVI    A,64
         STA    AEXP
         RET
PWSAVE:  CALL   PACK
         LXI    H,PNUM
         LXI    D,PRES
         MVI    B,4
         JMP    MOVBLK
PWLOAD:  LXI    H,PRES
         LXI    D,PNUM
         MVI    B,4
         CALL   MOVBLK
         JMP    UNPACK
;----------------------------------------------------------------------
;  18 digit registers
;----------------------------------------------------------------------
;  HL = the digits of the register B, DE = the digits of the register C
WPTRS:   LXI    H,WREG
         MOV    E,B
         MVI    D,0
         DAD    D
         PUSH   H
         LXI    H,WREG
         MOV    E,C
         DAD    D
         POP    D
         XCHG
         RET

;  HL = the last digits of the registers B and C, DE = the same for C
WPEND:   CALL   WPTRS
         LXI    B,17
         DAD    B
         XCHG
         DAD    B
         XCHG
         RET

;  A = 0
WCLR:    LXI    H,WREG
         MOV    E,B
         MVI    D,0
         DAD    D
         MVI    C,18
         XRA    A
WCLRL:   MOV    M,A
         INX    H
         DCR    C
         JNZ    WCLRL
         RET

;  A = B
WCPY:    CALL   WPTRS
         XCHG                      ; HL = source, DE = destination
         MVI    B,18
         JMP    MOVBLK

;  A = A + B
WADD:    CALL   WPEND
         MVI    B,18
         XRA    A
WADDL:   LDAX   D
         ADC    M
         CPI    10
         JC     WADDN
         SUI    10
         MOV    M,A
         STC
         JMP    WADDX
WADDN:   MOV    M,A
         ORA    A
WADDX:   DCX    H
         DCX    D
         DCR    B
         JNZ    WADDL
         RET

;  A = A - B (A >= B)
WSUB:    CALL   WPEND
         MVI    B,18
         ORA    A
WSUBL:   LDAX   D
         MOV    C,A
         MOV    A,M
         SBB    C
         JNC    WSUBS
         ADI    10
WSUBS:   MOV    M,A
         DCX    H
         DCX    D
         DCR    B
         JNZ    WSUBL
         RET

;  compare A with B : carry = lower, Z = equal, else higher
WCMP:    CALL   WPTRS
         MVI    B,18
WCMPL:   LDAX   D
         MOV    C,A
         MOV    A,M
         CMP    C
         RNZ
         INX    H
         INX    D
         DCR    B
         JNZ    WCMPL
         RET

;  Z = 1 when A = 0
WTSTZ:   LXI    H,WREG
         MOV    E,B
         MVI    D,0
         DAD    D
         MVI    C,18
WTSTL:   MOV    A,M
         ORA    A
         RNZ
         INX    H
         DCR    C
         JNZ    WTSTL
         RET

;  A = B shifted WN places to the right (A may be B)
WSHR:    CALL   WPEND
         LDA    WN
         MOV    C,A
         MVI    B,0
         MOV    A,E                ; DE = DE - WN
         SUB    C
         MOV    E,A
         MOV    A,D
         SBB    B
         MOV    D,A
         MVI    A,18
         SUB    C
         JZ     WSHRZ0
         MOV    B,A                ; the digits that stay
WSHRL:   LDAX   D
         MOV    M,A
         DCX    H
         DCX    D
         DCR    B
         JNZ    WSHRL
WSHRZ0:  MOV    A,C
         ORA    A
         RZ
         MOV    B,C
         XRA    A
WSHRZ:   MOV    M,A
         DCX    H
         DCR    B
         JNZ    WSHRZ
         RET

;  A = A * 10
WSHL:    LXI    H,WREG
         MOV    E,B
         MVI    D,0
         DAD    D
         MVI    C,17
WSHLL:   INX    H
         MOV    A,M
         DCX    H
         MOV    M,A
         INX    H
         DCR    C
         JNZ    WSHLL
         MVI    M,0
         RET

;  A = A / WN, WN from 1 to 25
WDIVI:   LXI    H,WREG
         MOV    E,B
         MVI    D,0
         DAD    D
         LDA    WN
         MOV    D,A
         MVI    B,18
         MVI    C,0                ; remainder
WDVL:    MOV    A,C                ; remainder * 10 + digit
         ADD    A
         MOV    E,A
         ADD    A
         ADD    A
         ADD    E
         ADD    M
         MVI    C,0                ; quotient digit
WDVS:    CMP    D
         JC     WDVP
         SUB    D
         INR    C
         JMP    WDVS
WDVP:    MOV    E,A                ; the new remainder
         MOV    M,C
         MOV    C,E
         INX    H
         DCR    B
         JNZ    WDVL
         RET

;  A = A * B, B < 10 : 13 digits of the multiplier
WMUL:    MOV    A,B
         STA    WDST
         MOV    A,C
         STA    WMO
         MVI    B,WMA              ; multiplicand
         LDA    WDST
         MOV    C,A
         CALL   WCPY
         LDA    WDST
         MOV    B,A
         CALL   WCLR
         MVI    A,1
         STA    WN
         MVI    A,17               ; digit of the multiplier
         STA    WMI
WMULD:   LDA    WDST               ; product = product / 10
         MOV    B,A
         MOV    C,A
         CALL   WSHR
         LDA    WMO
         LXI    H,WMI
         ADD    M
         MOV    E,A
         MVI    D,0
         LXI    H,WREG
         DAD    D
         MOV    A,M
         STA    WMC
WMULR:   LDA    WMC
         ORA    A
         JZ     WMULN
         DCR    A
         STA    WMC
         LDA    WDST
         MOV    B,A
         MVI    C,WMA
         CALL   WADD
         JMP    WMULR
WMULN:   LDA    WMI
         DCR    A
         STA    WMI
         CPI    4                  ; the units digit is number 5
         JNZ    WMULD
         RET

;  A = A / B, the quotient must be less than 10
WDIV:    MOV    A,B
         STA    WDST
         MOV    A,C
         STA    WMO
         MVI    B,WMA              ; quotient
         CALL   WCLR
         MVI    A,5
         STA    WMI
WDIVD:   XRA    A
         STA    WMC
WDIVS:   LDA    WDST
         MOV    B,A
         LDA    WMO
         MOV    C,A
         CALL   WCMP
         JC     WDIVN
         LDA    WDST
         MOV    B,A
         LDA    WMO
         MOV    C,A
         CALL   WSUB
         LXI    H,WMC
         INR    M
         JMP    WDIVS
WDIVN:   LDA    WMI
         ADI    WMA
         MOV    E,A
         MVI    D,0
         LXI    H,WREG
         DAD    D
         LDA    WMC
         MOV    M,A
         LDA    WDST
         MOV    B,A
         CALL   WSHL
         LXI    H,WMI
         INR    M
         MOV    A,M
         CPI    18
         JNZ    WDIVD
         LDA    WDST
         MOV    B,A
         MVI    C,WMA
         JMP    WCPY

;  A = constant at offset C of LNTAB, ATTAB, TPTAB
WLDLN:   LXI    H,LNTAB
         JMP    WLDT
WLDAT:   LXI    H,ATTAB
         JMP    WLDT
WLDTP:   LXI    H,TPTAB
WLDT:    MOV    E,C
         MVI    D,0
         DAD    D
         PUSH   H
         LXI    H,WREG
         MOV    E,B
         DAD    D
         XCHG
         POP    H
         MVI    B,18
         JMP    MOVBLK

;  C = 18 * MJ
MUL18:   LDA    MJ
         ADD    A
         MOV    E,A
         ADD    A
         ADD    A
         ADD    A
         ADD    E
         MOV    C,A
         RET

;  B = the register A, A = |A|, A < 1E6
FTOW:    MOV    A,B
         STA    WDST
         CALL   WCLR
         MVI    A,68               ; WN + k = place of the digit k
         LXI    H,AEXP
         SUB    M
         STA    WN
         MVI    C,1
FTOWL:   LDA    WN
         ADD    C
         CPI    18                 ; outside : too small
         JNC    FTOWN
         LXI    H,WDST
         ADD    M
         MOV    E,A
         MVI    D,0
         LXI    H,WREG
         DAD    D
         PUSH   H
         MOV    E,C
         LXI    H,AD
         DAD    D
         MOV    A,M
         POP    H
         MOV    M,A
FTOWN:   INR    C
         MOV    A,C
         CPI    7
         JNZ    FTOWL
         RET

;  A = register B, rounded to 6 digits, positive
WTOF:    MOV    A,B
         STA    WDST
         CALL   ACLR
         XRA    A                  ; first non zero digit
         STA    WN
WTOFS:   LDA    WN
         LXI    H,WDST
         ADD    M
         MOV    E,A
         MVI    D,0
         LXI    H,WREG
         DAD    D
         MOV    A,M
         ORA    A
         JNZ    WTOFF
         LXI    H,WN
         INR    M
         MOV    A,M
         CPI    18
         JNZ    WTOFS
         RET                       ; zero
WTOFF:   MVI    A,69
         LXI    H,WN
         SUB    M
         STA    AEXP
         MVI    C,1                ; 6 digits and one to round
WTOFC:   MOV    A,C
         LXI    H,WN
         ADD    M
         DCR    A
         CPI    18
         JNC    WTOFE
         LXI    H,WDST
         ADD    M
         MOV    E,A
         MVI    D,0
         LXI    H,WREG
         DAD    D
         MOV    A,M
         MOV    E,C
         LXI    H,AD
         DAD    D
         MOV    M,A
WTOFE:   INR    C
         MOV    A,C
         CPI    8
         JNZ    WTOFC
         JMP    NORM

;  the argument is in A
MATHFN:  XRA    A
         STA    MRET
         STA    MPASS
         LDA    ASIGN
         STA    MNEG
         LDA    FCODE
         CPI    FEXP
         JZ     MEXP
         CPI    FLOG
         JZ     MLOG
         CPI    FCOS
         JZ     MCOS
;        SIN TAN ATN : x itself when it is very small
         LDA    AD+1
         ORA    A
         RZ
         LDA    AEXP
         CPI    61
         RC
         LDA    FCODE
         CPI    FATN
         JNZ    MTRIG
         JMP    MATN

MCOS:    LDA    AD+1
         ORA    A
         JZ     MONE
         LDA    AEXP
         CPI    61
         JNC    MTRIG
MONE:    JMP    PWONE

;  WX = |x| modulo 2 pi, then the quadrant
MTRIG:   LDA    AEXP
         CPI    70                 ; 1000000 and more : no digit left
         JC     MTR1
         JMP    ERVAL
MTR1:    WY1    WX
         CALL   FTOW
         MVI    A,4                ; 2 pi * 10000, then * 1000 ...
         STA    MK
MRED:    MVI    B,WT
         LDA    MK
         MOV    C,A
         CALL   WLDTP
MREDS:   WYX    WX,WT
         CALL   WCMP
         JC     MREDN
         WYX    WX,WT
         CALL   WSUB
         JMP    MREDS
MREDN:   LDA    MK
         DCR    A
         STA    MK
         JP     MRED
         WYX    WT,108             ; pi / 2
         CALL   WLDAT
         XRA    A
         STA    MQ
MQUAD:   WYX    WX,WT
         CALL   WCMP
         JC     MQDONE
         WYX    WX,WT
         CALL   WSUB
         LXI    H,MQ
         INR    M
         JMP    MQUAD
MQDONE:  LDA    FCODE              ; COS(x) = SIN(x + pi / 2)
         CPI    FCOS
         JNZ    MOCT
         LXI    H,MQ
         INR    M
         XRA    A                  ; and COS(-x) = COS(x)
         STA    MNEG
MOCT:    LDA    MQ                 ; in the odd quadrants SIN <-> COS
         ANI    1
         STA    MSC                ; series used : 0 sine, 1 cosine
         WYX    WT,0               ; above pi / 4 : use pi / 2 - x
         CALL   WLDAT              ; pi / 4
         WYX    WX,WT
         CALL   WCMP
         JC     MSIGN
         JZ     MSIGN
         WYX    WT,108
         CALL   WLDAT
         WYX    WT,WX
         CALL   WSUB
         WYX    WX,WT
         CALL   WCPY
         LDA    MSC
         XRI    1
         STA    MSC
MSIGN:   WYX    WR,WX              ; WR = x
         CALL   WCPY
         WYX    WU,WX              ; WU = x * x
         CALL   WCPY
         WYX    WU,WR
         CALL   WMUL
;        sine, cosine : negative in the quadrants 2 and 3
;        tangent      : negative in the quadrants 1 and 3
         LDA    MQ
         ANI    2
         STA    WTMP
         LDA    FCODE
         CPI    FTAN
         JNZ    MSNEG
         LDA    MQ
         ANI    1
         STA    WTMP
MSNEG:   LDA    WTMP
         ORA    A
         JZ     MSER
         LDA    MNEG
         XRI    80H
         STA    MNEG
;        WS = sum, WT = term of the series
MSER:    LDA    MSC
         ORA    A
         JZ     MSSIN
         WY1    WT                 ; cosine : first term 1
         CALL   WCLR
         MVI    A,1
         STA    WREG+WT+5
         MVI    A,1                ; then / (1 * 2), / (3 * 4) ...
         JMP    MSGO
MSSIN:   WYX    WT,WR              ; sine : first term x
         CALL   WCPY
         MVI    A,2                ; then / (2 * 3), / (4 * 5) ...
MSGO:    STA    MD
         WYX    WS,WT
         CALL   WCPY
         XRA    A                  ; 0 : subtract the next term
         STA    MK
MSLOOP:  WYX    WT,WU
         CALL   WMUL
         LDA    MD
         STA    WN
         WY1    WT
         CALL   WDIVI
         LDA    MD
         INR    A
         STA    WN
         WY1    WT
         CALL   WDIVI
         WY1    WT
         CALL   WTSTZ
         JZ     MSEND
         WYX    WS,WT
         LDA    MK
         ORA    A
         JNZ    MSADD
         CALL   WSUB
         JMP    MSNEXT
MSADD:   CALL   WADD
MSNEXT:  LDA    MK
         XRI    1
         STA    MK
         LDA    MD
         ADI    2
         STA    MD
         JMP    MSLOOP
MSEND:   LDA    FCODE
         CPI    FTAN
         JZ     MTAN
         WY1    WS
         CALL   WTOF
         JMP    MFIN
;        TAN : first the sine or cosine of the denominator
MTAN:    LDA    MPASS
         ORA    A
         JNZ    MTAN2
         MVI    A,1
         STA    MPASS
         WYX    WZ,WS              ; keep the first one
         CALL   WCPY
         LDA    MSC                ; and compute the other one
         XRI    1
         STA    MSC
         JMP    MSER
;        WZ = the series asked first, WS = the other one
MTAN2:   WY1    WS
         CALL   WTOF
         CALL   ATOB               ; B = divisor
         WY1    WZ
         CALL   WTOF
         CALL   FDIV
         LDA    ERRFL
         ORA    A
         JNZ    ERMATH
         JMP    MFIN

;        give A the sign MNEG, unless it is zero
MFIN:    LDA    AD+1
         ORA    A
         RZ
         LDA    MNEG
         STA    ASIGN
         RET

;  ATN : rotate (WX, WY) = (1, x) down to angle 0, sum the angles
MATN:    XRA    A
         STA    MINV
         STA    ASIGN
         LDA    AEXP
         CPI    64
         JC     MATSM
         CALL   ATOB               ; x >= 1 : use 1 / x
         CALL   PWONE
         CALL   FDIV
         MVI    A,1
         STA    MINV
MATSM:   WY1    WY
         CALL   FTOW
         WY1    WX
         CALL   WCLR
         MVI    A,1
         STA    WREG+WX+5
         WY1    WS                 ; the angle
         CALL   WCLR
         XRA    A
         STA    MJ
MATJ:    LDA    MJ                 ; WT = X * 10^-j
         STA    WN
         WYX    WT,WX
         CALL   WSHR
         WYX    WY,WT
         CALL   WCMP
         JC     MATNX
         LDA    MJ                 ; WU = Y * 10^-j
         STA    WN
         WYX    WU,WY
         CALL   WSHR
         WYX    WY,WT
         CALL   WSUB
         WYX    WX,WU
         CALL   WADD
         CALL   MUL18              ; angle = angle + atan(10^-j)
         MVI    B,WT
         CALL   WLDAT
         WYX    WS,WT
         CALL   WADD
         JMP    MATJ
MATNX:   LXI    H,MJ
         INR    M
         MOV    A,M
         CPI    6
         JZ     MATEND
         JMP    MATJ
MATEND:  WYX    WY,WX              ; what is left is Y / X
         CALL   WDIV
         WYX    WS,WY
         CALL   WADD
         LDA    MINV
         ORA    A
         JZ     MATOUT
         WYX    WT,108             ; pi / 2 - angle
         CALL   WLDAT
         WYX    WT,WS
         CALL   WSUB
         WYX    WS,WT
         CALL   WCPY
MATOUT:  WY1    WS
         CALL   WTOF
         JMP    MFIN

;  LOG : x = m * 10^e. m is multiplied by (1 + 10^-j) up to 10
MLOG:    LDA    AD+1
         ORA    A
         JZ     ERVAL
         LDA    ASIGN
         ORA    A
         JNZ    ERVAL
         LDA    AEXP
         STA    MQ                 ; e + 64
         MVI    A,64               ; A = m
         STA    AEXP
         WY1    WY
         CALL   FTOW
         WY1    WS                 ; ln m = 0 when m = 1
         CALL   WCLR
         WY1    WT
         CALL   WCLR
         MVI    A,1
         STA    WREG+WT+5
         WYX    WY,WT
         CALL   WCMP
         JZ     MLEXP
         WYX    WS,108             ; WS = ln 10
         CALL   WLDLN
         WY1    WZ                 ; WZ = 10
         CALL   WCLR
         MVI    A,1
         STA    WREG+WZ+4
         XRA    A
         STA    MJ
MLJ:     LDA    MJ                 ; WT = y * (1 + 10^-j)
         STA    WN
         WYX    WT,WY
         CALL   WSHR
         WYX    WT,WY
         CALL   WADD
         WYX    WT,WZ
         CALL   WCMP
         JZ     MLOK
         JNC    MLNX
MLOK:    WYX    WY,WT
         CALL   WCPY
         CALL   MUL18
         MVI    B,WT
         CALL   WLDLN
         WYX    WS,WT
         CALL   WSUB
         JMP    MLJ
MLNX:    LXI    H,MJ
         INR    M
         MOV    A,M
         CPI    6
         JZ     MLREST
         JMP    MLJ
MLREST:  WYX    WZ,WY              ; what is left : (10 - y) / 10
         CALL   WSUB
         MVI    A,1
         STA    WN
         WYX    WZ,WZ
         CALL   WSHR
         WYX    WS,WZ
         CALL   WSUB
;        add e * ln 10
MLEXP:   WYX    WT,108
         CALL   WLDLN
         WY1    WX                 ; |e| * ln 10
         CALL   WCLR
         XRA    A
         STA    MNEG
         LDA    MQ
         SUI    64
         STA    MK
         LDA    MQ
         CPI    64
         JNC    MLEMUL
         MVI    A,64
         LXI    H,MQ
         SUB    M
         STA    MK
         MVI    A,80H
         STA    MNEG
MLEMUL:  LDA    MK
         ORA    A
         JZ     MLESUM
         DCR    A
         STA    MK
         WYX    WX,WT
         CALL   WADD
         JMP    MLEMUL
MLESUM:  LDA    MNEG
         ORA    A
         JNZ    MLENEG
         WYX    WS,WX
         CALL   WADD
         JMP    MLOUT
MLENEG:  WYX    WX,WS              ; - (|e| * ln 10 - ln m)
         CALL   WSUB
         WYX    WS,WX
         CALL   WCPY
MLOUT:   LDA    MRET
         CPI    1
         JZ     PWMUL
         WY1    WS
         CALL   WTOF
         JMP    MFIN

;  ^ : WS = |LOG(A)|, with all its digits. WX = WS * |B|
PWMUL:   LXI    H,MPEXP
         LXI    D,PNUM
         MVI    B,4
         CALL   MOVBLK
         CALL   UNPACK             ; A = B
         LDA    ASIGN
         LXI    H,MNEG
         XRA    M
         STA    MNEG               ; sign of the product
         LDA    AEXP
         STA    MK
         WY1    WX
         CALL   WCLR
PWMUP:   LDA    MK                 ; WS = WS * 10^e
         CPI    65
         JC     PWMDN
         SUI    1
         STA    MK
         LDA    WREG+WS            ; no room left : too big anyway
         ORA    A
         JNZ    MEBIG
         WY1    WS
         CALL   WSHL
         JMP    PWMUP
PWMDN:   LDA    MK
         CPI    64
         JNC    PWMGO
         INR    A
         STA    MK
         MVI    A,1
         STA    WN
         WYX    WS,WS
         CALL   WSHR
         JMP    PWMDN
PWMGO:   MVI    A,1                ; the 6 digits of B
         STA    MJ
PWMDIG:  LDA    MJ
         MOV    E,A
         MVI    D,0
         LXI    H,AD
         DAD    D
         MOV    A,M
         STA    MK
PWMADD:  LDA    MK
         ORA    A
         JZ     PWMNX
         DCR    A
         STA    MK
         WYX    WX,WS
         CALL   WADD
         JMP    PWMADD
PWMNX:   MVI    A,1
         STA    WN
         WYX    WS,WS
         CALL   WSHR
         LXI    H,MJ
         INR    M
         MOV    A,M
         CPI    7
         JNZ    PWMDIG
         MVI    A,2
         STA    MRET
         LDA    WREG+WX            ; 1000 and more
         LXI    H,WREG+WX+1
         ORA    M
         INX    H
         ORA    M
         JNZ    MEBIG
         JMP    MEXPW

;  EXP : |x| = k * ln 10 + r
MEXP:    LDA    AD+1
         ORA    A
         JZ     MEONE
         LDA    AEXP
         CPI    67
         JNC    MEBIG              ; 1000 and more
         WY1    WX
         CALL   FTOW
MEXPW:   WYX    WT,108             ; 100 * ln 10
         CALL   WLDLN
         WY1    WT
         CALL   WSHL
         WY1    WT
         CALL   WSHL
         XRA    A
         STA    MK                 ; k
         STA    MJ                 ; 0, 1, 2 : hundreds, tens, units
MEKS:    WYX    WX,WT
         CALL   WCMP
         JC     MEKN
         WYX    WX,WT
         CALL   WSUB
         LDA    MJ
         ORA    A
         JZ     MEK100
         CPI    1
         JZ     MEK10
         MVI    A,1
         JMP    MEKADD
MEK100:  MVI    A,100
         JMP    MEKADD
MEK10:   MVI    A,10
MEKADD:  LXI    H,MK
         ADD    M
         STA    MK
         CPI    151
         JNC    MEBIG
         JMP    MEKS
MEKN:    MVI    A,1
         STA    WN
         WYX    WT,WT
         CALL   WSHR
         LXI    H,MJ
         INR    M
         MOV    A,M
         CPI    3
         JNZ    MEKS
         LDA    MNEG               ; e^-x = 10^-(k+1) * e^(ln 10 - r)
         ORA    A
         JZ     MEDIG
         WY1    WX
         CALL   WTSTZ
         JZ     MEDIG
         LXI    H,MK
         INR    M
         WYX    WT,108
         CALL   WLDLN
         WYX    WT,WX
         CALL   WSUB
         WYX    WX,WT
         CALL   WCPY
;        r = sum of nj * ln(1 + 10^-j) + rest
MEDIG:   XRA    A
         STA    MJ
MEDJ:    LDA    MJ
         MOV    E,A
         MVI    D,0
         LXI    H,MNJ
         DAD    D
         MVI    M,0
         CALL   MUL18
         MVI    B,WT
         CALL   WLDLN
MEDS:    WYX    WX,WT
         CALL   WCMP
         JC     MEDN
         WYX    WX,WT
         CALL   WSUB
         LDA    MJ
         MOV    E,A
         MVI    D,0
         LXI    H,MNJ
         DAD    D
         INR    M
         JMP    MEDS
MEDN:    LXI    H,MJ
         INR    M
         MOV    A,M
         CPI    6
         JNZ    MEDJ
         LDA    WREG+WX+5          ; y = 1 + rest
         INR    A
         STA    WREG+WX+5
         XRA    A
         STA    MJ
MEMJ:    LDA    MJ                 ; then y = y * (1 + 10^-j), nj times
         MOV    E,A
         MVI    D,0
         LXI    H,MNJ
         DAD    D
         MOV    A,M
         ORA    A
         JZ     MEMN
         DCR    M
         LDA    MJ
         STA    WN
         WYX    WT,WX
         CALL   WSHR
         WYX    WX,WT
         CALL   WADD
         JMP    MEMJ
MEMN:    LXI    H,MJ
         INR    M
         MOV    A,M
         CPI    6
         JNZ    MEMJ
         WY1    WX
         CALL   WTOF
;        add k to the exponent, or subtract it
         LDA    MNEG
         ORA    A
         JZ     MEPOS
         LDA    AEXP
         LXI    H,MK
         CMP    M
         JC     MEZERO
         SUB    M
         STA    AEXP
         RET
MEPOS:   LDA    MK
         CPI    65
         JNC    MEERR
         LXI    H,AEXP
         ADD    M
         CPI    128
         JNC    MEERR
         STA    AEXP
         RET
MEERR:   JMP    ERMATH
MEBIG:   LDA    MNEG
         ORA    A
         JNZ    MEZERO
         JMP    ERMATH
MEZERO:  JMP    ACLR
MEONE:   JMP    PWONE

;  A ^ B with B not an integer : EXP(B * LOG(A)), A must be positive
POWFX:   LDA    AD+1
         ORA    A
         JNZ    POWF1
         LDA    BSIGN              ; 0 ^ B = 0 for B > 0
         ORA    A
         JNZ    POWFV
         RET
POWFV:   JMP    ERVAL
POWF1:   LDA    ASIGN
         ORA    A
         JNZ    POWFV
         CALL   PACK               ; keep A
         LXI    H,PNUM
         LXI    D,PBASE
         MVI    B,4
         CALL   MOVBLK
         CALL   BTOA
         CALL   PACK               ; keep B
         LXI    H,PNUM
         LXI    D,MPEXP
         MVI    B,4
         CALL   MOVBLK
         LXI    H,PBASE
         LXI    D,PNUM
         MVI    B,4
         CALL   MOVBLK
         CALL   UNPACK
         MVI    A,1
         STA    MRET
         JMP    MLOG

;  ln(1 + 10^-0), ... ln(1 + 10^-5), ln 10
LNTAB:    DB      0,0,0,0,0,0,6,9,3,1,4,7,1,8,0,5,6,0
         DB     0,0,0,0,0,0,0,9,5,3,1,0,1,7,9,8,0,4
         DB     0,0,0,0,0,0,0,0,9,9,5,0,3,3,0,8,5,3
         DB     0,0,0,0,0,0,0,0,0,9,9,9,5,0,0,3,3,3
         DB     0,0,0,0,0,0,0,0,0,0,9,9,9,9,5,0,0,0
         DB     0,0,0,0,0,0,0,0,0,0,0,9,9,9,9,9,5,0
         DB     0,0,0,0,0,2,3,0,2,5,8,5,0,9,2,9,9,4
;  atan(10^-0), ... atan(10^-5), pi / 2
ATTAB:    DB      0,0,0,0,0,0,7,8,5,3,9,8,1,6,3,3,9,7
         DB     0,0,0,0,0,0,0,9,9,6,6,8,6,5,2,4,9,1
         DB     0,0,0,0,0,0,0,0,9,9,9,9,6,6,6,6,8,7
         DB     0,0,0,0,0,0,0,0,0,9,9,9,9,9,9,6,6,7
         DB     0,0,0,0,0,0,0,0,0,1,0,0,0,0,0,0,0,0
         DB     0,0,0,0,0,0,0,0,0,0,1,0,0,0,0,0,0,0
         DB     0,0,0,0,0,1,5,7,0,7,9,6,3,2,6,7,9,5
;  2 pi : 5 zeros, then 17 digits, read from any of the first places
TPTAB:    DB      0,0,0,0,0,6,2,8,3,1,8
         DB     5,3,0,7,1,7,9,5,8,6,5
;<MATH
