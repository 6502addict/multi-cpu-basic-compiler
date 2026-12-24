*  rt6800.asm : runtime library of the programs compiled by basc -t 6800.
*  basc writes this file in front of the compiled program ; the sections
*  between *>NAME and *<NAME are copied when needed. Assemble with as68.
*  Unlicense : free for all.
*
*  Same data formats as the 2650 runtime :
*    floating point : 4 bytes packed BCD in memory, 6 digits
*      byte 0 = sign (bit 7) and exponent (64 = units), then 6 digits.
*      A = first operand and result, B = second operand : one digit per
*      byte, in the zero page (ASIGN AEXP AD0..AD8, BSIGN BEXP BD0..BD8).
*    integers : 2 bytes, high byte first, operands IA and IB, result IA.
*    strings : length byte, then the characters (255 at most).
*  A memory address is given in the X register.
*  A comparison returns A = 1 (less), 2 (equal) or 4 (greater).
*
*>ZP
*======================================================================
*  Variables of the runtime : the zero page, from $10
*======================================================================
         ORG     $0010
ASIGN    RMB     1
AEXP     RMB     1
AD       RMB     9
BSIGN    RMB     1
BEXP     RMB     1
BD       RMB     9
PD       RMB     14
PNUM     RMB     4
ERRFL    RMB     1
COUNT    RMB     1
STICKY   RMB     1
PRTMP    RMB     1
COL      RMB     1
CHSAV    RMB     1
SLEN     RMB     1
SLEN2    RMB     1
CNT      RMB     1
TOSTR    RMB     1
SIGN     RMB     1
MCNT     RMB     1
NDIG     RMB     1
PIDX     RMB     1
PLAST    RMB     1
PINT     RMB     1
PCNT     RMB     1
MASK     RMB     1
IHAVE    RMB     1
IMORE    RMB     1
NSIG     RMB     1
POINT    RMB     1
SEEN     RMB     1
ESIGN    RMB     1
EVAL     RMB     1
FCODE    RMB     1
WRAP     RMB     1                 not 0 : integers wrap around instead of OVERFLOW ERROR
IA       RMB     2
IB       RMB     2
MA       RMB     2
MB       RMB     2
RH       RMB     1
RL       RMB     1
OFF      RMB     2
LINENO   RMB     2
GSP      RMB     2
PSRC     RMB     2
PDST     RMB     2
PTR      RMB     2
MX       RMB     2
SWP      RMB     2
PIP      RMB     2
HP       RMB     2
EA       RMB     2
TARGET   RMB     2
TPA      RMB     2
TP       RMB     2
IPOS     RMB     2
DPTR     RMB     2
SDST     RMB     2
ITP      RMB     2
XSAV     RMB     2
XW       RMB     2
P        RMB     2
PEND     RMB     2
ADESC    RMB     7
TL       RMB     1
PH       RMB     1
PL       RMB     1
*<ZP
*>BARE
*======================================================================
*  MACHINE INTERFACE : the bare machine, SWTBUG
*  CHIN and COUT keep X and B.
*======================================================================
INCH     EQU     $E078             SWTBUG : read a character into A
OUTCH    EQU     $E075             SWTBUG : write A
MONITOR  EQU     $E0D0             SWTBUG : restart
ASTAT    EQU     $8004             MP-S ACIA, only to see a Ctrl-C
ADATA    EQU     $8005
RXRDY    EQU     1
PORECH   EQU     $A00C             SWTBUG : echo flag, 0 = SWTBUG echoes the input
*
*  the runtime echoes the input itself
MINIT    LDAA    #$FF
         STAA    PORECH
         RTS
CHIN     PSHB
         STX     XSAV
         JSR     INCH
         LDX     XSAV
         PULB
         ANDA    #$7F
         RTS
COUT     PSHB
         STX     XSAV
         JSR     OUTCH
         LDX     XSAV
         PULB
         RTS
*
*  stop if Ctrl-C has been typed
CHKBRK   LDAA    ASTAT
         BITA    #RXRDY
         BEQ     CHKRET
         LDAA    ADATA
         ANDA    #$7F
         CMPA    #CTRLC
         BNE     CHKRET
         JMP     ERBRK
CHKRET   RTS
*<BARE
*>FLEX
*======================================================================
*  MACHINE INTERFACE : FLEX 6800 (the SWTPC one, console by SWTBUG)
*  GETCHR and PUTCHR keep X and B. The echo of GETCHR is the one of
*  SWTBUG, stopped by its flag : the runtime echoes the input itself.
*  The flag is cleared before going back to FLEX, which needs the echo.
*======================================================================
WARMS    EQU     $AD03             FLEX : back to the commands
GETCHR   EQU     $AD15             FLEX : read a character into A
PUTCHR   EQU     $AD18             FLEX : write A
ASTAT    EQU     $8004             MP-S ACIA, only to see a Ctrl-C (STAT of FLEX 2.0 does nothing)
ADATA    EQU     $8005
RXRDY    EQU     1
PORECH   EQU     $A00C             SWTBUG : echo flag, 0 = SWTBUG echoes the input
*
MINIT    LDAA    #$FF
         STAA    PORECH
         RTS
MONITOR  CLR     PORECH
         JMP     WARMS
CHIN     JSR     GETCHR
         ANDA    #$7F
         RTS
COUT     JMP     PUTCHR
*
*  stop if Ctrl-C has been typed
CHKBRK   LDAA    ASTAT
         BITA    #RXRDY
         BEQ     CHKRET
         LDAA    ADATA
         ANDA    #$7F
         CMPA    #CTRLC
         BNE     CHKRET
         JMP     ERBRK
CHKRET   RTS
*<FLEX
*>CORE
CR       EQU     13
LF       EQU     10
SPACE    EQU     32
CTRLC    EQU     3
*
*  set the state of the runtime and clear the variables of the program
RTINIT   LDAA    #WRAPV            set by the compiler : option -w
         STAA    WRAP
         JSR     MINIT             the console : the machine
         CLR     XW
         CLR     XW+1
         CLR     COL
         CLR     TOSTR
         CLR     ERRFL
         CLR     LINENO
         CLR     LINENO+1
         LDX     #GSTK
         STX     GSP
         LDX     #VARBEG
         STX     P
         LDX     #VAREND
         STX     PEND
*  clear the memory from [P] to [PEND] excluded
MEMCLR   LDX     P
MEMCL1   CPX     PEND
         BEQ     MEMCL2
         CLR     0,X
         INX
         BRA     MEMCL1
MEMCL2   RTS
*
*  end of the program
RTEND    TST     COL
         BEQ     RTEND1
         JSR     CRLF
RTEND1   JMP     MONITOR
*
*----------------------------------------------------------------------
*  Errors
*----------------------------------------------------------------------
ERBRK    LDX     #MSGBK
         BRA     RTERR
ERMATH   LDX     #MSGMA
         BRA     RTERR
EROVF    LDX     #MSGOV
         BRA     RTERR
ERSTR    LDX     #MSGSL
         BRA     RTERR
ERVAL    LDX     #MSGVA
         BRA     RTERR
ERSTK    LDX     #MSGST
         BRA     RTERR
ERRET    LDX     #MSGRT
RTERR    STX     PTR
         TST     COL
         BEQ     RTERR1
         JSR     CRLF
RTERR1   LDX     PTR
         JSR     PRMSG
         LDAA    LINENO
         ORAA    LINENO+1
         BEQ     RTERR2
         LDX     #MSGIN
         JSR     PRMSG
         LDAA    LINENO
         STAA    IA
         LDAA    LINENO+1
         STAA    IA+1
         JSR     ITOF
         JSR     PRNUM
RTERR2   JSR     CRLF
         JMP     MONITOR
*
*  print the text at X, ended by 0
PRMSG    LDAA    0,X
         BEQ     PRMSGE
         STX     PTR
         JSR     PUTC
         LDX     PTR
         INX
         BRA     PRMSG
PRMSGE   RTS
*
MSGBK    FCB     'B,'R,'E,'A,'K,0
MSGMA    FCB     'M,'A,'T,'H,32,'E,'R,'R,'O,'R,0
MSGOV    FCB     'O,'V,'E,'R,'F,'L,'O,'W,32,'E,'R,'R,'O,'R,0
MSGST    FCB     'M,'E,'M,'O,'R,'Y,32,'E,'R,'R,'O,'R,0
MSGRT    FCB     'R,'E,'T,'U,'R,'N,32,'E,'R,'R,'O,'R,0
MSGVA    FCB     'V,'A,'L,'U,'E,32,'E,'R,'R,'O,'R,0
MSGIN    FCB     32,'I,'N,0
MSGSL    FCB     'S,'T,'R,'I,'N,'G,32,'T,'O,'O,32,'L,'O,'N,'G,0
MSGRE    FCB     'R,'E,'D,'O,0
MSGOD    FCB     'O,'U,'T,32,'O,'F,32,'D,'A,'T,'A,0
*
*----------------------------------------------------------------------
*  GOSUB stack : 32 levels of 2 bytes
*----------------------------------------------------------------------
*  X = return address
GPUSH    STX     PTR
         LDX     GSP
         CPX     #GSTKE
         BEQ     GPUSHE
         LDAA    PTR
         STAA    0,X
         LDAA    PTR+1
         STAA    1,X
         INX
         INX
         STX     GSP
         RTS
GPUSHE   JMP     ERSTK
*  RETURN : PIP = the address on the stack
GRET     LDX     GSP
         CPX     #GSTK
         BNE     GRET1
         JMP     ERRET
GRET1    DEX
         DEX
         STX     GSP
         LDAA    0,X
         STAA    PIP
         LDAA    1,X
         STAA    PIP+1
         RTS
GSTK     RMB     64
GSTKE    EQU     *
*
*----------------------------------------------------------------------
*  Floating point moves and operations
*----------------------------------------------------------------------
*  A = the number at X
FLDA     LDAA    0,X
         STAA    PNUM
         LDAA    1,X
         STAA    PNUM+1
         LDAA    2,X
         STAA    PNUM+2
         LDAA    3,X
         STAA    PNUM+3
         JMP     UNPACK
*  B = the number at X (A is lost)
FLDB     JSR     FLDA
         JMP     ATOB
*  the number at X = A, after an operation
FSTA     TST     ERRFL
         BEQ     FSTA1
         JMP     ERMATH
FSTA1    STX     PTR
         JSR     PACK
         LDX     PTR
         LDAA    PNUM
         STAA    0,X
         LDAA    PNUM+1
         STAA    1,X
         LDAA    PNUM+2
         STAA    2,X
         LDAA    PNUM+3
         STAA    3,X
         RTS
*
FSUB     JSR     BNEG
         JMP     FADD
*
FNEG     TST     AD+1
         BEQ     FNEGR             zero has no sign
         LDAA    ASIGN
         EORA    #$80
         STAA    ASIGN
FNEGR    RTS
*
BNEG     LDAA    BSIGN
         EORA    #$80
         STAA    BSIGN
         RTS
*
*  compare A with B
FCMP     JSR     FSUB
         TST     ERRFL
         BEQ     FCMP1
         JMP     ERMATH
FCMP1    TST     AD+1
         BEQ     CMPEQ
         TST     ASIGN
         BEQ     CMPGT
CMPLT    LDAA    #1
         RTS
CMPEQ    LDAA    #2
         RTS
CMPGT    LDAA    #4
         RTS
*
*----------------------------------------------------------------------
*  Blocks, strings and arrays. A string is its length, then characters.
*----------------------------------------------------------------------
*  X = address of the source or the destination of the next copy
SRCA     STX     PSRC
         RTS
DSTA     STX     PDST
         RTS
*  copy the string [PSRC] to [PDST], or B bytes with BCOPY (0 = 256)
SCOPY    LDX     PSRC
         LDAB    0,X
         CMPB    #SMAX             longer than a string of the program
         BHI     SCOPYE
         INCB
         BRA     BCOPY
SCOPYE   JMP     ERSTR
BCOPY    LDX     PSRC
         LDAA    0,X
         INX
         STX     PSRC
         LDX     PDST
         STAA    0,X
         INX
         STX     PDST
         DECB
         BNE     BCOPY
         RTS
*
*  compare the string [PSRC] with the string [PDST]
SCMP     LDX     PSRC
         LDAA    0,X
         STAA    SLEN
         LDX     PDST
         LDAA    0,X
         STAA    SLEN2
SCMPL    TST     SLEN
         BEQ     SCMPE1
         TST     SLEN2
         BEQ     CMPGT             the second one is shorter
         DEC     SLEN
         DEC     SLEN2
         LDX     PSRC
         INX
         STX     PSRC
         LDAA    0,X
         LDX     PDST
         INX
         STX     PDST
         CMPA    0,X
         BCS     CMPLT
         BHI     CMPGT
         BRA     SCMPL
SCMPE1   TST     SLEN2
         BEQ     CMPEQ
         BRA     CMPLT
*
*  append the string [PSRC] to the string [PDST]
SAPP     LDX     PDST
         LDAA    0,X
         STAA    SLEN              length before
         LDX     PSRC
         LDAB    0,X
         STAB    SLEN2
         ADDB    SLEN
         BCS     SAPPE             more than 255 characters
         CMPB    #SMAX
         BHI     SAPPE
         LDX     PDST
         STAB    0,X
         LDAB    SLEN2
         BEQ     SAPPR
         LDX     PSRC
         INX
         STX     PSRC
         LDAA    PDST+1            PDST = PDST + SLEN + 1
         ADDA    SLEN
         STAA    PDST+1
         BCC     SAPP1
         INC     PDST
SAPP1    LDX     PDST
         INX
         STX     PDST
         JMP     BCOPY
SAPPR    RTS
SAPPE    JMP     ERSTR
*
*  RIGHT$ : [PDST] = the last IB characters of [PSRC]
SRIGHT   JSR     SCOUNT
         LDX     PSRC
         LDAA    0,X
         STAA    SLEN2
         LDAB    #1                start
         LDAA    CNT
         CMPA    SLEN2
         BCC     SSUB3             all of it
         LDAA    SLEN2
         SUBA    CNT
         INCA
         TAB
         BRA     SSUB3
*  CNT = IB, 255 at most
SCOUNT   LDAA    IB
         BMI     SCNTE
         LDAB    IB+1
         TSTA
         BEQ     SCNT1
         LDAB    #255
SCNT1    STAB    CNT
         RTS
SCNTE    JMP     ERVAL
*
*  MID$ : [PDST] = IB characters of [PSRC] from the position IA (1...)
SSUB     JSR     SCOUNT
         LDAA    IA
         BMI     SCNTE
         ORAA    IA+1
         BEQ     SCNTE
         LDX     PSRC
         LDAA    0,X
         STAA    SLEN2
         LDAB    IA+1
         TST     IA
         BNE     SSUB0             past 255 : nothing
SSUB3    CMPB    SLEN2             B = start
         BLS     SSUB1
SSUB0    CLR     CNT
         LDAB    #1
         BRA     SSUB2
SSUB1    LDAA    SLEN2             characters available
         SBA
         INCA
         CMPA    CNT
         BHI     SSUB2
         STAA    CNT
SSUB2    LDX     PDST
         LDAA    CNT
         STAA    0,X
         BEQ     SSUBR
         LDAA    PSRC+1            PSRC = PSRC + start
         ABA
         STAA    PSRC+1
         BCC     SSUB4
         INC     PSRC
SSUB4    INX                       PDST + 1
         STX     PDST
         LDAB    CNT
         JMP     BCOPY
SSUBR    RTS
*
*  IA = length of [PSRC]
SLENF    LDX     PSRC
         LDAA    0,X
         BRA     SBYTE
*  IA = code of the first character of [PSRC]
SASC     LDX     PSRC
         LDAA    0,X
         BEQ     SASCE
         LDAA    1,X
SBYTE    STAA    IA+1
         CLR     IA
         RTS
SASCE    JMP     ERVAL
*
*  [PDST] = the character of code IA
SCHR     TST     IA
         BNE     SCHRE
         LDX     PDST
         LDAA    IA+1
         STAA    1,X
         LDAA    #1
         STAA    0,X
         RTS
SCHRE    JMP     ERVAL
*
*  [PDST] = the number A as PRINT writes it, without the blank
SSTR     TST     ERRFL
         BEQ     SSTR1
         JMP     ERMATH
SSTR1    LDX     PDST
         STX     SDST
         INX
         STX     SWP
         CLR     SLEN
         LDAA    #1
         STAA    TOSTR
         JSR     PRNUM
         CLR     TOSTR
         LDX     SDST
         LDAA    SLEN
         STAA    0,X
         RTS
*
*  X = address of the element IA (and IB) of the array described at X :
*  base (2), n1 (2), n2 (2, 0 = one subscript), log2 of the size
ARRADR   LDAA    0,X
         STAA    ADESC
         LDAA    1,X
         STAA    ADESC+1
         LDAA    2,X
         STAA    ADESC+2
         LDAA    3,X
         STAA    ADESC+3
         LDAA    4,X
         STAA    ADESC+4
         LDAA    5,X
         STAA    ADESC+5
         LDAA    6,X
         STAA    ADESC+6
         LDAA    IA                0 <= IA < n1
         CMPA    ADESC+2
         BCS     ARR1
         BHI     ARRE
         LDAA    IA+1
         CMPA    ADESC+3
         BCC     ARRE
ARR1     LDAA    IA
         STAA    OFF
         LDAA    IA+1
         STAA    OFF+1
         LDAA    ADESC+4
         ORAA    ADESC+5
         BEQ     ARRSC             one subscript
         LDAA    IB                0 <= IB < n2
         CMPA    ADESC+4
         BCS     ARR2
         BHI     ARRE
         LDAA    IB+1
         CMPA    ADESC+5
         BCC     ARRE
ARR2     CLR     OFF               offset = IA * n2 + IB
         CLR     OFF+1
ARRM     LDAA    IA
         ORAA    IA+1
         BEQ     ARR3
         LDAA    IA+1              IA = IA - 1
         SUBA    #1
         STAA    IA+1
         LDAA    IA
         SBCA    #0
         STAA    IA
         LDAA    OFF+1             offset = offset + n2
         ADDA    ADESC+5
         STAA    OFF+1
         LDAA    OFF
         ADCA    ADESC+4
         STAA    OFF
         BRA     ARRM
ARR3     LDAA    OFF+1
         ADDA    IB+1
         STAA    OFF+1
         LDAA    OFF
         ADCA    IB
         STAA    OFF
ARRSC    LDAB    ADESC+6           offset in bytes
         BEQ     ARRB
ARRSH    ASL     OFF+1
         ROL     OFF
         DECB
         BNE     ARRSH
ARRB     LDAA    OFF+1             + base
         ADDA    ADESC+1
         STAA    OFF+1
         LDAA    OFF
         ADCA    ADESC
         STAA    OFF
         LDX     OFF
         RTS
ARRE     JMP     ERVAL
*
*----------------------------------------------------------------------
*  Integers
*----------------------------------------------------------------------
*  compare IA with IB, signed
ICMP     LDAA    IA
         LDAB    IA+1
         SUBB    IB+1
         SBCA    IB
         BLT     ICLT
         BNE     ICGT
         TSTB
         BNE     ICGT
         LDAA    #2
         RTS
ICLT     LDAA    #1
         RTS
ICGT     LDAA    #4
         RTS
*
*  IA = IA + IB, error if the result does not fit
IADD     LDAA    IA+1
         ADDA    IB+1
         STAA    IA+1
         LDAA    IA
         ADCA    IB
         BVS     IOVF
         STAA    IA
         RTS
*  IA = IA - IB
ISUB     LDAA    IA+1
         SUBA    IB+1
         STAA    IA+1
         LDAA    IA
         SBCA    IB
         BVS     IOVF
         STAA    IA
         RTS
IOVF     TST     WRAP              the result is in A, wrapped
         BEQ     IOVERR
         STAA    IA
         RTS
IOVERR   JMP     EROVF
*
*  IA = -IA
INEG     LDAA    IA
         STAA    IB
         LDAA    IA+1
         STAA    IB+1
         CLR     IA
         CLR     IA+1
         BRA     ISUB
*
*  IA = ABS(IA)
IABS     TST     IA
         BPL     IABSR
         BRA     INEG
IABSR    RTS
*  IA = SGN(IA)
ISGN     TST     IA
         BMI     ISGNM
         LDAA    IA
         ORAA    IA+1
         BEQ     ISGNR
         CLR     IA
         LDAA    #1
         STAA    IA+1
ISGNR    RTS
ISGNM    LDAA    #$FF
         STAA    IA
         STAA    IA+1
         RTS
*
*  A:B = - (A:B)
NEGAB    COMA
         COMB
         ADDB    #1
         ADCA    #0
         RTS
*
*  IA = IA * IB : shift and add on the absolute values
IMUL     LDAA    IA
         EORA    IB
         STAA    SIGN
         LDAA    IA
         LDAB    IA+1
         TSTA
         BPL     IMUL1
         JSR     NEGAB
IMUL1    STAA    MA
         STAB    MA+1
         LDAA    IB
         LDAB    IB+1
         TSTA
         BPL     IMUL2
         JSR     NEGAB
IMUL2    STAA    MB
         STAB    MB+1
         CLR     RH
         CLR     RL
         LDAA    #16
         STAA    MCNT
IMULL    ASL     RL                result = result * 2
         ROL     RH
         BCC     IMOK1
         TST     WRAP              wrap : the carry is dropped
         BEQ     IMOVF
IMOK1    ASL     MB+1              MB = MB * 2, the bit taken out
         ROL     MB
         BCC     IMULN             bit 0 : nothing to add
         LDAA    RL
         ADDA    MA+1
         STAA    RL
         LDAA    RH
         ADCA    MA
         STAA    RH
         BCC     IMULN
         TST     WRAP
         BEQ     IMOVF
IMULN    DEC     MCNT
         BNE     IMULL
         LDAA    RH
         BPL     IMUL3             below 32768 : it fits
         TST     WRAP              wrap : any value is fine
         BNE     IMUL3
         TST     SIGN              -32768 is the only other value
         BPL     IMOVF
         CMPA    #$80
         BNE     IMOVF
         TST     RL
         BNE     IMOVF
IMUL3    LDAA    RH
         LDAB    RL
         TST     SIGN
         BPL     IMUL4
         JSR     NEGAB
IMUL4    STAA    IA
         STAB    IA+1
         RTS
IMOVF    JMP     EROVF
*
*  A = IA
ITOF     JSR     ACLR
         LDAA    IA
         LDAB    IA+1
         CLR     SIGN
         TSTA
         BPL     ITOF1
         PSHA
         LDAA    #$80
         STAA    SIGN
         PULA
         JSR     NEGAB
ITOF1    STAA    MA                magnitude, 0 to 32768
         STAB    MA+1
         LDX     #AD+1
         STX     ITP
         LDAA    #10000>8
         LDAB    #10000&255
         JSR     ITDIG
         LDAA    #1000>8
         LDAB    #1000&255
         JSR     ITDIG
         LDAA    #0
         LDAB    #100
         JSR     ITDIG
         LDAA    #0
         LDAB    #10
         JSR     ITDIG
         LDAA    #0
         LDAB    #1
         JSR     ITDIG
         LDAA    #68               the first digit is 10000
         STAA    AEXP
         LDAA    SIGN
         STAA    ASIGN
         JMP     NORM
*  the next digit of MA, for the power of ten A:B
ITDIG    STAA    PH
         STAB    PL
         CLR     COUNT
ITS      LDAA    MA+1
         SUBA    PL
         STAA    TL
         LDAA    MA
         SBCA    PH
         BCS     ITN               MA < power
         STAA    MA
         LDAA    TL
         STAA    MA+1
         INC     COUNT
         BRA     ITS
ITN      LDAA    COUNT
         LDX     ITP
         STAA    0,X
         INX
         STX     ITP
         RTS
*
*  IA = the integer part of A (toward zero, as INT)
FTRUNC   LDAA    AEXP
         CMPA    #64
         BCS     FTR0
         CMPA    #68
         BHI     FTRF
         SUBA    #62               first digit to drop
         STAA    XW+1
         LDX     XW
FTRL     CLR     AD,X
         INX
         CPX     #9
         BNE     FTRL
FTRF     JMP     FTOI
FTR0     CLR     IA
         CLR     IA+1
         RTS
*
*  IA = A rounded to the nearest integer (a half goes away from zero)
FTOI     TST     ERRFL
         BEQ     FTOI0
         JMP     ERMATH
FTOI0    CLR     MA
         CLR     MA+1
         LDAA    AEXP
         CMPA    #63
         BCS     FTOI4             below 0.1 : 0
         CMPA    #68
         BHI     FTOVF              100000 and more
         SUBA    #63               number of digits before the point
         STAA    NDIG
         LDX     #1
FTOID    TST     NDIG
         BEQ     FTOIR
         DEC     NDIG
*        magnitude = magnitude * 10 + digit
         LDAA    MA
         LDAB    MA+1
         ASLB
         ROLA
         BCS     FTOVF
         STAA    PH
         STAB    PL                x2
         ASLB
         ROLA
         BCS     FTOVF
         ASLB
         ROLA
         BCS     FTOVF              x8
         ADDB    PL
         ADCA    PH
         BCS     FTOVF              x10
         ADDB    AD,X
         ADCA    #0
         BCS     FTOVF
         STAA    MA
         STAB    MA+1
         INX
         BRA     FTOID
FTOIR    LDAA    AD,X              first digit after the point
         CMPA    #5
         BCS     FTOI4
         INC     MA+1
         BNE     FTOI4
         INC     MA
         BEQ     FTOVF
FTOI4    LDAA    MA
         BPL     FTOI5
         CMPA    #$80              32768 only if negative
         BNE     FTOVF
         TST     MA+1
         BNE     FTOVF
         TST     ASIGN
         BEQ     FTOVF
FTOI5    LDAA    MA
         LDAB    MA+1
         TST     ASIGN
         BEQ     FTOI6
         JSR     NEGAB
FTOI6    STAA    IA
         STAB    IA+1
         RTS
FTOVF    JMP     EROVF
*
*----------------------------------------------------------------------
*  PRINT
*----------------------------------------------------------------------
*  A, followed by a space
PRFLT    TST     ERRFL
         BEQ     PRFLT1
         JMP     ERMATH
PRFLT1   JSR     PRNUM
         LDAA    #SPACE
         JMP     PUTC
*  the string at X (length, characters)
PRSTR    LDAA    0,X
         STAA    PCNT
         BEQ     PRSR
         STX     PTR
PRSL     LDX     PTR
         INX
         STX     PTR
         LDAA    0,X
         JSR     PUTC
         DEC     PCNT
         BNE     PRSL
PRSR     RTS
*  TAB : blanks up to the column IA (127 at most)
PRCOL    LDAA    IA
         BMI     PRCE
         BNE     PRCMAX
         LDAA    IA+1
         CMPA    #127
         BLS     PRCL
PRCMAX   LDAA    #127
         STAA    IA+1
PRCL     LDAA    COL
         CMPA    IA+1
         BCC     PRCR
         LDAA    #SPACE
         JSR     PUTC
         BRA     PRCL
PRCR     RTS
PRCE     JMP     ERVAL
*
*  next column multiple of 13
PRTAB    LDAA    #SPACE
         JSR     PUTC
         LDAA    COL
PRZONE   CMPA    #13
         BCS     PRZEND
         SUBA    #13
         BRA     PRZONE
PRZEND   TSTA
         BNE     PRTAB
         RTS
*
*  print A and count the column, or add it to a string (STR$)
PUTC     STAA    CHSAV
         TST     TOSTR
         BEQ     PCCON
         CMPA    #SPACE
         BEQ     PCRET
         LDX     SWP
         STAA    0,X
         INX
         STX     SWP
         INC     SLEN
PCRET    RTS
PCCON    CMPA    #CR
         BEQ     PCCR
         INC     COL
         BRA     PCPUT
PCCR     CLR     COL
PCPUT    LDAA    CHSAV
         JMP     COUT
*
CRLF     LDAA    #CR
         JSR     PUTC
         LDAA    #LF
         JMP     COUT
*
*----------------------------------------------------------------------
*  Records A and B : one sign byte, one exponent byte, 9 digits
*----------------------------------------------------------------------
ACLR     LDX     #11
ACLR1    CLR     ASIGN-1,X
         DEX
         BNE     ACLR1
         RTS
*
ATOB     LDX     #11
ATOB1    LDAA    ASIGN-1,X
         STAA    BSIGN-1,X
         DEX
         BNE     ATOB1
         RTS
*
BTOA     LDX     #11
BTOA1    LDAA    BSIGN-1,X
         STAA    ASIGN-1,X
         DEX
         BNE     BTOA1
         RTS
*
SWAPAB   LDX     #11
SWAP1    LDAA    ASIGN-1,X
         LDAB    BSIGN-1,X
         STAB    ASIGN-1,X
         STAA    BSIGN-1,X
         DEX
         BNE     SWAP1
         RTS
*
*  A digits : one place right (divide by 10)
SHRA     LDX     #8
SHRA1    LDAA    AD-1,X
         STAA    AD,X
         DEX
         BNE     SHRA1
         CLR     AD
         RTS
*
SHRB     LDX     #8
SHRB1    LDAA    BD-1,X
         STAA    BD,X
         DEX
         BNE     SHRB1
         CLR     BD
         RTS
*
*  A digits : one place left (multiply by 10)
SHLA     LDX     #0
SHLA1    LDAA    AD+1,X
         STAA    AD,X
         INX
         CPX     #8
         BNE     SHLA1
         CLR     AD+8
         RTS
*
*----------------------------------------------------------------------
*  NORM : normalise A, round to 6 digits, check the exponent
*----------------------------------------------------------------------
NORM     TST     AD
         BEQ     NOZERO
         JSR     SHRA
         INC     AEXP
         BRA     ROUND
NOZERO   LDX     #9                is the mantissa null ?
NZLOOP   LDAA    AD-1,X
         BNE     NOLEFT
         DEX
         BNE     NZLOOP
         JMP     ACLR              A = 0
NOLEFT   TST     AD+1
         BNE     ROUND
         JSR     SHLA
         DEC     AEXP
         BRA     NOLEFT
*
ROUND    LDAA    AD+7
         CMPA    #5
         BCS     CHKEXP
         LDX     #7                add 1 to the last digit
RNDLP    LDAA    AD-1,X
         INCA
         CMPA    #10
         BCS     RNDPUT
         CLRA
         STAA    AD-1,X
         DEX                       D0 is 0, the carry stops there
         BRA     RNDLP
RNDPUT   STAA    AD-1,X
         TST     AD
         BEQ     CHKEXP
         JSR     SHRA              9.99999 -> 10.0000
         INC     AEXP
CHKEXP   CLR     AD+7
         CLR     AD+8
*        0..127 : good, 128..191 : overflow, 192..255 : underflow
         LDAA    AEXP
         CMPA    #128
         BCS     CHKOK
         CMPA    #192
         BCC     CHKUND
         LDAA    #1
         STAA    ERRFL
CHKUND   JMP     ACLR
CHKOK    RTS
*
*----------------------------------------------------------------------
*  FADD : A = A + B
*----------------------------------------------------------------------
FADD     TST     BD+1
         BNE     FADD1
         RTS                       B = 0
FADD1    TST     AD+1
         BNE     FADD2
         JMP     BTOA              A = 0
*        put the biggest magnitude in A
FADD2    LDAA    AEXP
         CMPA    BEXP
         BHI     ALIGN
         BCS     DOSWAP
         LDX     #1
CMPLP    LDAA    AD,X
         CMPA    BD,X
         BHI     ALIGN
         BCS     DOSWAP
         INX
         CPX     #7
         BNE     CMPLP
         BRA     ALIGN
DOSWAP   JSR     SWAPAB
ALIGN    CLR     STICKY            a non zero digit was lost
         LDAA    AEXP
         SUBA    BEXP
         CMPA    #9
         BCC     FADDR             B is too small to matter
         STAA    COUNT
ALLOOP   TST     COUNT
         BEQ     ALDONE
         DEC     COUNT
         TST     BD+8              digit about to be lost
         BEQ     ALSHFT
         LDAA    #1
         STAA    STICKY
ALSHFT   JSR     SHRB
         BRA     ALLOOP
ALDONE   LDX     #9                digit index, from D8 to D0
         CLRB                      carry or borrow
         LDAA    ASIGN
         CMPA    BSIGN
         BNE     DOSUB
ADDLP    LDAA    AD-1,X
         ADDA    BD-1,X
         ABA
         CLRB
         CMPA    #10
         BCS     ADDPUT
         SUBA    #10
         INCB
ADDPUT   STAA    AD-1,X
         DEX
         BNE     ADDLP
         JMP     NORM
DOSUB    LDAB    STICKY            then the true value is lower
SUBLP    LDAA    AD-1,X
         SBA
         SUBA    BD-1,X
         CLRB
         CMPA    #10
         BCS     SUBPUT
         ADDA    #10               the result was negative
         INCB
SUBPUT   STAA    AD-1,X
         DEX
         BNE     SUBLP
         JMP     NORM
FADDR    RTS
*
*----------------------------------------------------------------------
*  FMUL : A = A * B
*----------------------------------------------------------------------
FMUL     TST     AD+1
         BEQ     FMUL0
         TST     BD+1
         BNE     FMUL1
FMUL0    JMP     ACLR
FMUL1    LDAA    ASIGN
         EORA    BSIGN
         STAA    ASIGN
         LDAA    AEXP
         ADDA    BEXP
         SUBA    #64
         STAA    AEXP
         LDX     #14
MCLR     CLR     PD-1,X
         DEX
         BNE     MCLR
         LDX     #6                multiplier digit, from D6 to D1
         STX     MX
MDIGIT   LDX     #12               product = product / 10
MSHIFT   LDAA    PD-1,X
         STAA    PD,X
         DEX
         BNE     MSHIFT
         CLR     PD
         LDX     MX
         LDAA    BD,X
         STAA    COUNT
MREP     TST     COUNT             add A, COUNT times
         BEQ     MNEXT
         DEC     COUNT
         LDX     #7
         CLRB
MADD     LDAA    PD-1,X
         ADDA    AD-1,X
         ABA
         CLRB
         CMPA    #10
         BCS     MPUT
         SUBA    #10
         INCB
MPUT     STAA    PD-1,X
         DEX
         CPX     #1
         BNE     MADD
         LDAA    PD
         ABA
         STAA    PD
         BRA     MREP
MNEXT    LDX     MX
         DEX
         STX     MX
         BNE     MDIGIT
PTOA     LDX     #9
PTOA1    LDAA    PD-1,X
         STAA    AD-1,X
         DEX
         BNE     PTOA1
         JMP     NORM
*
*----------------------------------------------------------------------
*  FDIV : A = A / B     (A holds the remainder, PD the quotient)
*----------------------------------------------------------------------
FDIV     TST     BD+1
         BNE     DVOK
         LDAA    #1                division by zero
         STAA    ERRFL
         JMP     ACLR
DVOK     TST     AD+1
         BNE     DVOK1
         RTS                       0 / x = 0
DVOK1    LDAA    ASIGN
         EORA    BSIGN
         STAA    ASIGN
         LDAA    AEXP
         SUBA    BEXP
         ADDA    #64
         STAA    AEXP
         CLR     PD
         LDX     #1                quotient digit, from 1 to 8
         STX     MX
DVDIG    CLR     COUNT
DVCMP    LDX     #0                remainder >= B ?
DVCLP    LDAA    AD,X
         CMPA    BD,X
         BHI     DVSUB
         BCS     DVSTOP
         INX
         CPX     #7
         BNE     DVCLP
DVSUB    LDX     #7                remainder = remainder - B
         CLRB
DVSLP    LDAA    AD-1,X
         SBA
         SUBA    BD-1,X
         CLRB
         CMPA    #10
         BCS     DVSPUT
         ADDA    #10
         INCB
DVSPUT   STAA    AD-1,X
         DEX
         BNE     DVSLP
         INC     COUNT
         BRA     DVCMP
DVSTOP   LDX     MX
         LDAA    COUNT
         STAA    PD,X
         JSR     SHLA
         LDX     MX
         INX
         STX     MX
         CPX     #9
         BNE     DVDIG
         BRA     PTOA
*
*----------------------------------------------------------------------
*  PACK : A -> PNUM          UNPACK : PNUM -> A
*----------------------------------------------------------------------
PACK     LDAA    AEXP
         ORAA    ASIGN
         STAA    PNUM
         LDAA    AD+1
         ASLA
         ASLA
         ASLA
         ASLA
         ORAA    AD+2
         STAA    PNUM+1
         LDAA    AD+3
         ASLA
         ASLA
         ASLA
         ASLA
         ORAA    AD+4
         STAA    PNUM+2
         LDAA    AD+5
         ASLA
         ASLA
         ASLA
         ASLA
         ORAA    AD+6
         STAA    PNUM+3
         RTS
*
UNPACK   JSR     ACLR
         LDAA    PNUM
         TAB
         ANDA    #$80
         STAA    ASIGN
         ANDB    #$7F
         STAB    AEXP
         LDAA    PNUM+1
         JSR     UPBYTE
         STAA    AD+2
         STAB    AD+1
         LDAA    PNUM+2
         JSR     UPBYTE
         STAA    AD+4
         STAB    AD+3
         LDAA    PNUM+3
         JSR     UPBYTE
         STAA    AD+6
         STAB    AD+5
         RTS
*  A = two digits -> B = the high one, A = the low one
UPBYTE   TAB
         LSRB
         LSRB
         LSRB
         LSRB
         ANDA    #$0F
         RTS
*
*----------------------------------------------------------------------
*  PRNUM : print A
*     0.1 <= |A| < 1E6 : plain, else d.dddddE+nn
*----------------------------------------------------------------------
PRNUM    TST     AD+1
         BNE     PRNZ
         LDAA    #SPACE
         JSR     PUTC
         LDAA    #'0
         JMP     PUTC
PRNZ     TST     ASIGN
         BEQ     PRBLANK
         LDAA    #'-
         JSR     PUTC
         BRA     PRPOS
PRBLANK  LDAA    #SPACE
         JSR     PUTC
PRPOS    LDAB    #6                last non zero digit
PRLAST   STAB    XW+1
         LDX     XW
         LDAA    AD,X
         BNE     PRSEL
         DECB
         BRA     PRLAST
PRSEL    STAB    PLAST
         LDAA    AEXP
         CMPA    #63
         BCS     PRSCI
         CMPA    #69
         BHI     PRSCI
         CMPA    #63
         BNE     PRINT
         LDAA    #'0               0.ddd
         JSR     PUTC
         LDAA    #'.
         JSR     PUTC
         LDAA    #1
         STAA    PIDX
PRFRAC   JSR     PRDIG
         LDAA    PIDX
         CMPA    PLAST
         BLS     PRFRAC
         RTS
PRINT    SUBA    #63               number of integer digits
         STAA    PINT
         LDAA    #1
         STAA    PIDX
PRILP    JSR     PRDIG
         DEC     PINT
         BNE     PRILP
         LDAA    PIDX              something after the point ?
         CMPA    PLAST
         BHI     PRNR
         LDAA    #'.
         JSR     PUTC
PRDEC    JSR     PRDIG
         LDAA    PIDX
         CMPA    PLAST
         BLS     PRDEC
PRNR     RTS
*
PRSCI    LDAA    #1
         STAA    PIDX
         JSR     PRDIG
         LDAA    PLAST
         CMPA    #1
         BEQ     PRE
         LDAA    #'.
         JSR     PUTC
         LDAA    #2
         STAA    PIDX
PRSLP    JSR     PRDIG
         LDAA    PIDX
         CMPA    PLAST
         BLS     PRSLP
PRE      LDAA    #'E
         JSR     PUTC
         LDAA    AEXP
         CMPA    #64
         BCS     PRENEG
         SUBA    #64
         STAA    PRTMP
         LDAA    #'+
         BRA     PRESGN
PRENEG   LDAA    #64
         SUBA    AEXP
         STAA    PRTMP
         LDAA    #'-
PRESGN   JSR     PUTC
         LDAA    PRTMP             two digits
         LDAB    #'0
PRTENS   CMPA    #10
         BCS     PRUNIT
         SUBA    #10
         INCB
         BRA     PRTENS
PRUNIT   STAA    PRTMP
         TBA
         JSR     PUTC
         LDAA    PRTMP
         ADDA    #'0
         JMP     PUTC
*
*  print the digit of index PIDX, then PIDX + 1
PRDIG    LDAB    PIDX
         STAB    XW+1
         LDX     XW
         LDAA    AD,X
         ADDA    #'0
         INC     PIDX
         JMP     PUTC
*<CORE
*>INPUT
*----------------------------------------------------------------------
*  INPUT : values are separated by commas, "? " asks for a new line.
*  The last string of a statement takes the rest of the line.
*----------------------------------------------------------------------
INPBEG   CLR     IHAVE             nothing typed yet
         RTS
*
*  read a line if needed, TP = the start of the next value
INPFLD   TST     IHAVE
         BNE     INPF1
         LDAA    #'?
         JSR     PUTC
         LDAA    #SPACE
         JSR     PUTC
         JSR     GETLINE
         LDX     #INBUF
         STX     IPOS
INPF1    LDX     IPOS
INPF2    LDAA    0,X
         CMPA    #SPACE
         BNE     INPF3
         INX
         BRA     INPF2
INPF3    STX     TP
         RTS
*
*  TP = end of a value : remember whether another one follows
INEXT    LDX     TP
         LDAA    0,X
         CMPA    #',
         BNE     INEXT0
         INX
         STX     IPOS
         LDAA    #1
         STAA    IHAVE
         RTS
INEXT0   CLR     IHAVE
         RTS
*
*  string to [PDST] ; MASK = 1 when other variables follow
INPSTR   LDAA    MASK
         STAA    IMORE
         JSR     INPFLD
         LDX     PDST
         STX     SDST
         CLR     CNT
         LDX     TP
         LDAA    0,X
         CMPA    #'"
         BEQ     IQUOT
ISRAW    LDX     TP
         LDAA    0,X
         BEQ     ISDONE
         CMPA    #',
         BNE     ISPUT
         TST     IMORE
         BNE     ISDONE
ISPUT    JSR     ISADD
         BRA     ISRAW
IQUOT    LDX     TP
         INX
         STX     TP
IQL      LDX     TP
         LDAA    0,X
         BEQ     ISDONE
         CMPA    #'"
         BEQ     IQEND
         JSR     ISADD
         BRA     IQL
IQEND    LDX     TP                drop what follows the quote
         INX
         STX     TP
IQE2     LDX     TP
         LDAA    0,X
         BEQ     ISDONE
         CMPA    #',
         BEQ     ISDONE
         INX
         STX     TP
         BRA     IQE2
ISDONE   LDX     SDST
         LDAA    CNT
         STAA    0,X
         JMP     INEXT
*  add the character A to the string and move TP
ISADD    LDAB    CNT
         CMPB    #SMAX
         BNE     ISADD1
         LDX     TP                string full : the character is dropped
         INX
         STX     TP
         RTS
ISADD1   LDX     PDST
         INX
         STX     PDST
         STAA    0,X
         LDX     TP
         INX
         STX     TP
         INC     CNT
         RTS
*
*  number to A ; MASK = 1 when other variables follow
INPNUM   LDAA    MASK
         STAA    IMORE
INPN1    JSR     INPFLD
         JSR     PARSE
         JSR     PEEKC             what follows the number
         TSTA
         BEQ     INPOK
         CMPA    #',
         BNE     INPBAD
INPOK    TST     ERRFL
         BNE     INPBAD
         JMP     INEXT
INPBAD   CLR     ERRFL
         CLR     IHAVE
         LDX     #MSGRE
         JSR     PRMSG
         JSR     CRLF
         BRA     INPN1
*
*  VAL : A = the number at the start of the string [PSRC], else 0
SVAL     LDX     PSRC
         LDAA    0,X
         CMPA    #127
         BLS     SVAL0
         LDAA    #127
SVAL0    STAA    SLEN2
         LDX     #INBUF
         STX     TP
SVALC    TST     SLEN2
         BEQ     SVALE
         DEC     SLEN2
         LDX     PSRC
         INX
         STX     PSRC
         LDAA    0,X
         LDX     TP
         STAA    0,X
         INX
         STX     TP
         BRA     SVALC
SVALE    LDX     TP
         CLR     0,X
         LDX     #INBUF
         STX     TP
         JSR     PARSE
         TST     ERRFL
         BEQ     SVALR
         CLR     ERRFL
         JMP     ACLR
SVALR    RTS
*
*  read a line into INBUF, zero terminated, with echo
GETLINE  LDX     #INBUF
         STX     TP
         CLR     CNT
GLNEXT   JSR     CHIN
         CMPA    #CTRLC
         BEQ     GLBRK
         CMPA    #CR
         BEQ     GLEND
         CMPA    #8
         BEQ     GLBACK
         CMPA    #127
         BEQ     GLBACK
         CMPA    #SPACE
         BCS     GLNEXT            other control characters
         LDAB    CNT
         CMPB    #127
         BEQ     GLNEXT
         LDX     TP
         STAA    0,X
         INX
         STX     TP
         INC     CNT
         JSR     PUTC
         BRA     GLNEXT
GLBRK    JMP     ERBRK
GLBACK   TST     CNT
         BEQ     GLNEXT
         DEC     CNT
         LDX     TP
         DEX
         STX     TP
         LDAA    #8
         JSR     COUT
         LDAA    #SPACE
         JSR     COUT
         LDAA    #8
         JSR     COUT
         BRA     GLNEXT
GLEND    LDX     TP
         CLR     0,X
         JMP     CRLF
*
*----------------------------------------------------------------------
*  PARSE : text at TP -> A     [-]123[.456][E[+-]12]
*----------------------------------------------------------------------
PARSE    JSR     ACLR
         LDAA    #63
         STAA    AEXP
         CLR     NSIG
         CLR     POINT
         CLR     SEEN
         JSR     PEEKC
         CMPA    #'-
         BNE     PALOOP
         LDAA    #$80
         STAA    ASIGN
         JSR     SKIPC
         JSR     PEEKC
PALOOP   LDX     TP
         LDAA    0,X
         CMPA    #'.
         BEQ     PADOT
         CMPA    #'E
         BEQ     PAEXP
         SUBA    #'0
         CMPA    #10
         BCS     PADIG
         JMP     PAEND             not a digit
PADIG    TAB                       B = the digit
         LDAA    #1
         STAA    SEEN
         TST     NSIG
         BNE     PASIG
         TSTB
         BNE     PASIG
         TST     POINT             leading zero
         BEQ     PANEXT
         DEC     AEXP              0.000x : exponent goes down
         BRA     PANEXT
PASIG    TST     POINT
         BNE     PASTOR
         INC     AEXP              integer digit : exponent goes up
PASTOR   LDAA    NSIG
         CMPA    #8
         BCC     PANEXT            more than 8 digits : dropped
         INCA
         STAA    NSIG
         STAA    XW+1
         LDX     XW
         STAB    AD,X
PANEXT   JSR     SKIPC
         BRA     PALOOP
*
PADOT    TST     POINT
         BNE     PAEND             second point
         LDAA    #1
         STAA    POINT
         BRA     PANEXT
*
PAEXP    JSR     SKIPC
         CLR     ESIGN
         CLR     EVAL
         LDX     TP
         LDAA    0,X
         CMPA    #'+
         BEQ     PAESGN
         CMPA    #'-
         BNE     PAEDIG
         STAA    ESIGN
PAESGN   JSR     SKIPC
PAEDIG   LDX     TP
         LDAA    0,X
         SUBA    #'0
         CMPA    #10
         BCC     PAEAPP
         TAB                       B = the digit
         LDAA    EVAL              EVAL = EVAL * 10 + digit
         CMPA    #7                7x would not fit : error
         BCS     PAEMUL
         LDAA    #7
PAEMUL   STAA    PRTMP
         ASLA
         ASLA
         ADDA    PRTMP             x5
         ASLA                      x10
         ABA
         STAA    EVAL
         CMPA    #65
         BCS     PAENXT
         LDAA    #1                exponent too big
         STAA    ERRFL
         CLR     EVAL
PAENXT   JSR     SKIPC
         BRA     PAEDIG
PAEAPP   LDAB    EVAL
         LDAA    ESIGN
         CMPA    #'-
         BEQ     PAENEG
         LDAA    AEXP
         ABA
         BRA     PAEPUT
PAENEG   LDAA    AEXP
         SBA
PAEPUT   STAA    AEXP
*
PAEND    TST     SEEN
         BEQ     PANODIG
         JMP     NORM
PANODIG  LDAA    #1                no digit at all
         STAA    ERRFL
         JMP     ACLR
*
*  TP = TP + 1, A is kept
SKIPC    LDX     TP
         INX
         STX     TP
         RTS
*
*  A = next non blank character at TP
PEEKC    LDX     TP
         LDAA    0,X
         CMPA    #SPACE
         BNE     PKEND
         JSR     SKIPC
         BRA     PEEKC
PKEND    TSTA
         RTS
*<INPUT
*>VM
*----------------------------------------------------------------------
*  Virtual machine of the compact target (basc -t 6800).
*  The program is a list of operations : one byte (index in VMTAB,
*  times 2) followed by the addresses of the operands.
*----------------------------------------------------------------------
VMLOOP   LDX     PIP
         LDAB    0,X
         INX
         STX     PIP
         LDX     #VMTAB
         STX     HP
         ADDB    HP+1
         STAB    HP+1
         BCC     VM1
         INC     HP
VM1      LDX     HP
         LDX     0,X
         JSR     0,X
         BRA     VMLOOP
*  X = TPA = next address (or value) of the program
GETP     LDX     PIP
         LDAA    0,X
         LDAB    1,X
         INX
         INX
         STX     PIP
         STAA    TPA
         STAB    TPA+1
         LDX     TPA
         RTS
*  MASK = next byte
GETM     LDX     PIP
         LDAA    0,X
         STAA    MASK
         INX
         STX     PIP
         RTS
*  operands : floats into A or B, integers into IA or IB
VFA      JSR     GETP
         JMP     FLDA
VFB      JSR     GETP
         JMP     FLDB
VFS      JSR     GETP
         JMP     FSTA
VFBA     JSR     VFB
         BRA     VFA
VIA      JSR     GETP
         LDAA    0,X
         STAA    IA
         LDAA    1,X
         STAA    IA+1
         RTS
VIB      JSR     GETP
         LDAA    0,X
         STAA    IB
         LDAA    1,X
         STAA    IB+1
         RTS
VIBA     JSR     VIB
         BRA     VIA
VIS      JSR     GETP
         LDAA    IA
         STAA    0,X
         LDAA    IA+1
         STAA    1,X
         RTS
VSRC     JSR     GETP
         JMP     SRCA
VDST     JSR     GETP
         JMP     DSTA
*  arithmetic : b a d
HFADD   JSR     VFBA
         JSR     FADD
         JMP     VFS
HFSUB   JSR     VFBA
         JSR     FSUB
         JMP     VFS
HFMUL   JSR     VFBA
         JSR     FMUL
         JMP     VFS
HFDIV   JSR     VFBA
         JSR     FDIV
         JMP     VFS
HIADD   JSR     VIBA
         JSR     IADD
         JMP     VIS
HISUB   JSR     VIBA
         JSR     ISUB
         JMP     VIS
HIMUL   JSR     VIBA
         JSR     IMUL
         JMP     VIS
*  comparisons : mask b a d  (strings : mask a b d)
HFCMP   JSR     GETM
         JSR     VFBA
         JSR     FCMP
         BRA     CMPEND
HICMP   JSR     GETM
         JSR     VIBA
         JSR     ICMP
         BRA     CMPEND
HSCMP   JSR     GETM
         JSR     VSRC
         JSR     VDST
         JSR     SCMP
CMPEND   ANDA    MASK
         BEQ     CMPEND1
         LDAA    #$FF
CMPEND1  STAA    IA
         STAA    IA+1
         JMP     VIS
HAND    JSR     VIBA
         LDAA    IA
         ANDA    IB
         STAA    IA
         LDAA    IA+1
         ANDA    IB+1
         STAA    IA+1
         JMP     VIS
HOR     JSR     VIBA
         LDAA    IA
         ORAA    IB
         STAA    IA
         LDAA    IA+1
         ORAA    IB+1
         STAA    IA+1
         JMP     VIS
HNOT    JSR     VIA
         COM     IA
         COM     IA+1
         JMP     VIS
*  one operand : a d
HFNEG   JSR     VFA
         JSR     FNEG
         JMP     VFS
HINEG   JSR     VIA
         JSR     INEG
         JMP     VIS
HIABS   JSR     VIA
         JSR     IABS
         JMP     VIS
HISGN   JSR     VIA
         JSR     ISGN
         JMP     VIS
HITOF   JSR     VIA
         JSR     ITOF
         JMP     VFS
HFTOI   JSR     VFA
         JSR     FTOI
         JMP     VIS
*  moves : a d
HMOV4   JSR     VSRC
         JSR     VDST
         LDAB    #4
         JMP     BCOPY
HMOV2   JSR     VSRC
         JSR     VDST
         LDAB    #2
         JMP     BCOPY
HMOVS   JSR     VSRC
         JSR     VDST
         JMP     SCOPY
*  arrays : IDX1 i desc, IDX2 i j desc set EA ; then GETx d or PUTx v
HIDX2   JSR     VIA
         JSR     VIB
         BRA     IDX
HIDX1   JSR     VIA
IDX      JSR     GETP
         JSR     ARRADR
         STX     EA
         RTS
HGET4   JSR     VDST
         LDX     EA
         JSR     SRCA
         LDAB    #4
         JMP     BCOPY
HGET2   JSR     VDST
         LDX     EA
         JSR     SRCA
         LDAB    #2
         JMP     BCOPY
HGETS   JSR     VDST
         LDX     EA
         JSR     SRCA
         JMP     SCOPY
HPUT4   JSR     VSRC
         LDX     EA
         JSR     DSTA
         LDAB    #4
         JMP     BCOPY
HPUT2   JSR     VSRC
         LDX     EA
         JSR     DSTA
         LDAB    #2
         JMP     BCOPY
HPUTS   JSR     VSRC
         LDX     EA
         JSR     DSTA
         JMP     SCOPY
*  strings
HAPP    JSR     VSRC
         JSR     VDST
         JMP     SAPP
HSUB    JSR     VSRC
         JSR     VIA
         JSR     VIB
         JSR     VDST
         JMP     SSUB
HRIGHT  JSR     VSRC
         JSR     VIB
         JSR     VDST
         JMP     SRIGHT
HLEN    JSR     VSRC
         JSR     SLENF
         JSR     ITOF
         JMP     VFS
HASC    JSR     VSRC
         JSR     SASC
         JSR     ITOF
         JMP     VFS
HCHR    JSR     VIA
         JSR     VDST
         JMP     SCHR
HSTR    JSR     VFA
         JSR     VDST
         JMP     SSTR
HTRUNC  JSR     VFA
         JSR     FTRUNC
         JMP     VIS
*  control
HLINE   JSR     GETP
         STX     LINENO
         RTS
SETIP    LDAA    TPA
         STAA    PIP
         LDAA    TPA+1
         STAA    PIP+1
         RTS
HJMP     JSR     GETP
         BRA     SETIP
HJZ     JSR     VIA
         JSR     GETP
         LDAA    IA
         ORAA    IA+1
         BEQ     SETIP
         RTS
HJNZ    JSR     VIA
         JSR     GETP
         LDAA    IA
         ORAA    IA+1
         BNE     SETIP
         RTS
HBRK    JMP     CHKBRK
HGOSUB  JSR     GETP
         STX     TARGET
         LDX     PIP
         JSR     GPUSH
         LDX     TARGET
         STX     PIP
         RTS
HRET    JMP     GRET
HEND    JMP     RTEND
*  PRINT
HPRF    JSR     VFA
         JMP     PRFLT
HPRI    JSR     VIA
         JSR     ITOF
         JMP     PRFLT
HPRS    JSR     GETP
         JMP     PRSTR
HTAB    JMP     PRTAB
HCOL    JSR     VIA
         JMP     PRCOL
HNL     JMP     CRLF
*<VM
*>VMINPUT
HINP    JSR     GETP
         JSR     PRSTR
         JMP     INPBEG
HINB    JMP     INPBEG
HINF    JSR     GETM
         JSR     INPNUM
         JMP     VFS
HINI    JSR     GETM
         JSR     INPNUM
         JSR     FTOI
         JMP     VIS
HINS    JSR     GETM
         JSR     VDST
         JMP     INPSTR
HVAL    JSR     VSRC
         JSR     SVAL
         JMP     VFS
*<VMINPUT
*>READ
*----------------------------------------------------------------------
*  READ and DATA. The items are strings, one after the other ; H'FF'
*  and an address : the next item is there ; H'FE' : no more items.
*----------------------------------------------------------------------
RESTOR   LDX     #DSTART
         STX     DPTR
         RTS
*
*  copy the next item to the string [PDST]
SREAD    LDX     DPTR
         LDAA    0,X
         CMPA    #$FE
         BEQ     ERDATA
         CMPA    #$FF
         BNE     SREAD1
         LDAA    1,X               follow the link
         LDAB    2,X
         STAA    DPTR
         STAB    DPTR+1
         BRA     SREAD
SREAD1   STX     PSRC
         ADDA    DPTR+1            length and characters
         STAA    DPTR+1
         BCC     SREAD2
         INC     DPTR
SREAD2   LDX     DPTR
         INX
         STX     DPTR
         JMP     SCOPY
ERDATA   LDX     #MSGOD
         JMP     RTERR
*<READ
*>VMREAD
HREAD   JSR     VDST
         JMP     SREAD
HRESTOR JMP     RESTOR
*<VMREAD
*>ZPMATH
*  variables of the mathematics (zero page)
SEED     RMB     3
FRAC     RMB     3
ACC      RMB     3
DIGSAV   RMB     1
SQEXP    RMB     1
SQPOS    RMB     1
SQDIG    RMB     1
PCOUNT   RMB     1
PNEG     RMB     1
PBASE    RMB     4
PRES     RMB     4
QD       RMB     14
REMD     RMB     9
ROOT     RMB     9
TD       RMB     9
*  trigonometry, logarithms : codes of the functions
FSIN     EQU     $98
FCOS     EQU     $99
FTAN     EQU     $9A
FATN     EQU     $9B
FLOG     EQU     $9C
FEXP     EQU     $9D
*  offsets of the 18 digit work registers in WREG
WX       EQU     0
WY       EQU     18
WT       EQU     36
WS       EQU     54
WR       EQU     72
WU       EQU     90
WMA      EQU     108               used by WMUL and WDIV
WZ       EQU     126
WPA      RMB     2                 pointer to a digit of the first register
WPB      RMB     2                 pointer to a digit of the second one
WTMP     RMB     2
WKX      RMB     2                 high byte always 0, index in the low one
WCY      RMB     1                 carry
WN       RMB     1
WI       RMB     1
WMO      RMB     1                 WMUL, WDIV
WMI      RMB     1
WMC      RMB     1
WDST     RMB     1
MRET     RMB     1                 0 : function, 1, 2 : used by ^
MJ       RMB     1
MK       RMB     1
MQ       RMB     1                 quadrant
MSC      RMB     1                 0 : sine series, 1 : cosine
MD       RMB     1
MNEG     RMB     1
MINV     RMB     1
MPASS    RMB     1
MNJ      EQU     TD                6 counts, SQR is not running
MPEXP    EQU     QD                ^ : the exponent, 4 bytes
*<ZPMATH
*>VMMATH
HPOW     JSR     VFBA
         JSR     RPOW
         JMP     VFS
HABS     JSR     VFA
         CLR     ASIGN
         JMP     VFS
HSGN     JSR     VFA
         JSR     FNSGN
         JMP     VFS
HINT     JSR     VFA
         JSR     FNINT
         JMP     VFS
HROUND   JSR     VFA
         JSR     FNROUND
         JMP     VFS
HSQR     JSR     VFA
         JSR     FNSQR
         JMP     VFS
HRND     JSR     VFA
         JSR     FNRND
         JMP     VFS
HSIN     JSR     VFA
         LDAA    #FSIN
         STAA    FCODE
         JSR     MATHFN
         JMP     VFS
HCOS     JSR     VFA
         LDAA    #FCOS
         STAA    FCODE
         JSR     MATHFN
         JMP     VFS
HTAN     JSR     VFA
         LDAA    #FTAN
         STAA    FCODE
         JSR     MATHFN
         JMP     VFS
HATN     JSR     VFA
         LDAA    #FATN
         STAA    FCODE
         JSR     MATHFN
         JMP     VFS
HLOG     JSR     VFA
         LDAA    #FLOG
         STAA    FCODE
         JSR     MATHFN
         JMP     VFS
HEXP     JSR     VFA
         LDAA    #FEXP
         STAA    FCODE
         JSR     MATHFN
         JMP     VFS
*<VMMATH
*>MATH
*----------------------------------------------------------------------
*  Mathematics
*----------------------------------------------------------------------
*  INT : the digits after the point are dropped (INT(-8.54) = -8)
FNINT    LDAA    AEXP
         CMPA    #64
         BCS     INTZERO           smaller than 1
         CMPA    #68
         BHI     INTRET            no digit after the point
         SUBA    #62               first digit to drop
         STAA    XW+1
         LDX     XW
INTCLR   CLR     AD,X
         INX
         CPX     #9
         BNE     INTCLR
INTRET   RTS
INTZERO  JMP     ACLR
*
*  ROUND : nearest integer, a half goes away from zero
*  (add 0.5 with the sign of X, then drop the decimals)
FNROUND  LDAA    AEXP
         CMPA    #68
         BHI     INTRET            already an integer
         JSR     ATOB              B = X
         LDAA    ASIGN             packed 0.5 with the sign of X
         ORAA    #$3F
         STAA    PNUM
         LDAA    #$50
         STAA    PNUM+1
         CLR     PNUM+2
         CLR     PNUM+3
         JSR     UNPACK
         JSR     FADD
         BRA     FNINT
*
*  SGN : -1, 0 or 1
FNSGN    TST     AD+1
         BEQ     SGNRET            A is zero
         LDAA    ASIGN
         PSHA
         JSR     ACLR
         LDAA    #1
         STAA    AD+1
         LDAA    #64
         STAA    AEXP
         PULA
         STAA    ASIGN
SGNRET   RTS
*
*  SQR : exact square root, one digit at a time.
*  The digits of X are taken two by two ; for each pair the odd
*  numbers 20*ROOT+1, 20*ROOT+3 ... are subtracted from the remainder,
*  the number of subtractions is the next digit of the root.
FNSQR    TST     AD+1
         BEQ     SGNRET            SQR(0) = 0
         TST     ASIGN
         BEQ     SQ1
         JMP     ERVAL             negative
SQ1      LDX     #14               clear the pairs
SQCLQ    CLR     QD-1,X
         DEX
         BNE     SQCLQ
         LDX     #9                clear remainder and root
SQCLR    CLR     REMD-1,X
         CLR     ROOT-1,X
         DEX
         BNE     SQCLR
         LDAA    AEXP              odd exponent : first pair is D1 D2
         ANDA    #1                even exponent : it is 0 D1
         BEQ     SQEVEN
         LDX     #0
SQODD1   LDAA    AD+1,X
         STAA    QD,X
         INX
         CPX     #6
         BNE     SQODD1
         BRA     SQEXPO
SQEVEN   LDX     #1
SQEVN1   LDAA    AD,X
         STAA    QD,X
         INX
         CPX     #7
         BNE     SQEVN1
SQEXPO   LDAA    AEXP              exponent of the root : half of it
         ADDA    #64
         ANDA    #$FE
         LSRA
         STAA    SQEXP
         CLR     SQPOS             position of the pair
*        REM = REM * 100 + pair
SQPAIR   LDX     #0
SQSHR    LDAA    REMD+2,X
         STAA    REMD,X
         INX
         CPX     #7
         BNE     SQSHR
         LDAB    SQPOS
         STAB    XW+1
         LDX     XW
         LDAA    QD,X
         STAA    REMD+7
         LDAA    QD+1,X
         STAA    REMD+8
*        T = 20 * ROOT + 1
         LDX     #9
         CLRB                      carry
SQDBL    LDAA    ROOT-1,X
         ADDA    ROOT-1,X
         ABA
         CLRB
         CMPA    #10
         BCS     SQDBLP
         SUBA    #10
         INCB
SQDBLP   STAA    TD-1,X
         DEX
         BNE     SQDBL
         LDX     #0
SQSHT    LDAA    TD+1,X
         STAA    TD,X
         INX
         CPX     #8
         BNE     SQSHT
         LDAA    #1
         STAA    TD+8
         CLR     SQDIG             the next digit of the root
SQCMP    LDX     #0                REM >= T ?
SQCLP    LDAA    REMD,X
         CMPA    TD,X
         BHI     SQSUB
         BCS     SQSTOP
         INX
         CPX     #9
         BNE     SQCLP
SQSUB    LDX     #9                REM = REM - T
         CLRB                      borrow
SQSLP    LDAA    REMD-1,X
         SBA
         SUBA    TD-1,X
         CLRB
         CMPA    #10
         BCS     SQSPUT
         ADDA    #10
         INCB
SQSPUT   STAA    REMD-1,X
         DEX
         BNE     SQSLP
         LDX     #8                T = T + 2
         LDAA    TD+8
         ADDA    #2
SQINC    CMPA    #10
         BCS     SQINCE
         SUBA    #10
         STAA    TD,X
         DEX
         LDAA    TD,X
         INCA
         BRA     SQINC
SQINCE   STAA    TD,X
         INC     SQDIG
         BRA     SQCMP
SQSTOP   LDX     #0                ROOT = ROOT * 10 + digit
SQSHP    LDAA    ROOT+1,X
         STAA    ROOT,X
         INX
         CPX     #8
         BNE     SQSHP
         LDAA    SQDIG
         STAA    ROOT+8
         LDAA    SQPOS
         ADDA    #2
         STAA    SQPOS
         CMPA    #14               7 digits : one more for the rounding
         BEQ     SQDONE
         JMP     SQPAIR
SQDONE   JSR     ACLR
         LDX     #1
SQRES    LDAA    ROOT+1,X
         STAA    AD,X
         INX
         CPX     #8
         BNE     SQRES
         LDAA    SQEXP
         STAA    AEXP
         JMP     NORM
*
*  RND(x) : 0 <= result < 1. A negative x first sets the seed.
*  SEED = SEED * H'010101' + H'276D3B' (modulo 2 power 24)
FNRND    TST     ASIGN
         BEQ     RNDNEXT
         JSR     PACK
         LDAA    PNUM+1
         STAA    SEED
         LDAA    PNUM+2
         STAA    SEED+1
         LDAA    PNUM+3
         STAA    SEED+2
RNDNEXT  LDAA    SEED              high byte += middle + low
         ADDA    SEED+1
         ADDA    SEED+2
         STAA    SEED
         LDAA    SEED+1            middle += low
         ADDA    SEED+2
         STAA    SEED+1
         LDAA    SEED
         ADCA    #0
         STAA    SEED
         LDAA    SEED+2            add the constant
         ADDA    #$3B
         STAA    SEED+2
         LDAA    SEED+1
         ADCA    #$6D
         STAA    SEED+1
         LDAA    SEED
         ADCA    #$27
         STAA    SEED
*        6 decimal digits of SEED / 2 power 24
         LDAA    SEED
         STAA    FRAC
         LDAA    SEED+1
         STAA    FRAC+1
         LDAA    SEED+2
         STAA    FRAC+2
         JSR     ACLR
         LDAA    #1                digit index
         STAA    PIDX
RNDDIG   CLR     ACC               ACC = FRAC * 10, DIGSAV = overflow
         CLR     ACC+1
         CLR     ACC+2
         CLR     DIGSAV
         LDAA    #10
         STAA    COUNT
RNDADD   LDAA    ACC+2
         ADDA    FRAC+2
         STAA    ACC+2
         LDAA    ACC+1
         ADCA    FRAC+1
         STAA    ACC+1
         LDAA    ACC
         ADCA    FRAC
         STAA    ACC
         BCC     RNDNOC
         INC     DIGSAV
RNDNOC   DEC     COUNT
         BNE     RNDADD
         LDAA    ACC
         STAA    FRAC
         LDAA    ACC+1
         STAA    FRAC+1
         LDAA    ACC+2
         STAA    FRAC+2
         LDAB    PIDX
         STAB    XW+1
         LDX     XW
         LDAA    DIGSAV
         STAA    AD,X
         INC     PIDX
         LDAA    PIDX
         CMPA    #7
         BNE     RNDDIG
         LDAA    #63
         STAA    AEXP
         JMP     NORM
*
*  A ^ B : the exponent must be an integer
RPOW     CLR     PCOUNT
         CLR     PNEG
         TST     BD+1
         BEQ     PWGO              B = 0 : the result is 1
         LDAA    BEXP
         CMPA    #64
         BCS     POWF              smaller than 1
         CMPA    #69
         BHI     PWINT             no digit after the point
         SUBA    #62               first digit after the point
         STAA    XW+1
         LDX     XW
PWSCAN   LDAA    BD,X
         BNE     POWF              not an integer
         INX
         CPX     #9
         BNE     PWSCAN
PWINT    LDAA    BEXP
         CMPA    #66
         BHI     PWERR             more than 3 digits
         SUBA    #63               number of integer digits
         STAA    PINT
         LDX     #1
PWDIG    LDAA    PCOUNT            PCOUNT = PCOUNT * 10 + digit
         CMPA    #25
         BHI     PWERR
         STAA    PRTMP
         ASLA
         ASLA
         ADDA    PRTMP             x5
         ASLA                      x10
         ADDA    BD,X
         STAA    PCOUNT
         INX
         DEC     PINT
         BNE     PWDIG
PWFRAC   CPX     #9                no digit may follow
         BEQ     PWSIGN
         LDAA    BD,X
         BNE     PWVAL
         INX
         BRA     PWFRAC
PWVAL    JMP     ERVAL
PWERR    JMP     ERMATH
*  not an integer exponent : not yet available
POWF     JMP     POWFX
PWSIGN   LDAA    BSIGN
         STAA    PNEG
PWGO     JSR     PACK              keep the base
         LDX     #4
PWKEEP   LDAA    PNUM-1,X
         STAA    PBASE-1,X
         DEX
         BNE     PWKEEP
         JSR     PWONE             A = 1
         JSR     PWSAVE
PWLOOP   TST     PCOUNT
         BEQ     PWDONE
         DEC     PCOUNT
         LDX     #4
PWB      LDAA    PBASE-1,X
         STAA    PNUM-1,X
         DEX
         BNE     PWB
         JSR     UNPACK
         JSR     ATOB              B = base
         JSR     PWLOAD            A = result
         JSR     FMUL
         TST     ERRFL
         BNE     PWERR
         JSR     PWSAVE
         BRA     PWLOOP
PWDONE   TST     PNEG
         BEQ     PWRES
         JSR     PWLOAD            1 / result
         JSR     ATOB
         JSR     PWONE
         JMP     FDIV
PWRES    JMP     PWLOAD
*
PWONE    JSR     ACLR
         LDAA    #1
         STAA    AD+1
         LDAA    #64
         STAA    AEXP
         RTS
PWSAVE   JSR     PACK
         LDX     #4
PWSV     LDAA    PNUM-1,X
         STAA    PRES-1,X
         DEX
         BNE     PWSV
         RTS
PWLOAD   LDX     #4
PWLD     LDAA    PRES-1,X
         STAA    PNUM-1,X
         DEX
         BNE     PWLD
         JMP     UNPACK
*----------------------------------------------------------------------
*  18 digit registers : WREG holds 8 numbers, WX ... WZ are the offsets.
*  The digit 0 is the most significant. A = first register, B = second.
*----------------------------------------------------------------------
WREG     RMB     144
*
*  X = WREG + A
WPTR     ADDA    #WREG&255
         STAA    WTMP+1
         LDAA    #WREG/256
         ADCA    #0
         STAA    WTMP
         LDX     WTMP
         RTS
*  WPA, WPB = the first digit of the registers A and B
WSETS    PSHB
         BSR     WPTR
         STX     WPA
         PULA
         BSR     WPTR
         STX     WPB
         RTS
*  WPA, WPB = the last digit of the registers A and B
WSETE    PSHB
         ADDA    #17
         BSR     WPTR
         STX     WPA
         PULA
         ADDA    #17
         BSR     WPTR
         STX     WPB
         RTS
*
*  A = 0
WCLR     JSR     WSETS
         LDX     WPA
         LDAB    #18
WCLRL    CLR     0,X
         INX
         DECB
         BNE     WCLRL
         RTS
*
*  A = B
WCPY     JSR     WSETS
         LDAB    #18
WCPYL    LDX     WPB
         LDAA    0,X
         INX
         STX     WPB
         LDX     WPA
         STAA    0,X
         INX
         STX     WPA
         DECB
         BNE     WCPYL
         RTS
*
*  A = A + B
WADD     JSR     WSETE
         CLR     WCY
         LDAB    #18
         STAB    WI
WADDL    LDX     WPB
         LDAA    0,X
         DEX
         STX     WPB
         LDX     WPA
         ADDA    0,X
         ADDA    WCY
         CLR     WCY
         CMPA    #10
         BCS     WADDS
         SUBA    #10
         INC     WCY
WADDS    STAA    0,X
         DEX
         STX     WPA
         DEC     WI
         BNE     WADDL
         RTS
*
*  A = A - B (A >= B)
WSUB     JSR     WSETE
         CLR     WCY
         LDAB    #18
         STAB    WI
WSUBL    LDX     WPA
         LDAA    0,X
         LDX     WPB
         SUBA    0,X
         DEX
         STX     WPB
         SUBA    WCY
         CLR     WCY
         CMPA    #10               unsigned : a negative digit is big
         BCS     WSUBS
         ADDA    #10
         INC     WCY
WSUBS    LDX     WPA
         STAA    0,X
         DEX
         STX     WPA
         DEC     WI
         BNE     WSUBL
         RTS
*
*  compare A with B : BCS lower, BEQ equal, BHI higher
WCMP     JSR     WSETS
         LDAB    #18
WCMPL    LDX     WPA
         LDAA    0,X
         INX
         STX     WPA
         LDX     WPB
         CMPA    0,X
         BNE     WCMPR
         INX
         STX     WPB
         DECB
         BNE     WCMPL
WCMPR    RTS
*
*  Z = 1 when A = 0
WTSTZ    JSR     WSETS
         LDX     WPA
         LDAB    #18
WTSTL    LDAA    0,X
         BNE     WTSTR
         INX
         DECB
         BNE     WTSTL
WTSTR    RTS
*
*  A = B shifted WN places to the right (A may be B)
WSHR     ADDA    #17
         PSHA
         TBA
         ADDA    #17
         SUBA    WN
         JSR     WPTR
         STX     WPB
         PULA
         JSR     WPTR
         STX     WPA
         LDAB    #18
         SUBB    WN
WSHRL    LDX     WPB
         LDAA    0,X
         DEX
         STX     WPB
         LDX     WPA
         STAA    0,X
         DEX
         STX     WPA
         DECB
         BNE     WSHRL
         LDAB    WN
         BEQ     WSHRX
WSHRZ    LDX     WPA
         CLR     0,X
         DEX
         STX     WPA
         DECB
         BNE     WSHRZ
WSHRX    RTS
*
*  A = A * 10
WSHL     JSR     WSETS
         LDX     WPA
         LDAB    #17
WSHLL    INX
         LDAA    0,X
         DEX
         STAA    0,X
         INX
         DECB
         BNE     WSHLL
         CLR     0,X
         RTS
*
*  A = A / WN, WN from 1 to 25
WDIVI    JSR     WSETS
         LDX     WPA
         LDAB    #18
         STAB    WI
         CLRB                      remainder
WDVL     TBA                       remainder * 10 + digit
         ASLA
         ASLA
         ABA
         ASLA
         ADDA    0,X
         CLR     WCY               quotient digit
WDVS     CMPA    WN
         BCS     WDVP
         SUBA    WN
         INC     WCY
         BRA     WDVS
WDVP     TAB
         LDAA    WCY
         STAA    0,X
         INX
         DEC     WI
         BNE     WDVL
         RTS
*
*  A = A * B, B < 10 : 13 digits of the multiplier
WMUL     STAA    WDST
         STAB    WMO
         LDAA    #WMA              multiplicand
         LDAB    WDST
         JSR     WCPY
         LDAA    WDST
         JSR     WCLR
         LDAA    #1
         STAA    WN
         LDAA    #17               digit of the multiplier
         STAA    WMI
WMULD    LDAA    WDST              product = product / 10
         TAB
         JSR     WSHR
         LDAA    WMO
         ADDA    WMI
         JSR     WPTR
         LDAA    0,X
         STAA    WMC
WMULR    LDAA    WMC
         BEQ     WMULN
         DEC     WMC
         LDAA    WDST
         LDAB    #WMA
         JSR     WADD
         BRA     WMULR
WMULN    DEC     WMI
         LDAA    WMI
         CMPA    #4                the units digit is number 5
         BNE     WMULD
         RTS
*
*  A = A / B, the quotient must be less than 10
WDIV     STAA    WDST
         STAB    WMO
         LDAA    #WMA              quotient
         JSR     WCLR
         LDAA    #5
         STAA    WMI
WDIVD    CLR     WMC
WDIVS    LDAA    WDST
         LDAB    WMO
         JSR     WCMP
         BCS     WDIVN
         LDAA    WDST
         LDAB    WMO
         JSR     WSUB
         INC     WMC
         BRA     WDIVS
WDIVN    LDAA    #WMA
         ADDA    WMI
         JSR     WPTR
         LDAA    WMC
         STAA    0,X
         LDAA    WDST
         JSR     WSHL
         INC     WMI
         LDAA    WMI
         CMPA    #18
         BNE     WDIVD
         LDAA    WDST
         LDAB    #WMA
         JMP     WCPY
*
*  A = constant at offset B of LNTAB, ATTAB, TPTAB
WLDLN    LDX     #LNTAB
         BRA     WLDT
WLDAT    LDX     #ATTAB
         BRA     WLDT
WLDTP    LDX     #TPTAB
WLDT     STX     WPB
         PSHA
         TBA
         ADDA    WPB+1
         STAA    WPB+1
         BCC     WLDT1
         INC     WPB
WLDT1    PULA
         JSR     WPTR
         STX     WPA
         LDAB    #18
WLDL     LDX     WPB
         LDAA    0,X
         INX
         STX     WPB
         LDX     WPA
         STAA    0,X
         INX
         STX     WPA
         DECB
         BNE     WLDL
         RTS
*
*  B = 18 * MJ
MUL18    LDAB    MJ
         ASLB
         TBA
         ASLB
         ASLB
         ASLB
         ABA
         TAB
         RTS
*  X = MJ
MJX      CLR     WKX
         LDAA    MJ
         STAA    WKX+1
         LDX     WKX
         RTS
*
*  A = |A|, A < 1E6
FTOW     STAA    WDST
         JSR     WCLR
         CLR     WKX
         LDAA    #68               WN + k = place of the digit k
         SUBA    AEXP
         STAA    WN
         LDAA    #1
         STAA    WKX+1
FTOWL    LDAA    WKX+1
         ADDA    WN
         CMPA    #18               outside : too small
         BCC     FTOWN
         ADDA    WDST
         STAA    WI
         LDX     WKX
         LDAB    AD,X
         LDAA    WI
         JSR     WPTR
         STAB    0,X
FTOWN    INC     WKX+1
         LDAA    WKX+1
         CMPA    #7
         BNE     FTOWL
         RTS
*
*  A = register A, rounded to 6 digits, positive
WTOF     STAA    WDST
         JSR     ACLR
         CLR     WKX
         CLR     WN                first non zero digit
WTOFS    LDAA    WN
         ADDA    WDST
         JSR     WPTR
         LDAA    0,X
         BNE     WTOFF
         INC     WN
         LDAA    WN
         CMPA    #18
         BNE     WTOFS
         RTS                       zero
WTOFF    LDAA    #69
         SUBA    WN
         STAA    AEXP
         LDAA    #1                6 digits and one to round
         STAA    WKX+1
WTOFC    LDAA    WN
         ADDA    WKX+1
         SUBA    #1
         CMPA    #18
         BCC     WTOFE
         ADDA    WDST
         JSR     WPTR
         LDAA    0,X
         LDX     WKX
         STAA    AD,X
WTOFE    INC     WKX+1
         LDAA    WKX+1
         CMPA    #8
         BNE     WTOFC
         JMP     NORM
*
*  the argument is in A
MATHFN   CLR     MRET
         CLR     MPASS
         LDAA    ASIGN
         STAA    MNEG
         LDAA    FCODE
         CMPA    #FEXP
         BNE     MF1
         JMP     MEXP
MF1      CMPA    #FLOG
         BNE     MF2
         JMP     MLOG
MF2      CMPA    #FCOS
         BEQ     MCOS
*        SIN TAN ATN : x itself when it is very small
         TST     AD+1
         BNE     MF3
         RTS
MF3      LDAA    AEXP
         CMPA    #61
         BCC     MF4
         RTS
MF4      LDAA    FCODE
         CMPA    #FATN
         BNE     MTRIG
         JMP     MATN
*
MCOS     TST     AD+1
         BEQ     MONE
         LDAA    AEXP
         CMPA    #61
         BCC     MTRIG
MONE     JMP     PWONE
*
*  WX = |x| modulo 2 pi, then the quadrant
MTRIG    LDAA    AEXP
         CMPA    #69               1000000 and more : no digit left
         BLS     MTR1
         JMP     ERVAL
MTR1     LDAA    #WX
         JSR     FTOW
         LDAA    #4                2 pi * 10000, then * 1000 ...
         STAA    MK
MRED     LDAA    #WT
         LDAB    MK
         JSR     WLDTP
MREDS    LDAA    #WX
         LDAB    #WT
         JSR     WCMP
         BCS     MREDN
         LDAA    #WX
         LDAB    #WT
         JSR     WSUB
         BRA     MREDS
MREDN    DEC     MK
         BPL     MRED
         LDAA    #WT               pi / 2
         LDAB    #108
         JSR     WLDAT
         CLR     MQ
MQUAD    LDAA    #WX
         LDAB    #WT
         JSR     WCMP
         BCS     MQDONE
         LDAA    #WX
         LDAB    #WT
         JSR     WSUB
         INC     MQ
         BRA     MQUAD
MQDONE   LDAA    FCODE             COS(x) = SIN(x + pi / 2)
         CMPA    #FCOS
         BNE     MOCT
         INC     MQ
         CLR     MNEG              and COS(-x) = COS(x)
MOCT     LDAA    MQ                in the odd quadrants SIN <-> COS
         ANDA    #1
         STAA    MSC               series used : 0 sine, 1 cosine
         LDAA    #WT               above pi / 4 : use pi / 2 - x
         CLRB
         JSR     WLDAT             pi / 4
         LDAA    #WX
         LDAB    #WT
         JSR     WCMP
         BLS     MSIGN
         LDAA    #WT
         LDAB    #108
         JSR     WLDAT
         LDAA    #WT
         LDAB    #WX
         JSR     WSUB
         LDAA    #WX
         LDAB    #WT
         JSR     WCPY
         LDAA    MSC
         EORA    #1
         STAA    MSC
MSIGN    LDAA    #WR               WR = x
         LDAB    #WX
         JSR     WCPY
         LDAA    #WU               WU = x * x
         LDAB    #WX
         JSR     WCPY
         LDAA    #WU
         LDAB    #WR
         JSR     WMUL
*        sine, cosine : negative in the quadrants 2 and 3
*        tangent      : negative in the quadrants 1 and 3
         LDAB    MQ
         ANDB    #2
         LDAA    FCODE
         CMPA    #FTAN
         BNE     MSNEG
         LDAB    MQ
         ANDB    #1
MSNEG    TSTB
         BEQ     MSER
         LDAA    MNEG
         EORA    #$80
         STAA    MNEG
*        WS = sum, WT = term of the series
MSER     LDAA    MSC
         BEQ     MSSIN
         LDAA    #WT               cosine : first term 1
         JSR     WCLR
         LDAA    #1
         STAA    WREG+WT+5
         LDAA    #1                then / (1 * 2), / (3 * 4) ...
         BRA     MSGO
MSSIN    LDAA    #WT               sine : first term x
         LDAB    #WR
         JSR     WCPY
         LDAA    #2                then / (2 * 3), / (4 * 5) ...
MSGO     STAA    MD
         LDAA    #WS
         LDAB    #WT
         JSR     WCPY
         CLR     MK                0 : subtract the next term
MSLOOP   LDAA    #WT
         LDAB    #WU
         JSR     WMUL
         LDAA    MD
         STAA    WN
         LDAA    #WT
         JSR     WDIVI
         LDAA    MD
         INCA
         STAA    WN
         LDAA    #WT
         JSR     WDIVI
         LDAA    #WT
         JSR     WTSTZ
         BEQ     MSEND
         LDAA    #WS
         LDAB    #WT
         TST     MK
         BNE     MSADD
         JSR     WSUB
         BRA     MSNEXT
MSADD    JSR     WADD
MSNEXT   LDAA    MK
         EORA    #1
         STAA    MK
         LDAA    MD
         ADDA    #2
         STAA    MD
         JMP     MSLOOP
MSEND    LDAA    FCODE
         CMPA    #FTAN
         BEQ     MTAN
         LDAA    #WS
         JSR     WTOF
         JMP     MFIN
*        TAN : first the sine or cosine of the denominator
MTAN     TST     MPASS
         BNE     MTAN2
         LDAA    #1
         STAA    MPASS
         LDAA    #WZ               keep the first one
         LDAB    #WS
         JSR     WCPY
         LDAA    MSC               and compute the other one
         EORA    #1
         STAA    MSC
         JMP     MSER
*        WZ = the series asked first, WS = the other one
MTAN2    LDAA    #WS
         JSR     WTOF
         JSR     ATOB              B = divisor
         LDAA    #WZ
         JSR     WTOF
         JSR     FDIV
         TST     ERRFL
         BNE     MTERR
         BRA     MFIN
MTERR    JMP     ERMATH
*
*        give A the sign MNEG, unless it is zero
MFIN     TST     AD+1
         BEQ     MFRET
         LDAA    MNEG
         STAA    ASIGN
MFRET    RTS
*
*  ATN : rotate (WX, WY) = (1, x) down to angle 0, sum the angles
MATN     CLR     MINV
         CLR     ASIGN
         LDAA    AEXP
         CMPA    #64
         BCS     MATSM
         JSR     ATOB              x >= 1 : use 1 / x
         JSR     PWONE
         JSR     FDIV
         LDAA    #1
         STAA    MINV
MATSM    LDAA    #WY
         JSR     FTOW
         LDAA    #WX
         JSR     WCLR
         LDAA    #1
         STAA    WREG+WX+5
         LDAA    #WS               the angle
         JSR     WCLR
         CLR     MJ
MATJ     LDAA    MJ                WT = X * 10^-j
         STAA    WN
         LDAA    #WT
         LDAB    #WX
         JSR     WSHR
         LDAA    #WY
         LDAB    #WT
         JSR     WCMP
         BCS     MATNX
         LDAA    MJ                WU = Y * 10^-j
         STAA    WN
         LDAA    #WU
         LDAB    #WY
         JSR     WSHR
         LDAA    #WY
         LDAB    #WT
         JSR     WSUB
         LDAA    #WX
         LDAB    #WU
         JSR     WADD
         JSR     MUL18             angle = angle + atan(10^-j)
         LDAA    #WT
         JSR     WLDAT
         LDAA    #WS
         LDAB    #WT
         JSR     WADD
         JMP     MATJ
MATNX    INC     MJ
         LDAA    MJ
         CMPA    #6
         BEQ     MATEND
         JMP     MATJ
MATEND   LDAA    #WY               what is left is Y / X
         LDAB    #WX
         JSR     WDIV
         LDAA    #WS
         LDAB    #WY
         JSR     WADD
         TST     MINV
         BEQ     MATOUT
         LDAA    #WT               pi / 2 - angle
         LDAB    #108
         JSR     WLDAT
         LDAA    #WT
         LDAB    #WS
         JSR     WSUB
         LDAA    #WS
         LDAB    #WT
         JSR     WCPY
MATOUT   LDAA    #WS
         JSR     WTOF
         JMP     MFIN
*
*  LOG : x = m * 10^e. m is multiplied by (1 + 10^-j) up to 10
MLOG     TST     AD+1
         BNE     ML1
         JMP     ERVAL
ML1      TST     ASIGN
         BEQ     ML2
         JMP     ERVAL
ML2      LDAA    AEXP
         STAA    MQ                e + 64
         LDAA    #64               A = m
         STAA    AEXP
         LDAA    #WY
         JSR     FTOW
         LDAA    #WS               ln m = 0 when m = 1
         JSR     WCLR
         LDAA    #WT
         JSR     WCLR
         LDAA    #1
         STAA    WREG+WT+5
         LDAA    #WY
         LDAB    #WT
         JSR     WCMP
         BNE     ML3
         JMP     MLEXP
ML3      LDAA    #WS               WS = ln 10
         LDAB    #108
         JSR     WLDLN
         LDAA    #WZ               WZ = 10
         JSR     WCLR
         LDAA    #1
         STAA    WREG+WZ+4
         CLR     MJ
MLJ      LDAA    MJ                WT = y * (1 + 10^-j)
         STAA    WN
         LDAA    #WT
         LDAB    #WY
         JSR     WSHR
         LDAA    #WT
         LDAB    #WY
         JSR     WADD
         LDAA    #WT
         LDAB    #WZ
         JSR     WCMP
         BHI     MLNX
         LDAA    #WY
         LDAB    #WT
         JSR     WCPY
         JSR     MUL18
         LDAA    #WT
         JSR     WLDLN
         LDAA    #WS
         LDAB    #WT
         JSR     WSUB
         JMP     MLJ
MLNX     INC     MJ
         LDAA    MJ
         CMPA    #6
         BEQ     MLREST
         JMP     MLJ
MLREST   LDAA    #WZ               what is left : (10 - y) / 10
         LDAB    #WY
         JSR     WSUB
         LDAA    #1
         STAA    WN
         LDAA    #WZ
         LDAB    #WZ
         JSR     WSHR
         LDAA    #WS
         LDAB    #WZ
         JSR     WSUB
*        add e * ln 10
MLEXP    LDAA    #WT
         LDAB    #108
         JSR     WLDLN
         LDAA    #WX               |e| * ln 10
         JSR     WCLR
         CLR     MNEG
         LDAA    MQ
         SUBA    #64
         STAA    MK
         LDAA    MQ
         CMPA    #64
         BCC     MLEMUL
         LDAA    #64
         SUBA    MQ
         STAA    MK
         LDAA    #$80
         STAA    MNEG
MLEMUL   LDAA    MK
         BEQ     MLESUM
         DEC     MK
         LDAA    #WX
         LDAB    #WT
         JSR     WADD
         BRA     MLEMUL
MLESUM   TST     MNEG
         BNE     MLENEG
         LDAA    #WS
         LDAB    #WX
         JSR     WADD
         BRA     MLOUT
MLENEG   LDAA    #WX               - (|e| * ln 10 - ln m)
         LDAB    #WS
         JSR     WSUB
         LDAA    #WS
         LDAB    #WX
         JSR     WCPY
MLOUT    LDAA    MRET
         CMPA    #1
         BEQ     PWMUL
         LDAA    #WS
         JSR     WTOF
         JMP     MFIN
*
*  ^ : WS = |LOG(A)|, with all its digits. WX = WS * |B|
PWMUL    LDX     #4
PWM2     LDAA    MPEXP-1,X
         STAA    PNUM-1,X
         DEX
         BNE     PWM2
         JSR     UNPACK            A = B
         LDAA    ASIGN
         EORA    MNEG
         STAA    MNEG              sign of the product
         LDAA    AEXP
         STAA    MK
         LDAA    #WX
         JSR     WCLR
PWMUP    LDAA    MK                WS = WS * 10^e
         CMPA    #64
         BLS     PWMDN
         DECA
         STAA    MK
         LDAA    WREG+WS           no room left : too big anyway
         BEQ     PWMUP2
         JMP     MEBIG
PWMUP2   LDAA    #WS
         JSR     WSHL
         BRA     PWMUP
PWMDN    LDAA    MK
         CMPA    #64
         BCC     PWMGO
         INCA
         STAA    MK
         LDAA    #1
         STAA    WN
         LDAA    #WS
         LDAB    #WS
         JSR     WSHR
         BRA     PWMDN
PWMGO    LDAA    #1                the 6 digits of B
         STAA    MJ
PWMDIG   JSR     MJX
         LDAA    AD,X
         STAA    MK
PWMADD   LDAA    MK
         BEQ     PWMNX
         DEC     MK
         LDAA    #WX
         LDAB    #WS
         JSR     WADD
         BRA     PWMADD
PWMNX    LDAA    #1
         STAA    WN
         LDAA    #WS
         LDAB    #WS
         JSR     WSHR
         INC     MJ
         LDAA    MJ
         CMPA    #7
         BNE     PWMDIG
         LDAA    #2
         STAA    MRET
         LDAA    WREG+WX           1000 and more
         ORAA    WREG+WX+1
         ORAA    WREG+WX+2
         BEQ     MEXPW
         JMP     MEBIG
*
*  EXP : |x| = k * ln 10 + r
MEXP     TST     AD+1
         BNE     MEXP1
         JMP     MEONE
MEXP1    LDAA    AEXP
         CMPA    #66
         BLS     MEXP2
         JMP     MEBIG             1000 and more
MEXP2    LDAA    #WX
         JSR     FTOW
MEXPW    LDAA    #WT               100 * ln 10
         LDAB    #108
         JSR     WLDLN
         LDAA    #WT
         JSR     WSHL
         LDAA    #WT
         JSR     WSHL
         CLR     MK                k
         CLR     MJ                0, 1, 2 : hundreds, tens, units
MEKS     LDAA    #WX
         LDAB    #WT
         JSR     WCMP
         BCS     MEKN
         LDAA    #WX
         LDAB    #WT
         JSR     WSUB
         LDAA    MJ
         BEQ     MEK100
         CMPA    #1
         BEQ     MEK10
         LDAA    #1
         BRA     MEKADD
MEK100   LDAA    #100
         BRA     MEKADD
MEK10    LDAA    #10
MEKADD   ADDA    MK
         STAA    MK
         CMPA    #150
         BHI     MEKBIG
         BRA     MEKS
MEKBIG   JMP     MEBIG
MEKN     LDAA    #1
         STAA    WN
         LDAA    #WT
         LDAB    #WT
         JSR     WSHR
         INC     MJ
         LDAA    MJ
         CMPA    #3
         BNE     MEKS
         TST     MNEG              e^-x = 10^-(k+1) * e^(ln 10 - r)
         BEQ     MEDIG
         LDAA    #WX
         JSR     WTSTZ
         BEQ     MEDIG
         INC     MK
         LDAA    #WT
         LDAB    #108
         JSR     WLDLN
         LDAA    #WT
         LDAB    #WX
         JSR     WSUB
         LDAA    #WX
         LDAB    #WT
         JSR     WCPY
*        r = sum of nj * ln(1 + 10^-j) + rest
MEDIG    CLR     MJ
MEDJ     JSR     MJX
         CLR     MNJ,X
         JSR     MUL18
         LDAA    #WT
         JSR     WLDLN
MEDS     LDAA    #WX
         LDAB    #WT
         JSR     WCMP
         BCS     MEDN
         LDAA    #WX
         LDAB    #WT
         JSR     WSUB
         JSR     MJX
         INC     MNJ,X
         BRA     MEDS
MEDN     INC     MJ
         LDAA    MJ
         CMPA    #6
         BNE     MEDJ
         LDAA    #1                y = 1 + rest
         ADDA    WREG+WX+5
         STAA    WREG+WX+5
         CLR     MJ
MEMJ     JSR     MJX               then y = y * (1 + 10^-j), nj times
         LDAA    MNJ,X
         BEQ     MEMN
         DECA
         STAA    MNJ,X
         LDAA    MJ
         STAA    WN
         LDAA    #WT
         LDAB    #WX
         JSR     WSHR
         LDAA    #WX
         LDAB    #WT
         JSR     WADD
         BRA     MEMJ
MEMN     INC     MJ
         LDAA    MJ
         CMPA    #6
         BNE     MEMJ
         LDAA    #WX
         JSR     WTOF
*        add k to the exponent, or subtract it
         TST     MNEG
         BEQ     MEPOS
         LDAA    AEXP
         CMPA    MK
         BCS     MEZERO
         SUBA    MK
         STAA    AEXP
         RTS
MEPOS    LDAA    MK
         CMPA    #64
         BHI     MEERR
         ADDA    AEXP
         CMPA    #127
         BHI     MEERR
         STAA    AEXP
         RTS
MEERR    JMP     ERMATH
MEBIG    TST     MNEG
         BNE     MEZERO
         JMP     ERMATH
MEZERO   JMP     ACLR
MEONE    JMP     PWONE
*
*  A ^ B with B not an integer : EXP(B * LOG(A)), A must be positive
POWFX    TST     AD+1
         BNE     POWF1
         TST     BSIGN             0 ^ B = 0 for B > 0
         BNE     POWFV
         RTS
POWFV    JMP     ERVAL
POWF1    TST     ASIGN
         BNE     POWFV
         JSR     PACK              keep A
         LDX     #4
POWF2    LDAA    PNUM-1,X
         STAA    PBASE-1,X
         DEX
         BNE     POWF2
         JSR     BTOA
         JSR     PACK              keep B
         LDX     #4
POWF3    LDAA    PNUM-1,X
         STAA    MPEXP-1,X
         DEX
         BNE     POWF3
         LDX     #4
POWF4    LDAA    PBASE-1,X
         STAA    PNUM-1,X
         DEX
         BNE     POWF4
         JSR     UNPACK
         LDAA    #1
         STAA    MRET
         JMP     MLOG
*
*  ln(1 + 10^-0), ... ln(1 + 10^-5), ln 10
LNTAB    FCB     0,0,0,0,0,0,6,9,3,1,4,7,1,8,0,5,6,0
         FCB     0,0,0,0,0,0,0,9,5,3,1,0,1,7,9,8,0,4
         FCB     0,0,0,0,0,0,0,0,9,9,5,0,3,3,0,8,5,3
         FCB     0,0,0,0,0,0,0,0,0,9,9,9,5,0,0,3,3,3
         FCB     0,0,0,0,0,0,0,0,0,0,9,9,9,9,5,0,0,0
         FCB     0,0,0,0,0,0,0,0,0,0,0,9,9,9,9,9,5,0
         FCB     0,0,0,0,0,2,3,0,2,5,8,5,0,9,2,9,9,4
*  atan(10^-0), ... atan(10^-5), pi / 2
ATTAB    FCB     0,0,0,0,0,0,7,8,5,3,9,8,1,6,3,3,9,7
         FCB     0,0,0,0,0,0,0,9,9,6,6,8,6,5,2,4,9,1
         FCB     0,0,0,0,0,0,0,0,9,9,9,9,6,6,6,6,8,7
         FCB     0,0,0,0,0,0,0,0,0,9,9,9,9,9,9,6,6,7
         FCB     0,0,0,0,0,0,0,0,0,1,0,0,0,0,0,0,0,0
         FCB     0,0,0,0,0,0,0,0,0,0,1,0,0,0,0,0,0,0
         FCB     0,0,0,0,0,1,5,7,0,7,9,6,3,2,6,7,9,5
*  2 pi : 5 zeros, then 17 digits, read from any of the first places
TPTAB    FCB     0,0,0,0,0,6,2,8,3,1,8
         FCB     5,3,0,7,1,7,9,5,8,6,5
*<MATH
