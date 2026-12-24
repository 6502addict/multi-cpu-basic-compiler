*  rt6809.asm : runtime library of the programs compiled by basc -t 6809p.
*  basc writes this file in front of the compiled program ; the sections
*  between *>NAME and *<NAME are copied when needed. Assemble with as09.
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
*  MACHINE INTERFACE : the bare machine, SBUG (SWTPC S/09)
*  The ACIA of the console (MP-S at $E004) is initialised by SBUG and
*  is used directly : CHIN and COUT keep all the registers but A.
*  SBUG does not echo the input : the runtime echoes it itself.
*======================================================================
ASTAT    EQU     $E004             MP-S ACIA : status
ADATA    EQU     $E005             MP-S ACIA : data
RXRDY    EQU     1
TXRDY    EQU     2
MINIT    RTS
*  back to SBUG : the reset vector, the RAM of the program is kept
MONITOR  JMP     [$FFFE]
*  A = next character of the console
CHIN     LDA     ASTAT
         BITA    #RXRDY
         BEQ     CHIN
         LDA     ADATA
         ANDA    #$7F
         RTS
*  write A
COUT     PSHS    A
COUT1    LDA     ASTAT
         BITA    #TXRDY
         BEQ     COUT1
         PULS    A
         STA     ADATA
         RTS
*
*  stop if Ctrl-C has been typed
CHKBRK   LDA     ASTAT
         BITA    #RXRDY
         BEQ     CHKRET
         LDA     ADATA
         ANDA    #$7F
         CMPA    #CTRLC
         BNE     CHKRET
         JMP     ERBRK
CHKRET   RTS
*<BARE
*>FLEX
*======================================================================
*  MACHINE INTERFACE : FLEX 9 (SWTPC S/09)
*  PUTCHR is the standard routine of FLEX, the input is the one of SBUG.
*  The ACIA is polled only to see a Ctrl-C.
*======================================================================
WARMS    EQU     $CD03             FLEX : back to the commands
PUTCHR   EQU     $CD18             FLEX : write A
ASTAT    EQU     $E004             MP-S ACIA : status
ADATA    EQU     $E005             MP-S ACIA : data
RXRDY    EQU     1
MINIT    RTS
MONITOR  JMP     WARMS
*  the input is the INCH of SBUG (no echo, the runtime echoes itself) : GETCHR of FLEX
*  goes to INCHE, which echoes, through the vector table of SBUG
CHIN     JSR     [$F804]
         ANDA    #$7F
         RTS
COUT     PSHS    X,B
         JSR     PUTCHR
         PULS    B,X
         RTS
*
*  stop if Ctrl-C has been typed
CHKBRK   LDA     ASTAT
         BITA    #RXRDY
         BEQ     CHKRET
         LDA     ADATA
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
RTINIT   LDA     #WRAPV            set by the compiler : option -w
         STA     WRAP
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
MEMCL1   CMPX    PEND
         BEQ     MEMCL2
         CLR     0,X
         LEAX    1,X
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
         LDA     LINENO
         ORA     LINENO+1
         BEQ     RTERR2
         LDX     #MSGIN
         JSR     PRMSG
         LDA     LINENO
         STA     IA
         LDA     LINENO+1
         STA     IA+1
         JSR     ITOF
         JSR     PRNUM
RTERR2   JSR     CRLF
         JMP     MONITOR
*
*  print the text at X, ended by 0
PRMSG    LDA     0,X
         BEQ     PRMSGE
         STX     PTR
         JSR     PUTC
         LDX     PTR
         LEAX    1,X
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
         CMPX    #GSTKE
         BEQ     GPUSHE
         LDA     PTR
         STA     0,X
         LDA     PTR+1
         STA     1,X
         LEAX    1,X
         LEAX    1,X
         STX     GSP
         RTS
GPUSHE   JMP     ERSTK
*  RETURN : PIP = the address on the stack
GRET     LDX     GSP
         CMPX    #GSTK
         BNE     GRET1
         JMP     ERRET
GRET1    LEAX    -1,X
         LEAX    -1,X
         STX     GSP
         LDA     0,X
         STA     PIP
         LDA     1,X
         STA     PIP+1
         RTS
GSTK     RMB     64
GSTKE    EQU     *
*
*----------------------------------------------------------------------
*  Floating point moves and operations
*----------------------------------------------------------------------
*  A = the number at X
FLDA     LDA     0,X
         STA     PNUM
         LDA     1,X
         STA     PNUM+1
         LDA     2,X
         STA     PNUM+2
         LDA     3,X
         STA     PNUM+3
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
         LDA     PNUM
         STA     0,X
         LDA     PNUM+1
         STA     1,X
         LDA     PNUM+2
         STA     2,X
         LDA     PNUM+3
         STA     3,X
         RTS
*
FSUB     JSR     BNEG
         JMP     FADD
*
FNEG     TST     AD+1
         BEQ     FNEGR             zero has no sign
         LDA     ASIGN
         EORA    #$80
         STA     ASIGN
FNEGR    RTS
*
BNEG     LDA     BSIGN
         EORA    #$80
         STA     BSIGN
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
CMPLT    LDA     #1
         RTS
CMPEQ    LDA     #2
         RTS
CMPGT    LDA     #4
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
         LDB     0,X
         CMPB    #SMAX             longer than a string of the program
         BHI     SCOPYE
         INCB
         BRA     BCOPY
SCOPYE   JMP     ERSTR
BCOPY    LDX     PSRC
         LDA     0,X
         LEAX    1,X
         STX     PSRC
         LDX     PDST
         STA     0,X
         LEAX    1,X
         STX     PDST
         DECB
         BNE     BCOPY
         RTS
*
*  compare the string [PSRC] with the string [PDST]
SCMP     LDX     PSRC
         LDA     0,X
         STA     SLEN
         LDX     PDST
         LDA     0,X
         STA     SLEN2
SCMPL    TST     SLEN
         BEQ     SCMPE1
         TST     SLEN2
         BEQ     CMPGT             the second one is shorter
         DEC     SLEN
         DEC     SLEN2
         LDX     PSRC
         LEAX    1,X
         STX     PSRC
         LDA     0,X
         LDX     PDST
         LEAX    1,X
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
         LDA     0,X
         STA     SLEN              length before
         LDX     PSRC
         LDB     0,X
         STB     SLEN2
         ADDB    SLEN
         BCS     SAPPE             more than 255 characters
         CMPB    #SMAX
         BHI     SAPPE
         LDX     PDST
         STB     0,X
         LDB     SLEN2
         BEQ     SAPPR
         LDX     PSRC
         LEAX    1,X
         STX     PSRC
         LDA     PDST+1            PDST = PDST + SLEN + 1
         ADDA    SLEN
         STA     PDST+1
         BCC     SAPP1
         INC     PDST
SAPP1    LDX     PDST
         LEAX    1,X
         STX     PDST
         JMP     BCOPY
SAPPR    RTS
SAPPE    JMP     ERSTR
*
*  RIGHT$ : [PDST] = the last IB characters of [PSRC]
SRIGHT   JSR     SCOUNT
         LDX     PSRC
         LDA     0,X
         STA     SLEN2
         LDB     #1                start
         LDA     CNT
         CMPA    SLEN2
         BCC     SSUB3             all of it
         LDA     SLEN2
         SUBA    CNT
         INCA
         TFR     A,B
         TSTB
         BRA     SSUB3
*  CNT = IB, 255 at most
SCOUNT   LDA     IB
         BMI     SCNTE
         LDB     IB+1
         TSTA
         BEQ     SCNT1
         LDB     #255
SCNT1    STB     CNT
         RTS
SCNTE    JMP     ERVAL
*
*  MID$ : [PDST] = IB characters of [PSRC] from the position IA (1...)
SSUB     JSR     SCOUNT
         LDA     IA
         BMI     SCNTE
         ORA     IA+1
         BEQ     SCNTE
         LDX     PSRC
         LDA     0,X
         STA     SLEN2
         LDB     IA+1
         TST     IA
         BNE     SSUB0             past 255 : nothing
SSUB3    CMPB    SLEN2             B = start
         BLS     SSUB1
SSUB0    CLR     CNT
         LDB     #1
         BRA     SSUB2
SSUB1    LDA     SLEN2             characters available
         PSHS    B
         SUBA    ,S+
         INCA
         CMPA    CNT
         BHI     SSUB2
         STA     CNT
SSUB2    LDX     PDST
         LDA     CNT
         STA     0,X
         BEQ     SSUBR
         LDA     PSRC+1            PSRC = PSRC + start
         PSHS    B
         ADDA    ,S+
         STA     PSRC+1
         BCC     SSUB4
         INC     PSRC
SSUB4    LEAX    1,X               PDST + 1
         STX     PDST
         LDB     CNT
         JMP     BCOPY
SSUBR    RTS
*
*  IA = length of [PSRC]
SLENF    LDX     PSRC
         LDA     0,X
         BRA     SBYTE
*  IA = code of the first character of [PSRC]
SASC     LDX     PSRC
         LDA     0,X
         BEQ     SASCE
         LDA     1,X
SBYTE    STA     IA+1
         CLR     IA
         RTS
SASCE    JMP     ERVAL
*
*  [PDST] = the character of code IA
SCHR     TST     IA
         BNE     SCHRE
         LDX     PDST
         LDA     IA+1
         STA     1,X
         LDA     #1
         STA     0,X
         RTS
SCHRE    JMP     ERVAL
*
*  [PDST] = the number A as PRINT writes it, without the blank
SSTR     TST     ERRFL
         BEQ     SSTR1
         JMP     ERMATH
SSTR1    LDX     PDST
         STX     SDST
         LEAX    1,X
         STX     SWP
         CLR     SLEN
         LDA     #1
         STA     TOSTR
         JSR     PRNUM
         CLR     TOSTR
         LDX     SDST
         LDA     SLEN
         STA     0,X
         RTS
*
*  X = address of the element IA (and IB) of the array described at X :
*  base (2), n1 (2), n2 (2, 0 = one subscript), log2 of the size
ARRADR   LDA     0,X
         STA     ADESC
         LDA     1,X
         STA     ADESC+1
         LDA     2,X
         STA     ADESC+2
         LDA     3,X
         STA     ADESC+3
         LDA     4,X
         STA     ADESC+4
         LDA     5,X
         STA     ADESC+5
         LDA     6,X
         STA     ADESC+6
         LDA     IA                0 <= IA < n1
         CMPA    ADESC+2
         BCS     ARR1
         BHI     ARRE
         LDA     IA+1
         CMPA    ADESC+3
         BCC     ARRE
ARR1     LDA     IA
         STA     OFF
         LDA     IA+1
         STA     OFF+1
         LDA     ADESC+4
         ORA     ADESC+5
         BEQ     ARRSC             one subscript
         LDA     IB                0 <= IB < n2
         CMPA    ADESC+4
         BCS     ARR2
         BHI     ARRE
         LDA     IB+1
         CMPA    ADESC+5
         BCC     ARRE
ARR2     CLR     OFF               offset = IA * n2 + IB
         CLR     OFF+1
ARRM     LDA     IA
         ORA     IA+1
         BEQ     ARR3
         LDA     IA+1              IA = IA - 1
         SUBA    #1
         STA     IA+1
         LDA     IA
         SBCA    #0
         STA     IA
         LDA     OFF+1             offset = offset + n2
         ADDA    ADESC+5
         STA     OFF+1
         LDA     OFF
         ADCA    ADESC+4
         STA     OFF
         BRA     ARRM
ARR3     LDA     OFF+1
         ADDA    IB+1
         STA     OFF+1
         LDA     OFF
         ADCA    IB
         STA     OFF
ARRSC    LDB     ADESC+6           offset in bytes
         BEQ     ARRB
ARRSH    ASL     OFF+1
         ROL     OFF
         DECB
         BNE     ARRSH
ARRB     LDA     OFF+1             + base
         ADDA    ADESC+1
         STA     OFF+1
         LDA     OFF
         ADCA    ADESC
         STA     OFF
         LDX     OFF
         RTS
ARRE     JMP     ERVAL
*
*----------------------------------------------------------------------
*  Integers
*----------------------------------------------------------------------
*  compare IA with IB, signed
ICMP     LDA     IA
         LDB     IA+1
         SUBB    IB+1
         SBCA    IB
         BLT     ICLT
         BNE     ICGT
         TSTB
         BNE     ICGT
         LDA     #2
         RTS
ICLT     LDA     #1
         RTS
ICGT     LDA     #4
         RTS
*
*  IA = IA + IB, error if the result does not fit
IADD     LDA     IA+1
         ADDA    IB+1
         STA     IA+1
         LDA     IA
         ADCA    IB
         BVS     IOVF
         STA     IA
         RTS
*  IA = IA - IB
ISUB     LDA     IA+1
         SUBA    IB+1
         STA     IA+1
         LDA     IA
         SBCA    IB
         BVS     IOVF
         STA     IA
         RTS
IOVF     TST     WRAP              the result is in A, wrapped
         BEQ     IOVERR
         STA     IA
         RTS
IOVERR   JMP     EROVF
*
*  IA = -IA
INEG     LDA     IA
         STA     IB
         LDA     IA+1
         STA     IB+1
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
         LDA     IA
         ORA     IA+1
         BEQ     ISGNR
         CLR     IA
         LDA     #1
         STA     IA+1
ISGNR    RTS
ISGNM    LDA     #$FF
         STA     IA
         STA     IA+1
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
IMUL     LDA     IA
         EORA    IB
         STA     SIGN
         LDA     IA
         LDB     IA+1
         TSTA
         BPL     IMUL1
         JSR     NEGAB
IMUL1    STA     MA
         STB     MA+1
         LDA     IB
         LDB     IB+1
         TSTA
         BPL     IMUL2
         JSR     NEGAB
IMUL2    STA     MB
         STB     MB+1
         CLR     RH
         CLR     RL
         LDA     #16
         STA     MCNT
IMULL    ASL     RL                result = result * 2
         ROL     RH
         BCC     IMOK1
         TST     WRAP              wrap : the carry is dropped
         BEQ     IMOVF
IMOK1    ASL     MB+1              MB = MB * 2, the bit taken out
         ROL     MB
         BCC     IMULN             bit 0 : nothing to add
         LDA     RL
         ADDA    MA+1
         STA     RL
         LDA     RH
         ADCA    MA
         STA     RH
         BCC     IMULN
         TST     WRAP
         BEQ     IMOVF
IMULN    DEC     MCNT
         BNE     IMULL
         LDA     RH
         BPL     IMUL3             below 32768 : it fits
         TST     WRAP              wrap : any value is fine
         BNE     IMUL3
         TST     SIGN              -32768 is the only other value
         BPL     IMOVF
         CMPA    #$80
         BNE     IMOVF
         TST     RL
         BNE     IMOVF
IMUL3    LDA     RH
         LDB     RL
         TST     SIGN
         BPL     IMUL4
         JSR     NEGAB
IMUL4    STA     IA
         STB     IA+1
         RTS
IMOVF    JMP     EROVF
*
*  A = IA
ITOF     JSR     ACLR
         LDA     IA
         LDB     IA+1
         CLR     SIGN
         TSTA
         BPL     ITOF1
         PSHS    A
         LDA     #$80
         STA     SIGN
         PULS    A
         JSR     NEGAB
ITOF1    STA     MA                magnitude, 0 to 32768
         STB     MA+1
         LDX     #AD+1
         STX     ITP
         LDA     #10000>8
         LDB     #10000&255
         JSR     ITDIG
         LDA     #1000>8
         LDB     #1000&255
         JSR     ITDIG
         LDA     #0
         LDB     #100
         JSR     ITDIG
         LDA     #0
         LDB     #10
         JSR     ITDIG
         LDA     #0
         LDB     #1
         JSR     ITDIG
         LDA     #68               the first digit is 10000
         STA     AEXP
         LDA     SIGN
         STA     ASIGN
         JMP     NORM
*  the next digit of MA, for the power of ten A:B
ITDIG    STA     PH
         STB     PL
         CLR     COUNT
ITS      LDA     MA+1
         SUBA    PL
         STA     TL
         LDA     MA
         SBCA    PH
         BCS     ITN               MA < power
         STA     MA
         LDA     TL
         STA     MA+1
         INC     COUNT
         BRA     ITS
ITN      LDA     COUNT
         LDX     ITP
         STA     0,X
         LEAX    1,X
         STX     ITP
         RTS
*
*  IA = the integer part of A (toward zero, as INT)
FTRUNC   LDA     AEXP
         CMPA    #64
         BCS     FTR0
         CMPA    #68
         BHI     FTRF
         SUBA    #62               first digit to drop
         STA     XW+1
         LDX     XW
FTRL     CLR     AD,X
         LEAX    1,X
         CMPX    #9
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
         LDA     AEXP
         CMPA    #63
         BCS     FTOI4             below 0.1 : 0
         CMPA    #68
         BHI     FTOVF             100000 and more
         SUBA    #63               number of digits before the point
         STA     NDIG
         LDX     #1
FTOID    TST     NDIG
         BEQ     FTOIR
         DEC     NDIG
*        magnitude = magnitude * 10 + digit
         LDA     MA
         LDB     MA+1
         ASLB
         ROLA
         BCS     FTOVF
         STA     PH
         STB     PL                x2
         ASLB
         ROLA
         BCS     FTOVF
         ASLB
         ROLA
         BCS     FTOVF             x8
         ADDB    PL
         ADCA    PH
         BCS     FTOVF             x10
         ADDB    AD,X
         ADCA    #0
         BCS     FTOVF
         STA     MA
         STB     MA+1
         LEAX    1,X
         BRA     FTOID
FTOIR    LDA     AD,X              first digit after the point
         CMPA    #5
         BCS     FTOI4
         INC     MA+1
         BNE     FTOI4
         INC     MA
         BEQ     FTOVF
FTOI4    LDA     MA
         BPL     FTOI5
         CMPA    #$80              32768 only if negative
         BNE     FTOVF
         TST     MA+1
         BNE     FTOVF
         TST     ASIGN
         BEQ     FTOVF
FTOI5    LDA     MA
         LDB     MA+1
         TST     ASIGN
         BEQ     FTOI6
         JSR     NEGAB
FTOI6    STA     IA
         STB     IA+1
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
         LDA     #SPACE
         JMP     PUTC
*  the string at X (length, characters)
PRSTR    LDA     0,X
         STA     PCNT
         BEQ     PRSR
         STX     PTR
PRSL     LDX     PTR
         LEAX    1,X
         STX     PTR
         LDA     0,X
         JSR     PUTC
         DEC     PCNT
         BNE     PRSL
PRSR     RTS
*  TAB : blanks up to the column IA (127 at most)
PRCOL    LDA     IA
         BMI     PRCE
         BNE     PRCMAX
         LDA     IA+1
         CMPA    #127
         BLS     PRCL
PRCMAX   LDA     #127
         STA     IA+1
PRCL     LDA     COL
         CMPA    IA+1
         BCC     PRCR
         LDA     #SPACE
         JSR     PUTC
         BRA     PRCL
PRCR     RTS
PRCE     JMP     ERVAL
*
*  next column multiple of 13
PRTAB    LDA     #SPACE
         JSR     PUTC
         LDA     COL
PRZONE   CMPA    #13
         BCS     PRZEND
         SUBA    #13
         BRA     PRZONE
PRZEND   TSTA
         BNE     PRTAB
         RTS
*
*  print A and count the column, or add it to a string (STR$)
PUTC     STA     CHSAV
         TST     TOSTR
         BEQ     PCCON
         CMPA    #SPACE
         BEQ     PCRET
         LDX     SWP
         STA     0,X
         LEAX    1,X
         STX     SWP
         INC     SLEN
PCRET    RTS
PCCON    CMPA    #CR
         BEQ     PCCR
         INC     COL
         BRA     PCPUT
PCCR     CLR     COL
PCPUT    LDA     CHSAV
         JMP     COUT
*
CRLF     LDA     #CR
         JSR     PUTC
         LDA     #LF
         JMP     COUT
*
*----------------------------------------------------------------------
*  Records A and B : one sign byte, one exponent byte, 9 digits
*----------------------------------------------------------------------
ACLR     LDX     #11
ACLR1    CLR     ASIGN-1,X
         LEAX    -1,X
         BNE     ACLR1
         RTS
*
ATOB     LDX     #11
ATOB1    LDA     ASIGN-1,X
         STA     BSIGN-1,X
         LEAX    -1,X
         BNE     ATOB1
         RTS
*
BTOA     LDX     #11
BTOA1    LDA     BSIGN-1,X
         STA     ASIGN-1,X
         LEAX    -1,X
         BNE     BTOA1
         RTS
*
SWAPAB   LDX     #11
SWAP1    LDA     ASIGN-1,X
         LDB     BSIGN-1,X
         STB     ASIGN-1,X
         STA     BSIGN-1,X
         LEAX    -1,X
         BNE     SWAP1
         RTS
*
*  A digits : one place right (divide by 10)
SHRA     LDX     #8
SHRA1    LDA     AD-1,X
         STA     AD,X
         LEAX    -1,X
         BNE     SHRA1
         CLR     AD
         RTS
*
SHRB     LDX     #8
SHRB1    LDA     BD-1,X
         STA     BD,X
         LEAX    -1,X
         BNE     SHRB1
         CLR     BD
         RTS
*
*  A digits : one place left (multiply by 10)
SHLA     LDX     #0
SHLA1    LDA     AD+1,X
         STA     AD,X
         LEAX    1,X
         CMPX    #8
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
NZLOOP   LDA     AD-1,X
         BNE     NOLEFT
         LEAX    -1,X
         BNE     NZLOOP
         JMP     ACLR              A = 0
NOLEFT   TST     AD+1
         BNE     ROUND
         JSR     SHLA
         DEC     AEXP
         BRA     NOLEFT
*
ROUND    LDA     AD+7
         CMPA    #5
         BCS     CHKEXP
         LDX     #7                add 1 to the last digit
RNDLP    LDA     AD-1,X
         INCA
         CMPA    #10
         BCS     RNDPUT
         CLRA
         STA     AD-1,X
         LEAX    -1,X              D0 is 0, the carry stops there
         BRA     RNDLP
RNDPUT   STA     AD-1,X
         TST     AD
         BEQ     CHKEXP
         JSR     SHRA              9.99999 -> 10.0000
         INC     AEXP
CHKEXP   CLR     AD+7
         CLR     AD+8
*        0..127 : good, 128..191 : overflow, 192..255 : underflow
         LDA     AEXP
         CMPA    #128
         BCS     CHKOK
         CMPA    #192
         BCC     CHKUND
         LDA     #1
         STA     ERRFL
CHKUND   JMP     ACLR
CHKOK    RTS
*
*----------------------------------------------------------------------
*  FADD : A = A + B
*----------------------------------------------------------------------
FADD     TST     BD+1
         BNE     FADD1
         RTS     B = 0
FADD1    TST     AD+1
         BNE     FADD2
         JMP     BTOA              A = 0
*        put the biggest magnitude in A
FADD2    LDA     AEXP
         CMPA    BEXP
         BHI     ALIGN
         BCS     DOSWAP
         LDX     #1
CMPLP    LDA     AD,X
         CMPA    BD,X
         BHI     ALIGN
         BCS     DOSWAP
         LEAX    1,X
         CMPX    #7
         BNE     CMPLP
         BRA     ALIGN
DOSWAP   JSR     SWAPAB
ALIGN    CLR     STICKY            a non zero digit was lost
         LDA     AEXP
         SUBA    BEXP
         CMPA    #9
         BCC     FADDR             B is too small to matter
         STA     COUNT
ALLOOP   TST     COUNT
         BEQ     ALDONE
         DEC     COUNT
         TST     BD+8              digit about to be lost
         BEQ     ALSHFT
         LDA     #1
         STA     STICKY
ALSHFT   JSR     SHRB
         BRA     ALLOOP
ALDONE   LDX     #9                digit index, from D8 to D0
         CLRB    carry or borrow
         LDA     ASIGN
         CMPA    BSIGN
         BNE     DOSUB
ADDLP    LDA     AD-1,X
         ADDA    BD-1,X
         PSHS    B
         ADDA    ,S+
         CLRB
         CMPA    #10
         BCS     ADDPUT
         SUBA    #10
         INCB
ADDPUT   STA     AD-1,X
         LEAX    -1,X
         BNE     ADDLP
         JMP     NORM
DOSUB    LDB     STICKY            then the true value is lower
SUBLP    LDA     AD-1,X
         PSHS    B
         SUBA    ,S+
         SUBA    BD-1,X
         CLRB
         CMPA    #10
         BCS     SUBPUT
         ADDA    #10               the result was negative
         INCB
SUBPUT   STA     AD-1,X
         LEAX    -1,X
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
FMUL1    LDA     ASIGN
         EORA    BSIGN
         STA     ASIGN
         LDA     AEXP
         ADDA    BEXP
         SUBA    #64
         STA     AEXP
         LDX     #14
MCLR     CLR     PD-1,X
         LEAX    -1,X
         BNE     MCLR
         LDX     #6                multiplier digit, from D6 to D1
         STX     MX
MDIGIT   LDX     #12               product = product / 10
MSHIFT   LDA     PD-1,X
         STA     PD,X
         LEAX    -1,X
         BNE     MSHIFT
         CLR     PD
         LDX     MX
         LDA     BD,X
         STA     COUNT
MREP     TST     COUNT             add A, COUNT times
         BEQ     MNEXT
         DEC     COUNT
         LDX     #7
         CLRB
MADD     LDA     PD-1,X
         ADDA    AD-1,X
         PSHS    B
         ADDA    ,S+
         CLRB
         CMPA    #10
         BCS     MPUT
         SUBA    #10
         INCB
MPUT     STA     PD-1,X
         LEAX    -1,X
         CMPX    #1
         BNE     MADD
         LDA     PD
         PSHS    B
         ADDA    ,S+
         STA     PD
         BRA     MREP
MNEXT    LDX     MX
         LEAX    -1,X
         STX     MX
         BNE     MDIGIT
PTOA     LDX     #9
PTOA1    LDA     PD-1,X
         STA     AD-1,X
         LEAX    -1,X
         BNE     PTOA1
         JMP     NORM
*
*----------------------------------------------------------------------
*  FDIV : A = A / B     (A holds the remainder, PD the quotient)
*----------------------------------------------------------------------
FDIV     TST     BD+1
         BNE     DVOK
         LDA     #1                division by zero
         STA     ERRFL
         JMP     ACLR
DVOK     TST     AD+1
         BNE     DVOK1
         RTS     0 / x = 0
DVOK1    LDA     ASIGN
         EORA    BSIGN
         STA     ASIGN
         LDA     AEXP
         SUBA    BEXP
         ADDA    #64
         STA     AEXP
         CLR     PD
         LDX     #1                quotient digit, from 1 to 8
         STX     MX
DVDIG    CLR     COUNT
DVCMP    LDX     #0                remainder >= B ?
DVCLP    LDA     AD,X
         CMPA    BD,X
         BHI     DVSUB
         BCS     DVSTOP
         LEAX    1,X
         CMPX    #7
         BNE     DVCLP
DVSUB    LDX     #7                remainder = remainder - B
         CLRB
DVSLP    LDA     AD-1,X
         PSHS    B
         SUBA    ,S+
         SUBA    BD-1,X
         CLRB
         CMPA    #10
         BCS     DVSPUT
         ADDA    #10
         INCB
DVSPUT   STA     AD-1,X
         LEAX    -1,X
         BNE     DVSLP
         INC     COUNT
         BRA     DVCMP
DVSTOP   LDX     MX
         LDA     COUNT
         STA     PD,X
         JSR     SHLA
         LDX     MX
         LEAX    1,X
         STX     MX
         CMPX    #9
         BNE     DVDIG
         LBRA    PTOA
*
*----------------------------------------------------------------------
*  PACK : A -> PNUM          UNPACK : PNUM -> A
*----------------------------------------------------------------------
PACK     LDA     AEXP
         ORA     ASIGN
         STA     PNUM
         LDA     AD+1
         ASLA
         ASLA
         ASLA
         ASLA
         ORA     AD+2
         STA     PNUM+1
         LDA     AD+3
         ASLA
         ASLA
         ASLA
         ASLA
         ORA     AD+4
         STA     PNUM+2
         LDA     AD+5
         ASLA
         ASLA
         ASLA
         ASLA
         ORA     AD+6
         STA     PNUM+3
         RTS
*
UNPACK   JSR     ACLR
         LDA     PNUM
         TFR     A,B
         TSTB
         ANDA    #$80
         STA     ASIGN
         ANDB    #$7F
         STB     AEXP
         LDA     PNUM+1
         JSR     UPBYTE
         STA     AD+2
         STB     AD+1
         LDA     PNUM+2
         JSR     UPBYTE
         STA     AD+4
         STB     AD+3
         LDA     PNUM+3
         JSR     UPBYTE
         STA     AD+6
         STB     AD+5
         RTS
*  A = two digits -> B = the high one, A = the low one
UPBYTE   TFR     A,B
         TSTB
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
         LDA     #SPACE
         JSR     PUTC
         LDA     #'0
         JMP     PUTC
PRNZ     TST     ASIGN
         BEQ     PRBLANK
         LDA     #'-
         JSR     PUTC
         BRA     PRPOS
PRBLANK  LDA     #SPACE
         JSR     PUTC
PRPOS    LDB     #6                last non zero digit
PRLAST   STB     XW+1
         LDX     XW
         LDA     AD,X
         BNE     PRSEL
         DECB
         BRA     PRLAST
PRSEL    STB     PLAST
         LDA     AEXP
         CMPA    #63
         BCS     PRSCI
         CMPA    #69
         BHI     PRSCI
         CMPA    #63
         BNE     PRINT
         LDA     #'0               0.ddd
         JSR     PUTC
         LDA     #'.
         JSR     PUTC
         LDA     #1
         STA     PIDX
PRFRAC   JSR     PRDIG
         LDA     PIDX
         CMPA    PLAST
         BLS     PRFRAC
         RTS
PRINT    SUBA    #63               number of integer digits
         STA     PINT
         LDA     #1
         STA     PIDX
PRILP    JSR     PRDIG
         DEC     PINT
         BNE     PRILP
         LDA     PIDX              something after the point ?
         CMPA    PLAST
         BHI     PRNR
         LDA     #'.
         JSR     PUTC
PRDEC    JSR     PRDIG
         LDA     PIDX
         CMPA    PLAST
         BLS     PRDEC
PRNR     RTS
*
PRSCI    LDA     #1
         STA     PIDX
         JSR     PRDIG
         LDA     PLAST
         CMPA    #1
         BEQ     PRE
         LDA     #'.
         JSR     PUTC
         LDA     #2
         STA     PIDX
PRSLP    JSR     PRDIG
         LDA     PIDX
         CMPA    PLAST
         BLS     PRSLP
PRE      LDA     #'E
         JSR     PUTC
         LDA     AEXP
         CMPA    #64
         BCS     PRENEG
         SUBA    #64
         STA     PRTMP
         LDA     #'+
         BRA     PRESGN
PRENEG   LDA     #64
         SUBA    AEXP
         STA     PRTMP
         LDA     #'-
PRESGN   JSR     PUTC
         LDA     PRTMP             two digits
         LDB     #'0
PRTENS   CMPA    #10
         BCS     PRUNIT
         SUBA    #10
         INCB
         BRA     PRTENS
PRUNIT   STA     PRTMP
         TFR     B,A
         TSTA
         JSR     PUTC
         LDA     PRTMP
         ADDA    #'0
         JMP     PUTC
*
*  print the digit of index PIDX, then PIDX + 1
PRDIG    LDB     PIDX
         STB     XW+1
         LDX     XW
         LDA     AD,X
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
         LDA     #'?
         JSR     PUTC
         LDA     #SPACE
         JSR     PUTC
         JSR     GETLINE
         LDX     #INBUF
         STX     IPOS
INPF1    LDX     IPOS
INPF2    LDA     0,X
         CMPA    #SPACE
         BNE     INPF3
         LEAX    1,X
         BRA     INPF2
INPF3    STX     TP
         RTS
*
*  TP = end of a value : remember whether another one follows
INEXT    LDX     TP
         LDA     0,X
         CMPA    #',
         BNE     INEXT0
         LEAX    1,X
         STX     IPOS
         LDA     #1
         STA     IHAVE
         RTS
INEXT0   CLR     IHAVE
         RTS
*
*  string to [PDST] ; MASK = 1 when other variables follow
INPSTR   LDA     MASK
         STA     IMORE
         JSR     INPFLD
         LDX     PDST
         STX     SDST
         CLR     CNT
         LDX     TP
         LDA     0,X
         CMPA    #'"
         BEQ     IQUOT
ISRAW    LDX     TP
         LDA     0,X
         BEQ     ISDONE
         CMPA    #',
         BNE     ISPUT
         TST     IMORE
         BNE     ISDONE
ISPUT    JSR     ISADD
         BRA     ISRAW
IQUOT    LDX     TP
         LEAX    1,X
         STX     TP
IQL      LDX     TP
         LDA     0,X
         BEQ     ISDONE
         CMPA    #'"
         BEQ     IQEND
         JSR     ISADD
         BRA     IQL
IQEND    LDX     TP                drop what follows the quote
         LEAX    1,X
         STX     TP
IQE2     LDX     TP
         LDA     0,X
         BEQ     ISDONE
         CMPA    #',
         BEQ     ISDONE
         LEAX    1,X
         STX     TP
         BRA     IQE2
ISDONE   LDX     SDST
         LDA     CNT
         STA     0,X
         JMP     INEXT
*  add the character A to the string and move TP
ISADD    LDB     CNT
         CMPB    #SMAX
         BNE     ISADD1
         LDX     TP                string full : the character is dropped
         LEAX    1,X
         STX     TP
         RTS
ISADD1   LDX     PDST
         LEAX    1,X
         STX     PDST
         STA     0,X
         LDX     TP
         LEAX    1,X
         STX     TP
         INC     CNT
         RTS
*
*  number to A ; MASK = 1 when other variables follow
INPNUM   LDA     MASK
         STA     IMORE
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
         LDA     0,X
         CMPA    #127
         BLS     SVAL0
         LDA     #127
SVAL0    STA     SLEN2
         LDX     #INBUF
         STX     TP
SVALC    TST     SLEN2
         BEQ     SVALE
         DEC     SLEN2
         LDX     PSRC
         LEAX    1,X
         STX     PSRC
         LDA     0,X
         LDX     TP
         STA     0,X
         LEAX    1,X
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
         LDB     CNT
         CMPB    #127
         BEQ     GLNEXT
         LDX     TP
         STA     0,X
         LEAX    1,X
         STX     TP
         INC     CNT
         JSR     PUTC
         BRA     GLNEXT
GLBRK    JMP     ERBRK
GLBACK   TST     CNT
         BEQ     GLNEXT
         DEC     CNT
         LDX     TP
         LEAX    -1,X
         STX     TP
         LDA     #8
         JSR     COUT
         LDA     #SPACE
         JSR     COUT
         LDA     #8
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
         LDA     #63
         STA     AEXP
         CLR     NSIG
         CLR     POINT
         CLR     SEEN
         JSR     PEEKC
         CMPA    #'-
         BNE     PALOOP
         LDA     #$80
         STA     ASIGN
         JSR     SKIPC
         JSR     PEEKC
PALOOP   LDX     TP
         LDA     0,X
         CMPA    #'.
         BEQ     PADOT
         CMPA    #'E
         BEQ     PAEXP
         SUBA    #'0
         CMPA    #10
         BCS     PADIG
         JMP     PAEND             not a digit
PADIG    TFR     A,B               B = the digit
         TSTB
         LDA     #1
         STA     SEEN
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
PASTOR   LDA     NSIG
         CMPA    #8
         BCC     PANEXT            more than 8 digits : dropped
         INCA
         STA     NSIG
         STA     XW+1
         LDX     XW
         STB     AD,X
PANEXT   JSR     SKIPC
         BRA     PALOOP
*
PADOT    TST     POINT
         BNE     PAEND             second point
         LDA     #1
         STA     POINT
         BRA     PANEXT
*
PAEXP    JSR     SKIPC
         CLR     ESIGN
         CLR     EVAL
         LDX     TP
         LDA     0,X
         CMPA    #'+
         BEQ     PAESGN
         CMPA    #'-
         BNE     PAEDIG
         STA     ESIGN
PAESGN   JSR     SKIPC
PAEDIG   LDX     TP
         LDA     0,X
         SUBA    #'0
         CMPA    #10
         BCC     PAEAPP
         TFR     A,B               B = the digit
         TSTB
         LDA     EVAL              EVAL = EVAL * 10 + digit
         CMPA    #7                7x would not fit : error
         BCS     PAEMUL
         LDA     #7
PAEMUL   STA     PRTMP
         ASLA
         ASLA
         ADDA    PRTMP             x5
         ASLA    x10
         PSHS    B
         ADDA    ,S+
         STA     EVAL
         CMPA    #65
         BCS     PAENXT
         LDA     #1                exponent too big
         STA     ERRFL
         CLR     EVAL
PAENXT   JSR     SKIPC
         BRA     PAEDIG
PAEAPP   LDB     EVAL
         LDA     ESIGN
         CMPA    #'-
         BEQ     PAENEG
         LDA     AEXP
         PSHS    B
         ADDA    ,S+
         BRA     PAEPUT
PAENEG   LDA     AEXP
         PSHS    B
         SUBA    ,S+
PAEPUT   STA     AEXP
*
PAEND    TST     SEEN
         BEQ     PANODIG
         JMP     NORM
PANODIG  LDA     #1                no digit at all
         STA     ERRFL
         JMP     ACLR
*
*  TP = TP + 1, A is kept
SKIPC    LDX     TP
         LEAX    1,X
         STX     TP
         RTS
*
*  A = next non blank character at TP
PEEKC    LDX     TP
         LDA     0,X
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
         LDB     0,X
         LEAX    1,X
         STX     PIP
         LDX     #VMTAB
         STX     HP
         ADDB    HP+1
         STB     HP+1
         BCC     VM1
         INC     HP
VM1      LDX     HP
         LDX     0,X
         JSR     0,X
         BRA     VMLOOP
*  X = TPA = next address (or value) of the program
GETP     LDX     PIP
         LDA     0,X
         LDB     1,X
         LEAX    1,X
         LEAX    1,X
         STX     PIP
         STA     TPA
         STB     TPA+1
         LDX     TPA
         RTS
*  MASK = next byte
GETM     LDX     PIP
         LDA     0,X
         STA     MASK
         LEAX    1,X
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
         LDA     0,X
         STA     IA
         LDA     1,X
         STA     IA+1
         RTS
VIB      JSR     GETP
         LDA     0,X
         STA     IB
         LDA     1,X
         STA     IB+1
         RTS
VIBA     JSR     VIB
         BRA     VIA
VIS      JSR     GETP
         LDA     IA
         STA     0,X
         LDA     IA+1
         STA     1,X
         RTS
VSRC     JSR     GETP
         JMP     SRCA
VDST     JSR     GETP
         JMP     DSTA
*  arithmetic : b a d
HFADD    JSR     VFBA
         JSR     FADD
         JMP     VFS
HFSUB    JSR     VFBA
         JSR     FSUB
         JMP     VFS
HFMUL    JSR     VFBA
         JSR     FMUL
         JMP     VFS
HFDIV    JSR     VFBA
         JSR     FDIV
         JMP     VFS
HIADD    JSR     VIBA
         JSR     IADD
         JMP     VIS
HISUB    JSR     VIBA
         JSR     ISUB
         JMP     VIS
HIMUL    JSR     VIBA
         JSR     IMUL
         JMP     VIS
*  comparisons : mask b a d  (strings : mask a b d)
HFCMP    JSR     GETM
         JSR     VFBA
         JSR     FCMP
         BRA     CMPEND
HICMP    JSR     GETM
         JSR     VIBA
         JSR     ICMP
         BRA     CMPEND
HSCMP    JSR     GETM
         JSR     VSRC
         JSR     VDST
         JSR     SCMP
CMPEND   ANDA    MASK
         BEQ     CMPEND1
         LDA     #$FF
CMPEND1  STA     IA
         STA     IA+1
         JMP     VIS
HAND     JSR     VIBA
         LDA     IA
         ANDA    IB
         STA     IA
         LDA     IA+1
         ANDA    IB+1
         STA     IA+1
         JMP     VIS
HOR      JSR     VIBA
         LDA     IA
         ORA     IB
         STA     IA
         LDA     IA+1
         ORA     IB+1
         STA     IA+1
         JMP     VIS
HNOT     JSR     VIA
         COM     IA
         COM     IA+1
         JMP     VIS
*  one operand : a d
HFNEG    JSR     VFA
         JSR     FNEG
         JMP     VFS
HINEG    JSR     VIA
         JSR     INEG
         JMP     VIS
HIABS    JSR     VIA
         JSR     IABS
         JMP     VIS
HISGN    JSR     VIA
         JSR     ISGN
         JMP     VIS
HITOF    JSR     VIA
         JSR     ITOF
         JMP     VFS
HFTOI    JSR     VFA
         JSR     FTOI
         JMP     VIS
*  moves : a d
HMOV4    JSR     VSRC
         JSR     VDST
         LDB     #4
         JMP     BCOPY
HMOV2    JSR     VSRC
         JSR     VDST
         LDB     #2
         JMP     BCOPY
HMOVS    JSR     VSRC
         JSR     VDST
         JMP     SCOPY
*  arrays : IDX1 i desc, IDX2 i j desc set EA ; then GETx d or PUTx v
HIDX2    JSR     VIA
         JSR     VIB
         BRA     IDX
HIDX1    JSR     VIA
IDX      JSR     GETP
         JSR     ARRADR
         STX     EA
         RTS
HGET4    JSR     VDST
         LDX     EA
         JSR     SRCA
         LDB     #4
         JMP     BCOPY
HGET2    JSR     VDST
         LDX     EA
         JSR     SRCA
         LDB     #2
         JMP     BCOPY
HGETS    JSR     VDST
         LDX     EA
         JSR     SRCA
         JMP     SCOPY
HPUT4    JSR     VSRC
         LDX     EA
         JSR     DSTA
         LDB     #4
         JMP     BCOPY
HPUT2    JSR     VSRC
         LDX     EA
         JSR     DSTA
         LDB     #2
         JMP     BCOPY
HPUTS    JSR     VSRC
         LDX     EA
         JSR     DSTA
         JMP     SCOPY
*  strings
HAPP     JSR     VSRC
         JSR     VDST
         JMP     SAPP
HSUB     JSR     VSRC
         JSR     VIA
         JSR     VIB
         JSR     VDST
         JMP     SSUB
HRIGHT   JSR     VSRC
         JSR     VIB
         JSR     VDST
         JMP     SRIGHT
HLEN     JSR     VSRC
         JSR     SLENF
         JSR     ITOF
         JMP     VFS
HASC     JSR     VSRC
         JSR     SASC
         JSR     ITOF
         JMP     VFS
HCHR     JSR     VIA
         JSR     VDST
         JMP     SCHR
HSTR     JSR     VFA
         JSR     VDST
         JMP     SSTR
HTRUNC   JSR     VFA
         JSR     FTRUNC
         JMP     VIS
*  control
HLINE    JSR     GETP
         STX     LINENO
         RTS
SETIP    LDA     TPA
         STA     PIP
         LDA     TPA+1
         STA     PIP+1
         RTS
HJMP     JSR     GETP
         BRA     SETIP
HJZ      JSR     VIA
         JSR     GETP
         LDA     IA
         ORA     IA+1
         BEQ     SETIP
         RTS
HJNZ     JSR     VIA
         JSR     GETP
         LDA     IA
         ORA     IA+1
         BNE     SETIP
         RTS
HBRK     JMP     CHKBRK
HGOSUB   JSR     GETP
         STX     TARGET
         LDX     PIP
         JSR     GPUSH
         LDX     TARGET
         STX     PIP
         RTS
HRET     JMP     GRET
HEND     JMP     RTEND
*  PRINT
HPRF     JSR     VFA
         JMP     PRFLT
HPRI     JSR     VIA
         JSR     ITOF
         JMP     PRFLT
HPRS     JSR     GETP
         JMP     PRSTR
HTAB     JMP     PRTAB
HCOL     JSR     VIA
         JMP     PRCOL
HNL      JMP     CRLF
*<VM
*>VMINPUT
HINP     JSR     GETP
         JSR     PRSTR
         JMP     INPBEG
HINB     JMP     INPBEG
HINF     JSR     GETM
         JSR     INPNUM
         JMP     VFS
HINI     JSR     GETM
         JSR     INPNUM
         JSR     FTOI
         JMP     VIS
HINS     JSR     GETM
         JSR     VDST
         JMP     INPSTR
HVAL     JSR     VSRC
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
         LDA     0,X
         CMPA    #$FE
         BEQ     ERDATA
         CMPA    #$FF
         BNE     SREAD1
         LDA     1,X               follow the link
         LDB     2,X
         STA     DPTR
         STB     DPTR+1
         BRA     SREAD
SREAD1   STX     PSRC
         ADDA    DPTR+1            length and characters
         STA     DPTR+1
         BCC     SREAD2
         INC     DPTR
SREAD2   LDX     DPTR
         LEAX    1,X
         STX     DPTR
         JMP     SCOPY
ERDATA   LDX     #MSGOD
         JMP     RTERR
*<READ
*>VMREAD
HREAD    JSR     VDST
         JMP     SREAD
HRESTOR  JMP     RESTOR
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
         LDA     #FSIN
         STA     FCODE
         JSR     MATHFN
         JMP     VFS
HCOS     JSR     VFA
         LDA     #FCOS
         STA     FCODE
         JSR     MATHFN
         JMP     VFS
HTAN     JSR     VFA
         LDA     #FTAN
         STA     FCODE
         JSR     MATHFN
         JMP     VFS
HATN     JSR     VFA
         LDA     #FATN
         STA     FCODE
         JSR     MATHFN
         JMP     VFS
HLOG     JSR     VFA
         LDA     #FLOG
         STA     FCODE
         JSR     MATHFN
         JMP     VFS
HEXP     JSR     VFA
         LDA     #FEXP
         STA     FCODE
         JSR     MATHFN
         JMP     VFS
*<VMMATH
*>MATH
*----------------------------------------------------------------------
*  Mathematics
*----------------------------------------------------------------------
*  INT : the digits after the point are dropped (INT(-8.54) = -8)
FNINT    LDA     AEXP
         CMPA    #64
         BCS     INTZERO           smaller than 1
         CMPA    #68
         BHI     INTRET            no digit after the point
         SUBA    #62               first digit to drop
         STA     XW+1
         LDX     XW
INTCLR   CLR     AD,X
         LEAX    1,X
         CMPX    #9
         BNE     INTCLR
INTRET   RTS
INTZERO  JMP     ACLR
*
*  ROUND : nearest integer, a half goes away from zero
*  (add 0.5 with the sign of X, then drop the decimals)
FNROUND  LDA     AEXP
         CMPA    #68
         BHI     INTRET            already an integer
         JSR     ATOB              B = X
         LDA     ASIGN             packed 0.5 with the sign of X
         ORA     #$3F
         STA     PNUM
         LDA     #$50
         STA     PNUM+1
         CLR     PNUM+2
         CLR     PNUM+3
         JSR     UNPACK
         JSR     FADD
         BRA     FNINT
*
*  SGN : -1, 0 or 1
FNSGN    TST     AD+1
         BEQ     SGNRET            A is zero
         LDA     ASIGN
         PSHS    A
         JSR     ACLR
         LDA     #1
         STA     AD+1
         LDA     #64
         STA     AEXP
         PULS    A
         STA     ASIGN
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
         LEAX    -1,X
         BNE     SQCLQ
         LDX     #9                clear remainder and root
SQCLR    CLR     REMD-1,X
         CLR     ROOT-1,X
         LEAX    -1,X
         BNE     SQCLR
         LDA     AEXP              odd exponent : first pair is D1 D2
         ANDA    #1                even exponent : it is 0 D1
         BEQ     SQEVEN
         LDX     #0
SQODD1   LDA     AD+1,X
         STA     QD,X
         LEAX    1,X
         CMPX    #6
         BNE     SQODD1
         BRA     SQEXPO
SQEVEN   LDX     #1
SQEVN1   LDA     AD,X
         STA     QD,X
         LEAX    1,X
         CMPX    #7
         BNE     SQEVN1
SQEXPO   LDA     AEXP              exponent of the root : half of it
         ADDA    #64
         ANDA    #$FE
         LSRA
         STA     SQEXP
         CLR     SQPOS             position of the pair
*        REM = REM * 100 + pair
SQPAIR   LDX     #0
SQSHR    LDA     REMD+2,X
         STA     REMD,X
         LEAX    1,X
         CMPX    #7
         BNE     SQSHR
         LDB     SQPOS
         STB     XW+1
         LDX     XW
         LDA     QD,X
         STA     REMD+7
         LDA     QD+1,X
         STA     REMD+8
*        T = 20 * ROOT + 1
         LDX     #9
         CLRB    carry
SQDBL    LDA     ROOT-1,X
         ADDA    ROOT-1,X
         PSHS    B
         ADDA    ,S+
         CLRB
         CMPA    #10
         BCS     SQDBLP
         SUBA    #10
         INCB
SQDBLP   STA     TD-1,X
         LEAX    -1,X
         BNE     SQDBL
         LDX     #0
SQSHT    LDA     TD+1,X
         STA     TD,X
         LEAX    1,X
         CMPX    #8
         BNE     SQSHT
         LDA     #1
         STA     TD+8
         CLR     SQDIG             the next digit of the root
SQCMP    LDX     #0                REM >= T ?
SQCLP    LDA     REMD,X
         CMPA    TD,X
         BHI     SQSUB
         BCS     SQSTOP
         LEAX    1,X
         CMPX    #9
         BNE     SQCLP
SQSUB    LDX     #9                REM = REM - T
         CLRB    borrow
SQSLP    LDA     REMD-1,X
         PSHS    B
         SUBA    ,S+
         SUBA    TD-1,X
         CLRB
         CMPA    #10
         BCS     SQSPUT
         ADDA    #10
         INCB
SQSPUT   STA     REMD-1,X
         LEAX    -1,X
         BNE     SQSLP
         LDX     #8                T = T + 2
         LDA     TD+8
         ADDA    #2
SQINC    CMPA    #10
         BCS     SQINCE
         SUBA    #10
         STA     TD,X
         LEAX    -1,X
         LDA     TD,X
         INCA
         BRA     SQINC
SQINCE   STA     TD,X
         INC     SQDIG
         BRA     SQCMP
SQSTOP   LDX     #0                ROOT = ROOT * 10 + digit
SQSHP    LDA     ROOT+1,X
         STA     ROOT,X
         LEAX    1,X
         CMPX    #8
         BNE     SQSHP
         LDA     SQDIG
         STA     ROOT+8
         LDA     SQPOS
         ADDA    #2
         STA     SQPOS
         CMPA    #14               7 digits : one more for the rounding
         BEQ     SQDONE
         JMP     SQPAIR
SQDONE   JSR     ACLR
         LDX     #1
SQRES    LDA     ROOT+1,X
         STA     AD,X
         LEAX    1,X
         CMPX    #8
         BNE     SQRES
         LDA     SQEXP
         STA     AEXP
         JMP     NORM
*
*  RND(x) : 0 <= result < 1. A negative x first sets the seed.
*  SEED = SEED * H'010101' + H'276D3B' (modulo 2 power 24)
FNRND    TST     ASIGN
         BEQ     RNDNEXT
         JSR     PACK
         LDA     PNUM+1
         STA     SEED
         LDA     PNUM+2
         STA     SEED+1
         LDA     PNUM+3
         STA     SEED+2
RNDNEXT  LDA     SEED              high byte += middle + low
         ADDA    SEED+1
         ADDA    SEED+2
         STA     SEED
         LDA     SEED+1            middle += low
         ADDA    SEED+2
         STA     SEED+1
         LDA     SEED
         ADCA    #0
         STA     SEED
         LDA     SEED+2            add the constant
         ADDA    #$3B
         STA     SEED+2
         LDA     SEED+1
         ADCA    #$6D
         STA     SEED+1
         LDA     SEED
         ADCA    #$27
         STA     SEED
*        6 decimal digits of SEED / 2 power 24
         LDA     SEED
         STA     FRAC
         LDA     SEED+1
         STA     FRAC+1
         LDA     SEED+2
         STA     FRAC+2
         JSR     ACLR
         LDA     #1                digit index
         STA     PIDX
RNDDIG   CLR     ACC               ACC = FRAC * 10, DIGSAV = overflow
         CLR     ACC+1
         CLR     ACC+2
         CLR     DIGSAV
         LDA     #10
         STA     COUNT
RNDADD   LDA     ACC+2
         ADDA    FRAC+2
         STA     ACC+2
         LDA     ACC+1
         ADCA    FRAC+1
         STA     ACC+1
         LDA     ACC
         ADCA    FRAC
         STA     ACC
         BCC     RNDNOC
         INC     DIGSAV
RNDNOC   DEC     COUNT
         BNE     RNDADD
         LDA     ACC
         STA     FRAC
         LDA     ACC+1
         STA     FRAC+1
         LDA     ACC+2
         STA     FRAC+2
         LDB     PIDX
         STB     XW+1
         LDX     XW
         LDA     DIGSAV
         STA     AD,X
         INC     PIDX
         LDA     PIDX
         CMPA    #7
         BNE     RNDDIG
         LDA     #63
         STA     AEXP
         JMP     NORM
*
*  A ^ B : the exponent must be an integer
RPOW     CLR     PCOUNT
         CLR     PNEG
         TST     BD+1
         BEQ     PWGO              B = 0 : the result is 1
         LDA     BEXP
         CMPA    #64
         BCS     POWF              smaller than 1
         CMPA    #69
         BHI     PWINT             no digit after the point
         SUBA    #62               first digit after the point
         STA     XW+1
         LDX     XW
PWSCAN   LDA     BD,X
         BNE     POWF              not an integer
         LEAX    1,X
         CMPX    #9
         BNE     PWSCAN
PWINT    LDA     BEXP
         CMPA    #66
         BHI     PWERR             more than 3 digits
         SUBA    #63               number of integer digits
         STA     PINT
         LDX     #1
PWDIG    LDA     PCOUNT            PCOUNT = PCOUNT * 10 + digit
         CMPA    #25
         BHI     PWERR
         STA     PRTMP
         ASLA
         ASLA
         ADDA    PRTMP             x5
         ASLA    x10
         ADDA    BD,X
         STA     PCOUNT
         LEAX    1,X
         DEC     PINT
         BNE     PWDIG
PWFRAC   CMPX    #9                no digit may follow
         BEQ     PWSIGN
         LDA     BD,X
         BNE     PWVAL
         LEAX    1,X
         BRA     PWFRAC
PWVAL    JMP     ERVAL
PWERR    JMP     ERMATH
*  not an integer exponent : not yet available
POWF     JMP     POWFX
PWSIGN   LDA     BSIGN
         STA     PNEG
PWGO     JSR     PACK              keep the base
         LDX     #4
PWKEEP   LDA     PNUM-1,X
         STA     PBASE-1,X
         LEAX    -1,X
         BNE     PWKEEP
         JSR     PWONE             A = 1
         JSR     PWSAVE
PWLOOP   TST     PCOUNT
         BEQ     PWDONE
         DEC     PCOUNT
         LDX     #4
PWB      LDA     PBASE-1,X
         STA     PNUM-1,X
         LEAX    -1,X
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
         LDA     #1
         STA     AD+1
         LDA     #64
         STA     AEXP
         RTS
PWSAVE   JSR     PACK
         LDX     #4
PWSV     LDA     PNUM-1,X
         STA     PRES-1,X
         LEAX    -1,X
         BNE     PWSV
         RTS
PWLOAD   LDX     #4
PWLD     LDA     PRES-1,X
         STA     PNUM-1,X
         LEAX    -1,X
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
         STA     WTMP+1
         LDA     #WREG/256
         ADCA    #0
         STA     WTMP
         LDX     WTMP
         RTS
*  WPA, WPB = the first digit of the registers A and B
WSETS    PSHS    B
         BSR     WPTR
         STX     WPA
         PULS    A
         BSR     WPTR
         STX     WPB
         RTS
*  WPA, WPB = the last digit of the registers A and B
WSETE    PSHS    B
         ADDA    #17
         BSR     WPTR
         STX     WPA
         PULS    A
         ADDA    #17
         BSR     WPTR
         STX     WPB
         RTS
*
*  A = 0
WCLR     JSR     WSETS
         LDX     WPA
         LDB     #18
WCLRL    CLR     0,X
         LEAX    1,X
         DECB
         BNE     WCLRL
         RTS
*
*  A = B
WCPY     JSR     WSETS
         LDB     #18
WCPYL    LDX     WPB
         LDA     0,X
         LEAX    1,X
         STX     WPB
         LDX     WPA
         STA     0,X
         LEAX    1,X
         STX     WPA
         DECB
         BNE     WCPYL
         RTS
*
*  A = A + B
WADD     JSR     WSETE
         CLR     WCY
         LDB     #18
         STB     WI
WADDL    LDX     WPB
         LDA     0,X
         LEAX    -1,X
         STX     WPB
         LDX     WPA
         ADDA    0,X
         ADDA    WCY
         CLR     WCY
         CMPA    #10
         BCS     WADDS
         SUBA    #10
         INC     WCY
WADDS    STA     0,X
         LEAX    -1,X
         STX     WPA
         DEC     WI
         BNE     WADDL
         RTS
*
*  A = A - B (A >= B)
WSUB     JSR     WSETE
         CLR     WCY
         LDB     #18
         STB     WI
WSUBL    LDX     WPA
         LDA     0,X
         LDX     WPB
         SUBA    0,X
         LEAX    -1,X
         STX     WPB
         SUBA    WCY
         CLR     WCY
         CMPA    #10               unsigned : a negative digit is big
         BCS     WSUBS
         ADDA    #10
         INC     WCY
WSUBS    LDX     WPA
         STA     0,X
         LEAX    -1,X
         STX     WPA
         DEC     WI
         BNE     WSUBL
         RTS
*
*  compare A with B : BCS lower, BEQ equal, BHI higher
WCMP     JSR     WSETS
         LDB     #18
WCMPL    LDX     WPA
         LDA     0,X
         LEAX    1,X
         STX     WPA
         LDX     WPB
         CMPA    0,X
         BNE     WCMPR
         LEAX    1,X
         STX     WPB
         DECB
         BNE     WCMPL
WCMPR    RTS
*
*  Z = 1 when A = 0
WTSTZ    JSR     WSETS
         LDX     WPA
         LDB     #18
WTSTL    LDA     0,X
         BNE     WTSTR
         LEAX    1,X
         DECB
         BNE     WTSTL
WTSTR    RTS
*
*  A = B shifted WN places to the right (A may be B)
WSHR     ADDA    #17
         PSHS    A
         TFR     B,A
         TSTA
         ADDA    #17
         SUBA    WN
         JSR     WPTR
         STX     WPB
         PULS    A
         JSR     WPTR
         STX     WPA
         LDB     #18
         SUBB    WN
WSHRL    LDX     WPB
         LDA     0,X
         LEAX    -1,X
         STX     WPB
         LDX     WPA
         STA     0,X
         LEAX    -1,X
         STX     WPA
         DECB
         BNE     WSHRL
         LDB     WN
         BEQ     WSHRX
WSHRZ    LDX     WPA
         CLR     0,X
         LEAX    -1,X
         STX     WPA
         DECB
         BNE     WSHRZ
WSHRX    RTS
*
*  A = A * 10
WSHL     JSR     WSETS
         LDX     WPA
         LDB     #17
WSHLL    LEAX    1,X
         LDA     0,X
         LEAX    -1,X
         STA     0,X
         LEAX    1,X
         DECB
         BNE     WSHLL
         CLR     0,X
         RTS
*
*  A = A / WN, WN from 1 to 25
WDIVI    JSR     WSETS
         LDX     WPA
         LDB     #18
         STB     WI
         CLRB    remainder
WDVL     TFR     B,A               remainder * 10 + digit
         TSTA
         ASLA
         ASLA
         PSHS    B
         ADDA    ,S+
         ASLA
         ADDA    0,X
         CLR     WCY               quotient digit
WDVS     CMPA    WN
         BCS     WDVP
         SUBA    WN
         INC     WCY
         BRA     WDVS
WDVP     TFR     A,B
         TSTB
         LDA     WCY
         STA     0,X
         LEAX    1,X
         DEC     WI
         BNE     WDVL
         RTS
*
*  A = A * B, B < 10 : 13 digits of the multiplier
WMUL     STA     WDST
         STB     WMO
         LDA     #WMA              multiplicand
         LDB     WDST
         JSR     WCPY
         LDA     WDST
         JSR     WCLR
         LDA     #1
         STA     WN
         LDA     #17               digit of the multiplier
         STA     WMI
WMULD    LDA     WDST              product = product / 10
         TFR     A,B
         TSTB
         JSR     WSHR
         LDA     WMO
         ADDA    WMI
         JSR     WPTR
         LDA     0,X
         STA     WMC
WMULR    LDA     WMC
         BEQ     WMULN
         DEC     WMC
         LDA     WDST
         LDB     #WMA
         JSR     WADD
         BRA     WMULR
WMULN    DEC     WMI
         LDA     WMI
         CMPA    #4                the units digit is number 5
         BNE     WMULD
         RTS
*
*  A = A / B, the quotient must be less than 10
WDIV     STA     WDST
         STB     WMO
         LDA     #WMA              quotient
         JSR     WCLR
         LDA     #5
         STA     WMI
WDIVD    CLR     WMC
WDIVS    LDA     WDST
         LDB     WMO
         JSR     WCMP
         BCS     WDIVN
         LDA     WDST
         LDB     WMO
         JSR     WSUB
         INC     WMC
         BRA     WDIVS
WDIVN    LDA     #WMA
         ADDA    WMI
         JSR     WPTR
         LDA     WMC
         STA     0,X
         LDA     WDST
         JSR     WSHL
         INC     WMI
         LDA     WMI
         CMPA    #18
         BNE     WDIVD
         LDA     WDST
         LDB     #WMA
         JMP     WCPY
*
*  A = constant at offset B of LNTAB, ATTAB, TPTAB
WLDLN    LDX     #LNTAB
         BRA     WLDT
WLDAT    LDX     #ATTAB
         BRA     WLDT
WLDTP    LDX     #TPTAB
WLDT     STX     WPB
         PSHS    A
         TFR     B,A
         TSTA
         ADDA    WPB+1
         STA     WPB+1
         BCC     WLDT1
         INC     WPB
WLDT1    PULS    A
         JSR     WPTR
         STX     WPA
         LDB     #18
WLDL     LDX     WPB
         LDA     0,X
         LEAX    1,X
         STX     WPB
         LDX     WPA
         STA     0,X
         LEAX    1,X
         STX     WPA
         DECB
         BNE     WLDL
         RTS
*
*  B = 18 * MJ
MUL18    LDB     MJ
         ASLB
         TFR     B,A
         TSTA
         ASLB
         ASLB
         ASLB
         PSHS    B
         ADDA    ,S+
         TFR     A,B
         TSTB
         RTS
*  X = MJ
MJX      CLR     WKX
         LDA     MJ
         STA     WKX+1
         LDX     WKX
         RTS
*
*  A = |A|, A < 1E6
FTOW     STA     WDST
         JSR     WCLR
         CLR     WKX
         LDA     #68               WN + k = place of the digit k
         SUBA    AEXP
         STA     WN
         LDA     #1
         STA     WKX+1
FTOWL    LDA     WKX+1
         ADDA    WN
         CMPA    #18               outside : too small
         BCC     FTOWN
         ADDA    WDST
         STA     WI
         LDX     WKX
         LDB     AD,X
         LDA     WI
         JSR     WPTR
         STB     0,X
FTOWN    INC     WKX+1
         LDA     WKX+1
         CMPA    #7
         BNE     FTOWL
         RTS
*
*  A = register A, rounded to 6 digits, positive
WTOF     STA     WDST
         JSR     ACLR
         CLR     WKX
         CLR     WN                first non zero digit
WTOFS    LDA     WN
         ADDA    WDST
         JSR     WPTR
         LDA     0,X
         BNE     WTOFF
         INC     WN
         LDA     WN
         CMPA    #18
         BNE     WTOFS
         RTS     zero
WTOFF    LDA     #69
         SUBA    WN
         STA     AEXP
         LDA     #1                6 digits and one to round
         STA     WKX+1
WTOFC    LDA     WN
         ADDA    WKX+1
         SUBA    #1
         CMPA    #18
         BCC     WTOFE
         ADDA    WDST
         JSR     WPTR
         LDA     0,X
         LDX     WKX
         STA     AD,X
WTOFE    INC     WKX+1
         LDA     WKX+1
         CMPA    #8
         BNE     WTOFC
         JMP     NORM
*
*  the argument is in A
MATHFN   CLR     MRET
         CLR     MPASS
         LDA     ASIGN
         STA     MNEG
         LDA     FCODE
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
MF3      LDA     AEXP
         CMPA    #61
         BCC     MF4
         RTS
MF4      LDA     FCODE
         CMPA    #FATN
         BNE     MTRIG
         JMP     MATN
*
MCOS     TST     AD+1
         BEQ     MONE
         LDA     AEXP
         CMPA    #61
         BCC     MTRIG
MONE     JMP     PWONE
*
*  WX = |x| modulo 2 pi, then the quadrant
MTRIG    LDA     AEXP
         CMPA    #69               1000000 and more : no digit left
         BLS     MTR1
         JMP     ERVAL
MTR1     LDA     #WX
         JSR     FTOW
         LDA     #4                2 pi * 10000, then * 1000 ...
         STA     MK
MRED     LDA     #WT
         LDB     MK
         JSR     WLDTP
MREDS    LDA     #WX
         LDB     #WT
         JSR     WCMP
         BCS     MREDN
         LDA     #WX
         LDB     #WT
         JSR     WSUB
         BRA     MREDS
MREDN    DEC     MK
         BPL     MRED
         LDA     #WT               pi / 2
         LDB     #108
         JSR     WLDAT
         CLR     MQ
MQUAD    LDA     #WX
         LDB     #WT
         JSR     WCMP
         BCS     MQDONE
         LDA     #WX
         LDB     #WT
         JSR     WSUB
         INC     MQ
         BRA     MQUAD
MQDONE   LDA     FCODE             COS(x) = SIN(x + pi / 2)
         CMPA    #FCOS
         BNE     MOCT
         INC     MQ
         CLR     MNEG              and COS(-x) = COS(x)
MOCT     LDA     MQ                in the odd quadrants SIN <-> COS
         ANDA    #1
         STA     MSC               series used : 0 sine, 1 cosine
         LDA     #WT               above pi / 4 : use pi / 2 - x
         CLRB
         JSR     WLDAT             pi / 4
         LDA     #WX
         LDB     #WT
         JSR     WCMP
         BLS     MSIGN
         LDA     #WT
         LDB     #108
         JSR     WLDAT
         LDA     #WT
         LDB     #WX
         JSR     WSUB
         LDA     #WX
         LDB     #WT
         JSR     WCPY
         LDA     MSC
         EORA    #1
         STA     MSC
MSIGN    LDA     #WR               WR = x
         LDB     #WX
         JSR     WCPY
         LDA     #WU               WU = x * x
         LDB     #WX
         JSR     WCPY
         LDA     #WU
         LDB     #WR
         JSR     WMUL
*        sine, cosine : negative in the quadrants 2 and 3
*        tangent      : negative in the quadrants 1 and 3
         LDB     MQ
         ANDB    #2
         LDA     FCODE
         CMPA    #FTAN
         BNE     MSNEG
         LDB     MQ
         ANDB    #1
MSNEG    TSTB
         BEQ     MSER
         LDA     MNEG
         EORA    #$80
         STA     MNEG
*        WS = sum, WT = term of the series
MSER     LDA     MSC
         BEQ     MSSIN
         LDA     #WT               cosine : first term 1
         JSR     WCLR
         LDA     #1
         STA     WREG+WT+5
         LDA     #1                then / (1 * 2), / (3 * 4) ...
         BRA     MSGO
MSSIN    LDA     #WT               sine : first term x
         LDB     #WR
         JSR     WCPY
         LDA     #2                then / (2 * 3), / (4 * 5) ...
MSGO     STA     MD
         LDA     #WS
         LDB     #WT
         JSR     WCPY
         CLR     MK                0 : subtract the next term
MSLOOP   LDA     #WT
         LDB     #WU
         JSR     WMUL
         LDA     MD
         STA     WN
         LDA     #WT
         JSR     WDIVI
         LDA     MD
         INCA
         STA     WN
         LDA     #WT
         JSR     WDIVI
         LDA     #WT
         JSR     WTSTZ
         BEQ     MSEND
         LDA     #WS
         LDB     #WT
         TST     MK
         BNE     MSADD
         JSR     WSUB
         BRA     MSNEXT
MSADD    JSR     WADD
MSNEXT   LDA     MK
         EORA    #1
         STA     MK
         LDA     MD
         ADDA    #2
         STA     MD
         JMP     MSLOOP
MSEND    LDA     FCODE
         CMPA    #FTAN
         BEQ     MTAN
         LDA     #WS
         JSR     WTOF
         JMP     MFIN
*        TAN : first the sine or cosine of the denominator
MTAN     TST     MPASS
         BNE     MTAN2
         LDA     #1
         STA     MPASS
         LDA     #WZ               keep the first one
         LDB     #WS
         JSR     WCPY
         LDA     MSC               and compute the other one
         EORA    #1
         STA     MSC
         JMP     MSER
*        WZ = the series asked first, WS = the other one
MTAN2    LDA     #WS
         JSR     WTOF
         JSR     ATOB              B = divisor
         LDA     #WZ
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
         LDA     MNEG
         STA     ASIGN
MFRET    RTS
*
*  ATN : rotate (WX, WY) = (1, x) down to angle 0, sum the angles
MATN     CLR     MINV
         CLR     ASIGN
         LDA     AEXP
         CMPA    #64
         BCS     MATSM
         JSR     ATOB              x >= 1 : use 1 / x
         JSR     PWONE
         JSR     FDIV
         LDA     #1
         STA     MINV
MATSM    LDA     #WY
         JSR     FTOW
         LDA     #WX
         JSR     WCLR
         LDA     #1
         STA     WREG+WX+5
         LDA     #WS               the angle
         JSR     WCLR
         CLR     MJ
MATJ     LDA     MJ                WT = X * 10^-j
         STA     WN
         LDA     #WT
         LDB     #WX
         JSR     WSHR
         LDA     #WY
         LDB     #WT
         JSR     WCMP
         BCS     MATNX
         LDA     MJ                WU = Y * 10^-j
         STA     WN
         LDA     #WU
         LDB     #WY
         JSR     WSHR
         LDA     #WY
         LDB     #WT
         JSR     WSUB
         LDA     #WX
         LDB     #WU
         JSR     WADD
         JSR     MUL18             angle = angle + atan(10^-j)
         LDA     #WT
         JSR     WLDAT
         LDA     #WS
         LDB     #WT
         JSR     WADD
         JMP     MATJ
MATNX    INC     MJ
         LDA     MJ
         CMPA    #6
         BEQ     MATEND
         JMP     MATJ
MATEND   LDA     #WY               what is left is Y / X
         LDB     #WX
         JSR     WDIV
         LDA     #WS
         LDB     #WY
         JSR     WADD
         TST     MINV
         BEQ     MATOUT
         LDA     #WT               pi / 2 - angle
         LDB     #108
         JSR     WLDAT
         LDA     #WT
         LDB     #WS
         JSR     WSUB
         LDA     #WS
         LDB     #WT
         JSR     WCPY
MATOUT   LDA     #WS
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
ML2      LDA     AEXP
         STA     MQ                e + 64
         LDA     #64               A = m
         STA     AEXP
         LDA     #WY
         JSR     FTOW
         LDA     #WS               ln m = 0 when m = 1
         JSR     WCLR
         LDA     #WT
         JSR     WCLR
         LDA     #1
         STA     WREG+WT+5
         LDA     #WY
         LDB     #WT
         JSR     WCMP
         BNE     ML3
         JMP     MLEXP
ML3      LDA     #WS               WS = ln 10
         LDB     #108
         JSR     WLDLN
         LDA     #WZ               WZ = 10
         JSR     WCLR
         LDA     #1
         STA     WREG+WZ+4
         CLR     MJ
MLJ      LDA     MJ                WT = y * (1 + 10^-j)
         STA     WN
         LDA     #WT
         LDB     #WY
         JSR     WSHR
         LDA     #WT
         LDB     #WY
         JSR     WADD
         LDA     #WT
         LDB     #WZ
         JSR     WCMP
         BHI     MLNX
         LDA     #WY
         LDB     #WT
         JSR     WCPY
         JSR     MUL18
         LDA     #WT
         JSR     WLDLN
         LDA     #WS
         LDB     #WT
         JSR     WSUB
         JMP     MLJ
MLNX     INC     MJ
         LDA     MJ
         CMPA    #6
         BEQ     MLREST
         JMP     MLJ
MLREST   LDA     #WZ               what is left : (10 - y) / 10
         LDB     #WY
         JSR     WSUB
         LDA     #1
         STA     WN
         LDA     #WZ
         LDB     #WZ
         JSR     WSHR
         LDA     #WS
         LDB     #WZ
         JSR     WSUB
*        add e * ln 10
MLEXP    LDA     #WT
         LDB     #108
         JSR     WLDLN
         LDA     #WX               |e| * ln 10
         JSR     WCLR
         CLR     MNEG
         LDA     MQ
         SUBA    #64
         STA     MK
         LDA     MQ
         CMPA    #64
         BCC     MLEMUL
         LDA     #64
         SUBA    MQ
         STA     MK
         LDA     #$80
         STA     MNEG
MLEMUL   LDA     MK
         BEQ     MLESUM
         DEC     MK
         LDA     #WX
         LDB     #WT
         JSR     WADD
         BRA     MLEMUL
MLESUM   TST     MNEG
         BNE     MLENEG
         LDA     #WS
         LDB     #WX
         JSR     WADD
         BRA     MLOUT
MLENEG   LDA     #WX               - (|e| * ln 10 - ln m)
         LDB     #WS
         JSR     WSUB
         LDA     #WS
         LDB     #WX
         JSR     WCPY
MLOUT    LDA     MRET
         CMPA    #1
         BEQ     PWMUL
         LDA     #WS
         JSR     WTOF
         JMP     MFIN
*
*  ^ : WS = |LOG(A)|, with all its digits. WX = WS * |B|
PWMUL    LDX     #4
PWM2     LDA     MPEXP-1,X
         STA     PNUM-1,X
         LEAX    -1,X
         BNE     PWM2
         JSR     UNPACK            A = B
         LDA     ASIGN
         EORA    MNEG
         STA     MNEG              sign of the product
         LDA     AEXP
         STA     MK
         LDA     #WX
         JSR     WCLR
PWMUP    LDA     MK                WS = WS * 10^e
         CMPA    #64
         BLS     PWMDN
         DECA
         STA     MK
         LDA     WREG+WS           no room left : too big anyway
         BEQ     PWMUP2
         JMP     MEBIG
PWMUP2   LDA     #WS
         JSR     WSHL
         BRA     PWMUP
PWMDN    LDA     MK
         CMPA    #64
         BCC     PWMGO
         INCA
         STA     MK
         LDA     #1
         STA     WN
         LDA     #WS
         LDB     #WS
         JSR     WSHR
         BRA     PWMDN
PWMGO    LDA     #1                the 6 digits of B
         STA     MJ
PWMDIG   JSR     MJX
         LDA     AD,X
         STA     MK
PWMADD   LDA     MK
         BEQ     PWMNX
         DEC     MK
         LDA     #WX
         LDB     #WS
         JSR     WADD
         BRA     PWMADD
PWMNX    LDA     #1
         STA     WN
         LDA     #WS
         LDB     #WS
         JSR     WSHR
         INC     MJ
         LDA     MJ
         CMPA    #7
         BNE     PWMDIG
         LDA     #2
         STA     MRET
         LDA     WREG+WX           1000 and more
         ORA     WREG+WX+1
         ORA     WREG+WX+2
         BEQ     MEXPW
         JMP     MEBIG
*
*  EXP : |x| = k * ln 10 + r
MEXP     TST     AD+1
         BNE     MEXP1
         JMP     MEONE
MEXP1    LDA     AEXP
         CMPA    #66
         BLS     MEXP2
         JMP     MEBIG             1000 and more
MEXP2    LDA     #WX
         JSR     FTOW
MEXPW    LDA     #WT               100 * ln 10
         LDB     #108
         JSR     WLDLN
         LDA     #WT
         JSR     WSHL
         LDA     #WT
         JSR     WSHL
         CLR     MK                k
         CLR     MJ                0, 1, 2 : hundreds, tens, units
MEKS     LDA     #WX
         LDB     #WT
         JSR     WCMP
         BCS     MEKN
         LDA     #WX
         LDB     #WT
         JSR     WSUB
         LDA     MJ
         BEQ     MEK100
         CMPA    #1
         BEQ     MEK10
         LDA     #1
         BRA     MEKADD
MEK100   LDA     #100
         BRA     MEKADD
MEK10    LDA     #10
MEKADD   ADDA    MK
         STA     MK
         CMPA    #150
         BHI     MEKBIG
         BRA     MEKS
MEKBIG   JMP     MEBIG
MEKN     LDA     #1
         STA     WN
         LDA     #WT
         LDB     #WT
         JSR     WSHR
         INC     MJ
         LDA     MJ
         CMPA    #3
         BNE     MEKS
         TST     MNEG              e^-x = 10^-(k+1) * e^(ln 10 - r)
         BEQ     MEDIG
         LDA     #WX
         JSR     WTSTZ
         BEQ     MEDIG
         INC     MK
         LDA     #WT
         LDB     #108
         JSR     WLDLN
         LDA     #WT
         LDB     #WX
         JSR     WSUB
         LDA     #WX
         LDB     #WT
         JSR     WCPY
*        r = sum of nj * ln(1 + 10^-j) + rest
MEDIG    CLR     MJ
MEDJ     JSR     MJX
         CLR     MNJ,X
         JSR     MUL18
         LDA     #WT
         JSR     WLDLN
MEDS     LDA     #WX
         LDB     #WT
         JSR     WCMP
         BCS     MEDN
         LDA     #WX
         LDB     #WT
         JSR     WSUB
         JSR     MJX
         INC     MNJ,X
         BRA     MEDS
MEDN     INC     MJ
         LDA     MJ
         CMPA    #6
         BNE     MEDJ
         LDA     #1                y = 1 + rest
         ADDA    WREG+WX+5
         STA     WREG+WX+5
         CLR     MJ
MEMJ     JSR     MJX               then y = y * (1 + 10^-j), nj times
         LDA     MNJ,X
         BEQ     MEMN
         DECA
         STA     MNJ,X
         LDA     MJ
         STA     WN
         LDA     #WT
         LDB     #WX
         JSR     WSHR
         LDA     #WX
         LDB     #WT
         JSR     WADD
         BRA     MEMJ
MEMN     INC     MJ
         LDA     MJ
         CMPA    #6
         BNE     MEMJ
         LDA     #WX
         JSR     WTOF
*        add k to the exponent, or subtract it
         TST     MNEG
         BEQ     MEPOS
         LDA     AEXP
         CMPA    MK
         BCS     MEZERO
         SUBA    MK
         STA     AEXP
         RTS
MEPOS    LDA     MK
         CMPA    #64
         BHI     MEERR
         ADDA    AEXP
         CMPA    #127
         BHI     MEERR
         STA     AEXP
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
POWF2    LDA     PNUM-1,X
         STA     PBASE-1,X
         LEAX    -1,X
         BNE     POWF2
         JSR     BTOA
         JSR     PACK              keep B
         LDX     #4
POWF3    LDA     PNUM-1,X
         STA     MPEXP-1,X
         LEAX    -1,X
         BNE     POWF3
         LDX     #4
POWF4    LDA     PBASE-1,X
         STA     PNUM-1,X
         LEAX    -1,X
         BNE     POWF4
         JSR     UNPACK
         LDA     #1
         STA     MRET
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
