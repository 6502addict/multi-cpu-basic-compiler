*  rt2650.asm : runtime library of the programs compiled by basc.
*  basc writes this file in front of the compiled program ; it is not
*  assembled alone. The floating point and print routines are those of
*  the BASIC 2650 interpreter. Unlicense : free for all.
*
*  The parts between *>NAME and *<NAME are copied when needed.
*
*  Floating point : 4 bytes packed BCD in memory, 6 digits.
*    A = first operand and result, B = second operand.
*  Integers : 2 bytes, high byte first, operands IA and IB, result IA.
*  A memory address is given in R2 (high) and R3 (low).
*  A comparison returns R0 = 1 (less), 2 (equal) or 4 (greater).
*
*>CORE
R0       EQU     0
R1       EQU     1
R2       EQU     2
R3       EQU     3
EQ       EQU     0
GT       EQU     1
LT       EQU     2
UN       EQU     3
*
RS       EQU     H'10'
WC       EQU     H'08'
COM      EQU     H'02'
CR       EQU     13
LF       EQU     10
*
*======================================================================
*  MACHINE INTERFACE
*  CHIN and COUT keep R1, R2, R3 and return with RS = 0 and WC = 0.
*======================================================================
CHIN     EQU     H'0286'           PIPBUG : read a character
COUT     EQU     H'02B4'           PIPBUG : write a character
MONITOR  EQU     H'0000'           END and errors jump there
UDATA    EQU     H'7FFC'           2651, used only to see a Ctrl-C
USTAT    EQU     H'7FFD'
RXRDY    EQU     H'02'
CTRLC    EQU     3
*
         ORG     H'0440'
*
         BCTA,UN MAIN              G440 : run the program
*
*  stop if Ctrl-C has been typed. Without a 2651 : CHKBRK RETC,UN
CHKBRK   LODA,R0 *AUSTAT
         ANDI,R0 RXRDY
         RETC,EQ
         LODA,R0 *AUDATA
         ANDI,R0 H'7F'
         COMI,R0 CTRLC
         BCTA,EQ ERBRK
         RETC,UN
AUSTAT   ACON    USTAT
AUDATA   ACON    UDATA
*======================================================================
*
*  set the state of the runtime and clear the variables of the program
RTINIT   CPSL    RS+WC
         PPSL    COM               unsigned compares
         LODI,R0 0
         STRA,R0 COL
         STRA,R0 TOSTR
         STRA,R0 ERRFL
         STRA,R0 GSP
         STRA,R0 LINENO
         STRA,R0 LINENO+1
         LODI,R0 WRAPV             set by the compiler : option -w
         STRA,R0 WRAP
         LODI,R0 VARBEG/256
         STRA,R0 P
         LODI,R0 VARBEG-VARBEG/256*256
         STRA,R0 P+1
         LODI,R0 VAREND/256
         STRA,R0 PEND
         LODI,R0 VAREND-VAREND/256*256
         STRA,R0 PEND+1
*  clear the memory from [P] to [PEND] excluded
MEMCLR   LODA,R0 P+1
         COMA,R0 PEND+1
         BCFR,EQ MEMCL1
         LODA,R0 P
         COMA,R0 PEND
         RETC,EQ
MEMCL1   LODI,R0 0
         STRA,R0 *P
         LODA,R0 P+1
         ADDI,R0 1
         STRA,R0 P+1
         BCFR,EQ MEMCLR
         LODA,R0 P
         ADDI,R0 1
         STRA,R0 P
         BCTR,UN MEMCLR
*
*  end of the program
RTEND    LODA,R0 COL
         COMI,R0 0
         BCTR,EQ RTEND1
         BSTA,UN CRLF
RTEND1   BCTA,UN MONITOR
*
*----------------------------------------------------------------------
*  Errors
*----------------------------------------------------------------------
ERBRK    LODI,R2 MSGBK-MSGS
         BCTR,UN RTERR
ERMATH   LODI,R2 MSGMA-MSGS
         BCTR,UN RTERR
EROVF    LODI,R2 MSGOV-MSGS
         BCTR,UN RTERR
ERSTR    LODI,R2 MSGSL-MSGS
         BCTA,UN RTERR
ERVAL    LODI,R2 MSGVA-MSGS
         BCTR,UN RTERR
ERSTK    LODI,R2 MSGST-MSGS
         BCTR,UN RTERR
ERRET    LODI,R2 MSGRT-MSGS
RTERR    STRA,R2 MSGX
         LODA,R0 COL
         COMI,R0 0
         BCTR,EQ RTERR1
         BSTA,UN CRLF
RTERR1   LODA,R2 MSGX
         BSTA,UN PRMSG
         LODA,R0 LINENO
         IORA,R0 LINENO+1
         BCTR,EQ RTERR2
         LODI,R2 MSGIN-MSGS
         BSTA,UN PRMSG
         LODA,R0 LINENO
         STRA,R0 IA
         LODA,R0 LINENO+1
         STRA,R0 IA+1
         BSTA,UN ITOF
         BSTA,UN PRNUM
RTERR2   BSTA,UN CRLF
         BCTA,UN MONITOR
*
PRMSG    STRA,R2 MSGX
PMLOOP   LODA,R2 MSGX
         LODA,R0 MSGS,R2
         COMI,R0 0
         RETC,EQ
         ADDI,R2 1
         STRA,R2 MSGX
         BSTA,UN PUTC
         BCTR,UN PMLOOP
*
MSGS     EQU     $
MSGBK    DATA    A'BREAK',0
MSGMA    DATA    A'MATH ERROR',0
MSGOV    DATA    A'OVERFLOW ERROR',0
MSGST    DATA    A'MEMORY ERROR',0
MSGRT    DATA    A'RETURN ERROR',0
MSGVA    DATA    A'VALUE ERROR',0
MSGIN    DATA    A' IN',0
MSGSL    DATA    A'STRING TOO LONG',0
MSGRE    DATA    A'REDO',0
MSGOD    DATA    A'OUT OF DATA',0
*
*----------------------------------------------------------------------
*  GOSUB stack : 16 levels
*----------------------------------------------------------------------
*  R2 R3 = return address
GPUSH    LODA,R1 GSP
         COMI,R1 64
         BCFA,LT ERSTK
         LODZ    R2
         STRA,R0 GSTK,R1
         LODZ    R3
         STRA,R0 GSTK+1,R1
         ADDI,R1 2
         STRA,R1 GSP
         RETC,UN
*  RETURN : jumped to, not called
GRET     LODA,R1 GSP
         COMI,R1 0
         BCTA,EQ ERRET
         SUBI,R1 2
         STRA,R1 GSP
         LODA,R0 GSTK,R1
         STRA,R0 P
         LODA,R0 GSTK+1,R1
         STRA,R0 P+1
         BCTA,UN *P
*
*----------------------------------------------------------------------
*  Floating point moves and operations
*----------------------------------------------------------------------
*  A = the number at R2 R3
FLDA     STRA,R2 P
         STRA,R3 P+1
         LODI,R1 4
FLDAL    LODA,R0 *P,R1,-
         STRA,R0 PNUM,R1
         BRNR,R1 FLDAL
         BCTA,UN UNPACK
*  B = the number at R2 R3 (A is lost)
FLDB     BSTA,UN FLDA
         BCTA,UN ATOB
*  the number at R2 R3 = A, after an operation
FSTA     LODA,R0 ERRFL
         COMI,R0 0
         BCFA,EQ ERMATH
         STRA,R2 P
         STRA,R3 P+1
         BSTA,UN PACK
         LODI,R1 4
FSTAL    LODA,R0 PNUM,R1,-
         STRA,R0 *P,R1
         BRNR,R1 FSTAL
         RETC,UN
*
FSUB     BSTA,UN NEGB
         BCTA,UN FADD
*
FNEG     LODA,R0 AD+1
         COMI,R0 0
         RETC,EQ                   zero has no sign
         LODA,R0 ASIGN
         EORI,R0 H'80'
         STRA,R0 ASIGN
         RETC,UN
*
NEGB     LODA,R0 BSIGN
         EORI,R0 H'80'
         STRA,R0 BSIGN
         RETC,UN
*
*  compare A with B
FCMP     BSTA,UN FSUB
         LODA,R0 ERRFL
         COMI,R0 0
         BCFA,EQ ERMATH
         LODA,R0 AD+1
         COMI,R0 0
         BCTR,EQ CMPEQ
         LODA,R0 ASIGN
         COMI,R0 0
         BCTR,EQ CMPGT
CMPLT    LODI,R0 1
         RETC,UN
CMPEQ    LODI,R0 2
         RETC,UN
CMPGT    LODI,R0 4
         RETC,UN
*
*----------------------------------------------------------------------
*  Blocks, strings and arrays. A string is its length, then characters.
*----------------------------------------------------------------------
SRCA     STRA,R2 PSRC
         STRA,R3 PSRC+1
         RETC,UN
DSTA     STRA,R2 PDST
         STRA,R3 PDST+1
         RETC,UN
*  copy the string [PSRC] to [PDST], or R1 bytes with BCOPY
SCOPY    LODA,R1 *PSRC
         COMI,R1 SMAX              longer than a string of the program
         BCTA,GT ERSTR
         ADDI,R1 1
BCOPY    LODA,R0 *PSRC,R1,-
         STRA,R0 *PDST,R1
         BRNR,R1 BCOPY
         RETC,UN
*
*  compare the string [PSRC] with the string [PDST]
SCMP     LODA,R0 *PSRC
         STRA,R0 SLEN
         LODA,R0 *PDST
         STRA,R0 SLEN2
         LODI,R1 0                 characters already equal
SCMPL    COMA,R1 SLEN
         BCTR,EQ SCMPE1
         COMA,R1 SLEN2
         BCTA,EQ CMPGT             the second one is shorter
         ADDI,R1 1
         LODA,R0 *PSRC,R1
         COMA,R0 *PDST,R1
         BCTA,LT CMPLT
         BCTA,GT CMPGT
         BCTR,UN SCMPL
SCMPE1   COMA,R1 SLEN2
         BCTA,EQ CMPEQ
         BCTA,UN CMPLT
*
*  append the string [PSRC] to the string [PDST]
SAPP     LODA,R0 *PDST
         STRZ    R2                R2 = length before
         LODA,R0 *PSRC
         STRA,R0 SLEN2
         ADDZ    R2
         TPSL    H'01'
         BCTA,EQ ERSTR             more than 255 characters
         COMI,R0 SMAX
         BCTA,GT ERSTR
         STRA,R0 *PDST
         LODZ    R2
         STRZ    R3
         LODI,R1 0
SAPPL    COMA,R1 SLEN2
         RETC,EQ
         ADDI,R1 1
         ADDI,R3 1
         LODA,R0 *PSRC,R1
         STRA,R0 *PDST,R3
         BCTR,UN SAPPL
*
*  RIGHT$ : [PDST] = the last IB characters of [PSRC]
SRIGHT   BSTA,UN SCOUNT
         LODA,R0 *PSRC
         STRA,R0 SLEN2
         LODI,R2 1                 start
         LODA,R0 CNT
         COMA,R0 SLEN2
         BCFA,LT SSUB3
         LODA,R0 SLEN2
         SUBA,R0 CNT
         ADDI,R0 1
         STRZ    R2
         BCTA,UN SSUB3
*  CNT = IB, 255 at most
SCOUNT   LODA,R0 IB
         ANDI,R0 H'80'
         BCFA,EQ ERVAL
         LODA,R1 IB+1
         LODA,R0 IB
         COMI,R0 0
         BCTR,EQ SCNT1
         LODI,R1 255
SCNT1    STRA,R1 CNT
         RETC,UN
*
*  MID$ : [PDST] = IB characters of [PSRC] from the position IA (1...)
SSUB     BSTA,UN SCOUNT
         LODA,R0 IA
         ANDI,R0 H'80'
         BCFA,EQ ERVAL
         LODA,R0 IA
         IORA,R0 IA+1
         BCTA,EQ ERVAL
         LODA,R0 *PSRC
         STRA,R0 SLEN2
         LODA,R2 IA+1
         LODA,R0 IA
         COMI,R0 0
         BCFR,EQ SSUB0             past 255 : nothing
SSUB3    COMA,R2 SLEN2             R2 = start
         BCFR,GT SSUB1
SSUB0    LODI,R0 0
         STRA,R0 CNT
         LODI,R2 1
         BCTR,UN SSUB2
SSUB1    LODA,R0 SLEN2             characters available
         SUBZ    R2
         ADDI,R0 1
         COMA,R0 CNT
         BCTR,GT SSUB2
         STRA,R0 CNT
SSUB2    LODA,R0 CNT
         STRA,R0 *PDST
         LODZ    R2
         SUBI,R0 1
         STRZ    R1                R1 = source index
         LODI,R3 0
SSUBL    COMA,R3 CNT
         RETC,EQ
         ADDI,R3 1
         ADDI,R1 1
         LODA,R0 *PSRC,R1
         STRA,R0 *PDST,R3
         BCTR,UN SSUBL
*
*  IA = length of [PSRC]
SLENF    LODA,R0 *PSRC
         BCTR,UN SBYTE
*  IA = code of the first character of [PSRC]
SASC     LODA,R0 *PSRC
         COMI,R0 0
         BCTA,EQ ERVAL
         LODI,R1 1
         LODA,R0 *PSRC,R1
SBYTE    STRA,R0 IA+1
         LODI,R0 0
         STRA,R0 IA
         RETC,UN
*
*  [PDST] = the character of code IA
SCHR     LODA,R0 IA
         COMI,R0 0
         BCFA,EQ ERVAL
         LODI,R1 1
         LODA,R0 IA+1
         STRA,R0 *PDST,R1
         LODI,R0 1
         STRA,R0 *PDST
         RETC,UN
*
*  [PDST] = the number A as PRINT writes it, without the blank
SSTR     LODA,R0 ERRFL
         COMI,R0 0
         BCFA,EQ ERMATH
         LODA,R0 PDST+1            the buffer is aligned on 256
         ADDI,R0 1
         STRA,R0 SWP+1
         LODA,R0 PDST
         STRA,R0 SWP
         LODI,R0 0
         STRA,R0 SLEN
         LODI,R0 1
         STRA,R0 TOSTR
         BSTA,UN PRNUM
         LODI,R0 0
         STRA,R0 TOSTR
         LODA,R0 SLEN
         STRA,R0 *PDST
         RETC,UN
*
*  R2 R3 = address of the element IA (and IB) of the array described
*  at R2 R3 : base (2), n1 (2), n2 (2, 0 = one subscript), log2 size
ARRADR   STRA,R2 P
         STRA,R3 P+1
         LODI,R1 7
ARRD     LODA,R0 *P,R1,-
         STRA,R0 ADESC,R1
         BRNR,R1 ARRD
         LODA,R0 IA                0 <= IA < n1
         COMA,R0 ADESC+2
         BCTR,LT ARR1
         BCTA,GT ERVAL
         LODA,R0 IA+1
         COMA,R0 ADESC+3
         BCFA,LT ERVAL
ARR1     LODA,R2 IA                R2 R3 = offset in elements
         LODA,R3 IA+1
         LODA,R0 ADESC+4
         IORA,R0 ADESC+5
         BCTA,EQ ARRSC             one subscript
         LODA,R0 IB                0 <= IB < n2
         COMA,R0 ADESC+4
         BCTR,LT ARR2
         BCTA,GT ERVAL
         LODA,R0 IB+1
         COMA,R0 ADESC+5
         BCFA,LT ERVAL
ARR2     LODI,R2 0                 offset = IA * n2 + IB
         LODI,R3 0
         LODA,R0 IB
         STRA,R0 MB
         LODA,R0 IB+1
         STRA,R0 MB+1
ARRM     LODA,R0 IA
         IORA,R0 IA+1
         BCTR,EQ ARR3
         PPSL    WC+1              IA = IA - 1
         LODA,R0 IA+1
         SUBI,R0 1
         STRA,R0 IA+1
         LODA,R0 IA
         SUBI,R0 0
         STRA,R0 IA
         CPSL    H'01'             offset = offset + n2
         LODZ    R3
         ADDA,R0 ADESC+5
         STRZ    R3
         LODZ    R2
         ADDA,R0 ADESC+4
         STRZ    R2
         CPSL    WC
         BCTR,UN ARRM
ARR3     CPSL    H'01'
         PPSL    WC
         LODZ    R3
         ADDA,R0 MB+1
         STRZ    R3
         LODZ    R2
         ADDA,R0 MB
         STRZ    R2
         CPSL    WC
ARRSC    LODA,R1 ADESC+6           offset in bytes
ARRSH    CPSL    H'01'
         PPSL    WC
         LODZ    R3
         ADDZ    R3
         STRZ    R3
         LODZ    R2
         ADDZ    R2
         STRZ    R2
         CPSL    WC
         BDRR,R1 ARRSH
         CPSL    H'01'             + base
         PPSL    WC
         LODZ    R3
         ADDA,R0 ADESC+1
         STRZ    R3
         LODZ    R2
         ADDA,R0 ADESC
         STRZ    R2
         CPSL    WC
         RETC,UN
*
*----------------------------------------------------------------------
*  Integers
*----------------------------------------------------------------------
*  R0 = 0 or not : IA = 0 (false) or -1 (true)
BOOL     COMI,R0 0
         BCTR,EQ BOOL0
         LODI,R0 H'FF'
BOOL0    STRA,R0 IA
         STRA,R0 IA+1
         RETC,UN
*
*  compare IA with IB, signed : the sign bits are inverted
ICMP     LODA,R1 IB
         EORI,R1 H'80'
         LODA,R0 IA
         EORI,R0 H'80'
         COMZ    R1
         BCTA,LT CMPLT
         BCTA,GT CMPGT
         LODA,R0 IA+1
         COMA,R0 IB+1
         BCTA,LT CMPLT
         BCTA,GT CMPGT
         BCTA,UN CMPEQ
*
*  IA = IA + IB, error if the result does not fit
IADD     LODA,R0 IA
         STRA,R0 OLD               sign of the first operand
         CPSL    H'01'
         PPSL    WC                additions with carry
         LODA,R0 IA+1
         ADDA,R0 IB+1
         STRA,R0 IA+1
         LODA,R0 IA
         ADDA,R0 IB
         STRA,R0 IA
         CPSL    WC
*        overflow : both operands of one sign, the result of the other
         EORA,R0 OLD
         STRA,R0 OVF
         LODA,R0 IB
         EORA,R0 OLD
         EORI,R0 H'FF'             1 when the signs were equal
         ANDA,R0 OVF
         ANDI,R0 H'80'
         BCFA,EQ IOVF
         RETC,UN
*
*  IA = IA - IB
ISUB     LODA,R0 IA
         STRA,R0 OLD
         PPSL    WC+1              no borrow at the start
         LODA,R0 IA+1
         SUBA,R0 IB+1
         STRA,R0 IA+1
         LODA,R0 IA
         SUBA,R0 IB
         STRA,R0 IA
         CPSL    WC
*        overflow : operands of different signs and the sign changes
         EORA,R0 OLD
         STRA,R0 OVF
         LODA,R0 IB
         EORA,R0 OLD
         ANDA,R0 OVF
         ANDI,R0 H'80'
         BCFA,EQ IOVF
         RETC,UN
*  overflow : an error, or the wrapped result already in IA with option -w
IOVF     LODA,R0 WRAP
         BCTA,EQ EROVF
         RETC,UN
*
*  IA = -IA
INEG     LODA,R0 IA
         STRA,R0 IB
         LODA,R0 IA+1
         STRA,R0 IB+1
         LODI,R0 0
         STRA,R0 IA
         STRA,R0 IA+1
         BCTA,UN ISUB
*
*  IA = ABS(IA)
IABS     LODA,R0 IA
         ANDI,R0 H'80'
         RETC,EQ
         BCTA,UN INEG
*  IA = SGN(IA)
ISGN     LODA,R0 IA
         ANDI,R0 H'80'
         BCFR,EQ ISGNM
         LODA,R0 IA
         IORA,R0 IA+1
         RETC,EQ
         LODI,R0 0
         STRA,R0 IA
         LODI,R0 1
         STRA,R0 IA+1
         RETC,UN
ISGNM    LODI,R0 H'FF'
         STRA,R0 IA
         STRA,R0 IA+1
         RETC,UN
*
*  R2 R3 = - (R2 R3)
NEG23    EORI,R2 H'FF'
         EORI,R3 H'FF'
         ADDI,R3 1
         COMI,R3 0
         RETC,GT
         RETC,LT
         ADDI,R2 1
         RETC,UN
*
*  IA = IA * IB : shift and add on the absolute values
IMUL     LODA,R0 IA
         EORA,R0 IB
         STRA,R0 SIGN
         LODA,R2 IA                |IA| -> MA
         LODA,R3 IA+1
         COMI,R2 H'80'
         BCTR,LT IMUL1
         BSTA,UN NEG23
IMUL1    STRA,R2 MA
         STRA,R3 MA+1
         LODA,R2 IB                |IB| -> MB
         LODA,R3 IB+1
         COMI,R2 H'80'
         BCTR,LT IMUL2
         BSTA,UN NEG23
IMUL2    STRA,R2 MB
         STRA,R3 MB+1
         LODI,R2 0                 result
         LODI,R3 0
         LODI,R1 16
IMULL    CPSL    H'01'             result = result * 2
         PPSL    WC
         LODZ    R3
         ADDZ    R3
         STRZ    R3
         LODZ    R2
         ADDZ    R2
         STRZ    R2
         TPSL    H'01'
         BCFR,EQ IMOK1
         LODA,R0 WRAP              option -w : the carry is dropped
         BCTA,EQ IMOVF
IMOK1
         CPSL    H'01'             MB = MB * 2, the bit taken out
         LODA,R0 MB+1
         ADDA,R0 MB+1
         STRA,R0 MB+1
         LODA,R0 MB
         ADDA,R0 MB
         STRA,R0 MB
         TPSL    H'01'
         BCFR,EQ IMULN             bit 0 : nothing to add
         CPSL    H'01'
         LODZ    R3
         ADDA,R0 MA+1
         STRZ    R3
         LODZ    R2
         ADDA,R0 MA
         STRZ    R2
         TPSL    H'01'
         BCFR,EQ IMOK2
         LODA,R0 WRAP              option -w : the carry is dropped
         BCTA,EQ IMOVF
IMOK2
IMULN    CPSL    WC
         BDRA,R1 IMULL
         LODA,R0 WRAP              option -w : any value is fine
         BCFR,EQ IMUL3
         COMI,R2 H'80'
         BCTR,LT IMUL3             below 32768 : it fits
         LODA,R0 SIGN              -32768 is the only other value
         ANDI,R0 H'80'
         BCTA,EQ EROVF
         COMI,R2 H'80'
         BCFA,EQ EROVF
         COMI,R3 0
         BCFA,EQ EROVF
IMUL3    LODA,R0 SIGN
         ANDI,R0 H'80'
         BCTR,EQ IMUL4
         BSTA,UN NEG23
IMUL4    STRA,R2 IA
         STRA,R3 IA+1
         RETC,UN
IMOVF    CPSL    WC
         BCTA,UN EROVF
*
*  A = IA
ITOF     BSTA,UN CLRA
         LODA,R2 IA
         LODA,R3 IA+1
         LODI,R0 0
         STRA,R0 SIGN
         COMI,R2 H'80'
         BCTR,LT ITOF1
         BSTA,UN NEG23
         LODI,R0 H'80'
         STRA,R0 SIGN
ITOF1    STRA,R2 MA                magnitude, 0 to 32768
         STRA,R3 MA+1
         LODI,R1 0                 digit 1 to 5
ITOFD    LODI,R2 0                 count of the power of ten
ITOFS    LODA,R0 MA                magnitude >= power ?
         COMA,R0 POW10,R1
         BCTR,LT ITOFN
         BCTR,GT ITOFSUB
         LODA,R0 MA+1
         COMA,R0 POW10+5,R1
         BCTR,LT ITOFN
ITOFSUB  PPSL    WC+1
         LODA,R0 MA+1
         SUBA,R0 POW10+5,R1
         STRA,R0 MA+1
         LODA,R0 MA
         SUBA,R0 POW10,R1
         STRA,R0 MA
         CPSL    WC
         ADDI,R2 1
         BCTR,UN ITOFS
ITOFN    LODZ    R2
         STRA,R0 AD+1,R1
         ADDI,R1 1
         COMI,R1 5
         BCFR,EQ ITOFD
         LODI,R0 68                the first digit is 10000
         STRA,R0 AEXP
         LODA,R0 SIGN
         STRA,R0 ASIGN
         BCTA,UN NORM
*        10000 1000 100 10 1 : the high bytes, then the low bytes
POW10    DATA    H'27,03,00,00,00'
         DATA    H'10,E8,64,0A,01'
*
*  IA = the integer part of A (toward zero, as INT)
FTRUNC   LODA,R0 AEXP
         COMI,R0 64
         BCTR,LT FTR0
         COMI,R0 68
         BCTA,GT FTOI
         SUBI,R0 62                first digit to drop
         STRZ    R1
FTRL     LODI,R0 0
         STRA,R0 AD,R1
         ADDI,R1 1
         COMI,R1 9
         BCFR,EQ FTRL
         BCTA,UN FTOI
FTR0     LODI,R0 0
         STRA,R0 IA
         STRA,R0 IA+1
         RETC,UN
*
*  IA = A rounded to the nearest integer (a half goes away from zero)
FTOI     LODA,R0 ERRFL
         COMI,R0 0
         BCFA,EQ ERMATH
         LODI,R2 0                 magnitude
         LODI,R3 0
         LODA,R0 AEXP
         COMI,R0 63
         BCTA,LT FTOI4             below 0.1 : 0
         COMI,R0 68
         BCTA,GT EROVF             100000 and more
         SUBI,R0 63                number of digits before the point
         STRA,R0 NDIG
         LODI,R1 1
FTOID    LODA,R0 NDIG
         COMI,R0 0
         BCTA,EQ FTOIR
         SUBI,R0 1
         STRA,R0 NDIG
*        magnitude = magnitude * 10 + digit
         STRA,R2 MA
         STRA,R3 MA+1
         LODI,R0 9
         STRA,R0 MCNT
FTOIM    CPSL    H'01'
         PPSL    WC
         LODZ    R3
         ADDA,R0 MA+1
         STRZ    R3
         LODZ    R2
         ADDA,R0 MA
         STRZ    R2
         TPSL    H'01'
         BCTA,EQ IMOVF
         CPSL    WC
         LODA,R0 MCNT
         SUBI,R0 1
         STRA,R0 MCNT
         BCFR,EQ FTOIM
         CPSL    H'01'
         PPSL    WC
         LODZ    R3
         ADDA,R0 AD,R1
         STRZ    R3
         LODZ    R2
         ADDI,R0 0
         STRZ    R2
         TPSL    H'01'
         BCTA,EQ IMOVF
         CPSL    WC
         ADDI,R1 1
         BCTA,UN FTOID
FTOIR    LODA,R0 AD,R1             first digit after the point
         COMI,R0 5
         BCTR,LT FTOI4
         ADDI,R3 1
         COMI,R3 0
         BCFR,EQ FTOI4
         ADDI,R2 1
FTOI4    COMI,R2 H'80'
         BCTR,LT FTOI5
         BCTA,GT EROVF
         COMI,R3 0
         BCFA,EQ EROVF
         LODA,R0 ASIGN             32768 only if negative
         COMI,R0 0
         BCTA,EQ EROVF
FTOI5    LODA,R0 ASIGN
         COMI,R0 0
         BCTR,EQ FTOI6
         BSTA,UN NEG23
FTOI6    STRA,R2 IA
         STRA,R3 IA+1
         RETC,UN
*
*----------------------------------------------------------------------
*  PRINT
*----------------------------------------------------------------------
*  A, followed by a space
PRFLT    LODA,R0 ERRFL
         COMI,R0 0
         BCFA,EQ ERMATH
         BSTA,UN PRNUM
         LODI,R0 A' '
         BCTA,UN PUTC
*  the string at R2 R3 (length, characters) ; R2 = 0 : empty
PRSTR    COMI,R2 0
         RETC,EQ
         STRA,R2 P
         STRA,R3 P+1
         LODA,R0 *P
         STRA,R0 SLEN
         LODI,R3 0
PRSL     COMA,R3 SLEN
         RETC,EQ
         ADDI,R3 1
         LODA,R0 *P,R3
         BSTA,UN PUTC
         BCTR,UN PRSL
*  TAB : blanks up to the column IA (127 at most)
PRCOL    LODA,R0 IA
         ANDI,R0 H'80'
         BCFA,EQ ERVAL
         LODA,R0 IA
         COMI,R0 0
         BCFR,EQ PRCMAX
         LODA,R0 IA+1
         COMI,R0 127
         BCTR,LT PRCL
PRCMAX   LODI,R0 127
         STRA,R0 IA+1
PRCL     LODA,R0 COL
         COMA,R0 IA+1
         RETC,GT
         RETC,EQ
         LODI,R0 A' '
         BSTA,UN PUTC
         BCTR,UN PRCL
*
*  next column multiple of 13
PRTAB    LODI,R0 A' '
         BSTA,UN PUTC
         LODA,R0 COL
PRZONE   COMI,R0 13
         BCTR,LT PRZEND
         SUBI,R0 13
         BCTR,UN PRZONE
PRZEND   COMI,R0 0
         BCFR,EQ PRTAB
         RETC,UN
*
*
*  print R0 and count the column, or add it to a string (STR$)
PUTC     STRA,R0 CHSAV
         LODA,R0 TOSTR
         COMI,R0 0
         BCTR,EQ PCCON
         LODA,R0 CHSAV
         COMI,R0 A' '
         RETC,EQ
         STRA,R0 *SWP
         LODA,R0 SLEN
         ADDI,R0 1
         STRA,R0 SLEN
         LODA,R0 SWP+1
         ADDI,R0 1
         STRA,R0 SWP+1
         RETC,GT
         RETC,LT
         LODA,R0 SWP
         ADDI,R0 1
         STRA,R0 SWP
         RETC,UN
PCCON    LODA,R0 CHSAV
         COMI,R0 CR
         BCTR,EQ PCCR
         LODA,R0 COL
         ADDI,R0 1
         BCTR,UN PCPUT
PCCR     LODI,R0 0
PCPUT    STRA,R0 COL
         LODA,R0 CHSAV
         BCTA,UN COUT
*
CRLF     LODI,R0 CR
         BSTA,UN PUTC
         LODI,R0 LF
         BSTA,UN COUT
         RETC,UN
*
*
*----------------------------------------------------------------------
*  Record moves
*----------------------------------------------------------------------
CLRA     LODI,R1 11
         LODI,R0 0
CALOOP   STRA,R0 ASIGN,R1,-
         BRNR,R1 CALOOP
         RETC,UN
*
ATOB     LODI,R1 11
ABLOOP   LODA,R0 ASIGN,R1,-
         STRA,R0 BSIGN,R1
         BRNR,R1 ABLOOP
         RETC,UN
*
BTOA     LODI,R1 11
BALOOP   LODA,R0 BSIGN,R1,-
         STRA,R0 ASIGN,R1
         BRNR,R1 BALOOP
         RETC,UN
*
SWAPAB   LODI,R1 11
SWLOOP   SUBI,R1 1
         LODA,R0 ASIGN,R1
         STRZ    R2
         LODA,R0 BSIGN,R1
         STRA,R0 ASIGN,R1
         LODZ    R2
         STRA,R0 BSIGN,R1
         COMI,R1 0
         BCFR,EQ SWLOOP
         RETC,UN
*
*  A digits : one place right (divide by 10)
SHRA     LODI,R1 9
SRALP    SUBI,R1 1
         LODA,R0 AD-1,R1
         STRA,R0 AD,R1
         COMI,R1 1
         BCFR,EQ SRALP
         LODI,R0 0
         STRA,R0 AD
         RETC,UN
*
SHRB     LODI,R1 9
SRBLP    SUBI,R1 1
         LODA,R0 BD-1,R1
         STRA,R0 BD,R1
         COMI,R1 1
         BCFR,EQ SRBLP
         LODI,R0 0
         STRA,R0 BD
         RETC,UN
*
*  A digits : one place left (multiply by 10)
SHLA     LODI,R1 0
SLALP    LODA,R0 AD+1,R1
         STRA,R0 AD,R1
         ADDI,R1 1
         COMI,R1 8
         BCFR,EQ SLALP
         LODI,R0 0
         STRA,R0 AD+8
         RETC,UN
*
*----------------------------------------------------------------------
*  NORM : normalise A, round to 6 digits, check the exponent
*----------------------------------------------------------------------
NORM     LODA,R0 AD
         COMI,R0 0
         BCTR,EQ NOZERO
         BSTA,UN SHRA
         BSTA,UN INCEXP
         BCTR,UN ROUND
NOZERO   LODI,R1 9                 is the mantissa null ?
NZLOOP   LODA,R0 AD,R1,-
         COMI,R0 0
         BCFR,EQ NOLEFT
         BRNR,R1 NZLOOP
         BCTA,UN CLRA              A = 0
NOLEFT   LODA,R0 AD+1
         COMI,R0 0
         BCFR,EQ ROUND
         BSTA,UN SHLA
         LODA,R0 AEXP
         SUBI,R0 1
         STRA,R0 AEXP
         BCTR,UN NOLEFT
*
ROUND    LODA,R0 AD+7
         COMI,R0 5
         BCTR,LT CHKEXP
         LODI,R1 6                 add 1 to the last digit
RNDLP    LODA,R0 AD,R1
         ADDI,R0 1
         COMI,R0 10
         BCTR,LT RNDPUT
         LODI,R0 0
         STRA,R0 AD,R1
         SUBI,R1 1                 D0 is 0, the carry stops there
         BCTR,UN RNDLP
RNDPUT   STRA,R0 AD,R1
         LODA,R0 AD
         COMI,R0 0
         BCTR,EQ CHKEXP
         BSTA,UN SHRA              9.99999 -> 10.0000
         BSTA,UN INCEXP
CHKEXP   LODI,R0 0
         STRA,R0 AD+7
         STRA,R0 AD+8
*        0..127 : good, 128..191 : overflow, 192..255 : underflow
         LODA,R0 AEXP
         COMI,R0 128
         RETC,LT
         COMI,R0 192
         BCFA,LT CLRA              underflow gives 0
         LODI,R0 1
         STRA,R0 ERRFL
         BCTA,UN CLRA
*
INCEXP   LODA,R0 AEXP
         ADDI,R0 1
         STRA,R0 AEXP
         RETC,UN
*
*----------------------------------------------------------------------
*  FADD : A = A + B
*----------------------------------------------------------------------
FADD     LODA,R0 BD+1
         COMI,R0 0
         RETC,EQ                   B = 0
         LODA,R0 AD+1
         COMI,R0 0
         BCTA,EQ BTOA              A = 0
*        put the biggest magnitude in A
         LODA,R0 AEXP
         COMA,R0 BEXP
         BCTR,GT ALIGN
         BCTR,LT DOSWAP
         LODI,R1 1
CMPLP    LODA,R0 AD,R1
         COMA,R0 BD,R1
         BCTR,GT ALIGN
         BCTR,LT DOSWAP
         ADDI,R1 1
         COMI,R1 7
         BCFR,EQ CMPLP
         BCTR,UN ALIGN
DOSWAP   BSTA,UN SWAPAB
ALIGN    LODI,R0 0
         STRA,R0 STICKY            a non zero digit was lost
         LODA,R0 AEXP
         SUBA,R0 BEXP
         COMI,R0 9
         RETC,GT                   B is too small to matter
         RETC,EQ
         STRA,R0 COUNT
ALLOOP   LODA,R0 COUNT
         COMI,R0 0
         BCTR,EQ ALDONE
         SUBI,R0 1
         STRA,R0 COUNT
         LODA,R0 BD+8              digit about to be lost
         COMI,R0 0
         BCTR,EQ ALSHFT
         LODI,R0 1
         STRA,R0 STICKY
ALSHFT   BSTA,UN SHRB
         BCTR,UN ALLOOP
ALDONE   LODI,R1 9                 digit index, from D8 to D0
         LODI,R2 0                 carry or borrow
         LODA,R0 ASIGN
         COMA,R0 BSIGN
         BCFR,EQ DOSUB
ADDLP    SUBI,R1 1
         LODA,R0 AD,R1
         ADDA,R0 BD,R1
         ADDZ    R2
         LODI,R2 0
         COMI,R0 10
         BCTR,LT ADDPUT
         SUBI,R0 10
         LODI,R2 1
ADDPUT   STRA,R0 AD,R1
         COMI,R1 0
         BCFR,EQ ADDLP
         BCTA,UN NORM
DOSUB    LODA,R2 STICKY            then the true value is lower
SUBLP    SUBI,R1 1
         LODA,R0 AD,R1
         SUBZ    R2
         SUBA,R0 BD,R1
         LODI,R2 0
         COMI,R0 10
         BCTR,LT SUBPUT
         ADDI,R0 10                the result was negative
         LODI,R2 1
SUBPUT   STRA,R0 AD,R1
         COMI,R1 0
         BCFR,EQ SUBLP
         BCTA,UN NORM
*
*----------------------------------------------------------------------
*  FMUL : A = A * B
*----------------------------------------------------------------------
FMUL     LODA,R0 AD+1
         COMI,R0 0
         BCTA,EQ CLRA
         LODA,R0 BD+1
         COMI,R0 0
         BCTA,EQ CLRA
         LODA,R0 ASIGN
         EORA,R0 BSIGN
         STRA,R0 ASIGN
         LODA,R0 AEXP
         ADDA,R0 BEXP
         SUBI,R0 64
         STRA,R0 AEXP
         LODI,R1 14
         LODI,R0 0
MCLR     STRA,R0 PD,R1,-
         BRNR,R1 MCLR
         LODI,R3 6                 multiplier digit, from D6 to D1
MDIGIT   LODI,R1 13                product = product / 10
MSHIFT   SUBI,R1 1
         LODA,R0 PD-1,R1
         STRA,R0 PD,R1
         COMI,R1 1
         BCFR,EQ MSHIFT
         LODI,R0 0
         STRA,R0 PD
         LODA,R0 BD,R3
         STRA,R0 COUNT
MREP     LODA,R0 COUNT             add A, COUNT times
         COMI,R0 0
         BCTR,EQ MNEXT
         SUBI,R0 1
         STRA,R0 COUNT
         LODI,R1 7
         LODI,R2 0
MADD     SUBI,R1 1
         LODA,R0 PD,R1
         ADDA,R0 AD,R1
         ADDZ    R2
         LODI,R2 0
         COMI,R0 10
         BCTR,LT MPUT
         SUBI,R0 10
         LODI,R2 1
MPUT     STRA,R0 PD,R1
         COMI,R1 1
         BCFR,EQ MADD
         LODA,R0 PD
         ADDZ    R2
         STRA,R0 PD
         BCTR,UN MREP
MNEXT    BDRA,R3 MDIGIT
PTOA     LODI,R1 9
PALP     LODA,R0 PD,R1,-
         STRA,R0 AD,R1
         BRNR,R1 PALP
         BCTA,UN NORM
*
*----------------------------------------------------------------------
*  FDIV : A = A / B     (A holds the remainder, PD the quotient)
*----------------------------------------------------------------------
FDIV     LODA,R0 BD+1
         COMI,R0 0
         BCFR,EQ DVOK
         LODI,R0 1                 division by zero
         STRA,R0 ERRFL
         BCTA,UN CLRA
DVOK     LODA,R0 AD+1
         COMI,R0 0
         RETC,EQ                   0 / x = 0
         LODA,R0 ASIGN
         EORA,R0 BSIGN
         STRA,R0 ASIGN
         LODA,R0 AEXP
         SUBA,R0 BEXP
         ADDI,R0 64
         STRA,R0 AEXP
         LODI,R0 0
         STRA,R0 PD
         LODI,R3 1                 quotient digit, from 1 to 8
DVDIG    LODI,R0 0
         STRA,R0 COUNT
DVCMP    LODI,R1 0                 remainder >= B ?
DVCLP    LODA,R0 AD,R1
         COMA,R0 BD,R1
         BCTR,GT DVSUB
         BCTR,LT DVSTOP
         ADDI,R1 1
         COMI,R1 7
         BCFR,EQ DVCLP
DVSUB    LODI,R1 7                 remainder = remainder - B
         LODI,R2 0
DVSLP    SUBI,R1 1
         LODA,R0 AD,R1
         SUBZ    R2
         SUBA,R0 BD,R1
         LODI,R2 0
         COMI,R0 10
         BCTR,LT DVSPUT
         ADDI,R0 10
         LODI,R2 1
DVSPUT   STRA,R0 AD,R1
         COMI,R1 0
         BCFR,EQ DVSLP
         LODA,R0 COUNT
         ADDI,R0 1
         STRA,R0 COUNT
         BCTR,UN DVCMP
DVSTOP   LODA,R0 COUNT
         STRA,R0 PD,R3
         BSTA,UN SHLA
         ADDI,R3 1
         COMI,R3 9
         BCFA,EQ DVDIG
         BCTA,UN PTOA
*
*----------------------------------------------------------------------
*  PACK : A -> PNUM          UNPACK : PNUM -> A
*----------------------------------------------------------------------
PACK     LODA,R0 AEXP
         IORA,R0 ASIGN
         STRA,R0 PNUM
         LODI,R1 1                 digit index
         LODI,R2 1                 byte index
PKDIG    LODA,R0 AD,R1
         RRL,R0
         RRL,R0
         RRL,R0
         RRL,R0
         STRZ    R3
         ADDI,R1 1
         LODA,R0 AD,R1
         IORZ    R3
         STRA,R0 PNUM-1,R2,+
         ADDI,R1 1
         COMI,R1 7
         BCFR,EQ PKDIG
         RETC,UN
*
UNPACK   BSTA,UN CLRA
         LODA,R0 PNUM
         ANDI,R0 H'80'
         STRA,R0 ASIGN
         LODA,R0 PNUM
         ANDI,R0 H'7F'
         STRA,R0 AEXP
         LODI,R1 1                 digit index
         LODI,R2 1                 byte index
UPDIG    LODA,R0 PNUM,R2
         ANDI,R0 H'F0'
         RRR,R0
         RRR,R0
         RRR,R0
         RRR,R0
         STRA,R0 AD,R1
         ADDI,R1 1
         LODA,R0 PNUM,R2
         ANDI,R0 H'0F'
         STRA,R0 AD,R1
         ADDI,R1 1
         ADDI,R2 1
         COMI,R2 4
         BCFR,EQ UPDIG
         RETC,UN
*
*----------------------------------------------------------------------
*  PRNUM : print A
*     0.1 <= |A| < 1E6 : plain, else d.dddddE+nn
*----------------------------------------------------------------------
PRNUM    LODA,R0 AD+1
         COMI,R0 0
         BCFR,EQ PRNZ
         LODI,R0 A' '
         BSTA,UN PUTC
         LODI,R0 A'0'
         BCTA,UN PUTC
PRNZ     LODA,R0 ASIGN
         COMI,R0 0
         BCTR,EQ PRBLANK
         LODI,R0 A'-'
         BSTA,UN PUTC
         BCTR,UN PRPOS
PRBLANK  LODI,R0 A' '
         BSTA,UN PUTC
PRPOS    LODI,R2 6                 R2 = last non zero digit
PRLAST   LODA,R0 AD,R2
         COMI,R0 0
         BCFR,EQ PRSEL
         SUBI,R2 1
         BCTR,UN PRLAST
PRSEL    LODA,R0 AEXP
         COMI,R0 63
         BCTA,LT PRSCI
         COMI,R0 69
         BCTA,GT PRSCI
         COMI,R0 63
         BCFR,EQ PRINT
         LODI,R0 A'0'              0.ddd
         BSTA,UN PUTC
         LODI,R0 A'.'
         BSTA,UN PUTC
         LODI,R1 1
         STRA,R2 PRTMP
PRFRAC   BSTA,UN PRDIG
         ADDI,R1 1
         COMA,R1 PRTMP
         BCFR,GT PRFRAC
         RETC,UN
PRINT    SUBI,R0 63                R3 = number of integer digits
         STRZ    R3
         LODI,R1 1
PRILP    BSTA,UN PRDIG
         ADDI,R1 1
         SUBI,R3 1
         BRNR,R3 PRILP
         STRA,R2 PRTMP             something after the point ?
         COMA,R1 PRTMP
         RETC,GT
         LODI,R0 A'.'
         BSTA,UN PUTC
PRDEC    BSTA,UN PRDIG
         ADDI,R1 1
         COMA,R1 PRTMP
         BCFR,GT PRDEC
         RETC,UN
*
PRSCI    LODI,R1 1
         BSTA,UN PRDIG
         COMI,R2 1
         BCTR,EQ PRE
         STRA,R2 PRTMP
         LODI,R0 A'.'
         BSTA,UN PUTC
         LODI,R1 2
PRSLP    BSTA,UN PRDIG
         ADDI,R1 1
         COMA,R1 PRTMP
         BCFR,GT PRSLP
PRE      LODI,R0 A'E'
         BSTA,UN PUTC
         LODA,R0 AEXP
         COMI,R0 64
         BCTR,LT PRENEG
         SUBI,R0 64
         STRA,R0 PRTMP
         LODI,R0 A'+'
         BCTR,UN PRESGN
PRENEG   LODI,R0 64
         SUBA,R0 AEXP
         STRA,R0 PRTMP
         LODI,R0 A'-'
PRESGN   BSTA,UN PUTC
         LODA,R0 PRTMP             two digits
         LODI,R3 A'0'
PRTENS   COMI,R0 10
         BCTR,LT PRUNIT
         SUBI,R0 10
         ADDI,R3 1
         BCTR,UN PRTENS
PRUNIT   STRA,R0 PRTMP
         LODZ    R3
         BSTA,UN PUTC
         LODA,R0 PRTMP
         ADDI,R0 A'0'
         BCTA,UN PUTC
*
*  print the digit of index R1
PRDIG    LODA,R0 AD,R1
         ADDI,R0 A'0'
         BCTA,UN PUTC
*
*----------------------------------------------------------------------
*  Variables of the runtime
*----------------------------------------------------------------------
ASIGN    RES     1
AEXP     RES     1
AD       RES     9
BSIGN    RES     1
BEXP     RES     1
BD       RES     9
PD       RES     14
PNUM     RES     4
ERRFL    RES     1
COUNT    RES     1
STICKY   RES     1
PRTMP    RES     1
COL      RES     1
CHSAV    RES     1
MSGX     RES     1
SLEN     RES     1
P        RES     2
IA       RES     2
IB       RES     2
OLD      RES     1
OVF      RES     1
WRAP     RES     1                 not 0 : integers wrap around
SIGN     RES     1
NDIG     RES     1
MCNT     RES     1
MA       RES     2
MB       RES     2
LINENO   RES     2
GSP      RES     1
GSTK     RES     64
*
PSRC     RES     2
PDST     RES     2
PEND     RES     2
SLEN2    RES     1
ADESC    RES     7
FCODE    RES     1
KEEP     RES     1
CNT      RES     1
TOSTR    RES     1
SWP      RES     2
*<CORE
*>INPUT
*----------------------------------------------------------------------
*  INPUT : values are separated by commas, "? " asks for a new line.
*  The last string of a statement takes the rest of the line.
*----------------------------------------------------------------------
AINB     ACON    INBUF
INPBEG   LODI,R0 0                 nothing typed yet
         STRA,R0 IHAVE
         RETC,UN
*
*  read a line if needed, R3 = position of the next value
INPFLD   LODA,R0 IHAVE
         COMI,R0 0
         BCFR,EQ INPF1
         LODI,R0 A'?'
         BSTA,UN PUTC
         LODI,R0 A' '
         BSTA,UN PUTC
         BSTA,UN GETLINE
         LODI,R0 0
         STRA,R0 IPOS
INPF1    LODA,R3 IPOS
INPF2    LODA,R0 *AINB,R3
         COMI,R0 A' '
         RETC,GT
         RETC,LT
         ADDI,R3 1
         BCTR,UN INPF2
*
*  R3 = end of a value : remember whether another one follows
INEXT    LODI,R1 0
         LODA,R0 *AINB,R3
         COMI,R0 A','
         BCFR,EQ INSET
         ADDI,R3 1
         STRA,R3 IPOS
         LODI,R1 1
INSET    STRA,R1 IHAVE
         RETC,UN
*
*  string to [PDST] ; R1 = 1 when other variables follow
INPSTR   STRA,R1 IMORE
         BSTA,UN INPFLD
         LODI,R2 0                 length
         LODA,R0 *AINB,R3
         COMI,R0 A'"'
         BCTR,EQ IQUOT
ISRAW    LODA,R0 *AINB,R3
         COMI,R0 0
         BCTA,EQ ISDONE
         COMI,R0 A','
         BCFR,EQ ISPUT
         LODA,R0 IMORE
         COMI,R0 1
         BCTA,EQ ISDONE
ISPUT    LODA,R0 *AINB,R3
         COMI,R2 SMAX              string full : the character is dropped
         BCTR,EQ ISFULL
         ADDI,R2 1
         STRA,R0 *PDST,R2
ISFULL   ADDI,R3 1
         BCTR,UN ISRAW
IQUOT    ADDI,R3 1
         LODA,R0 *AINB,R3
         COMI,R0 0
         BCTA,EQ ISDONE
         COMI,R0 A'"'
         BCTR,EQ IQEND
         COMI,R2 SMAX
         BCTR,EQ IQUOT
         ADDI,R2 1
         STRA,R0 *PDST,R2
         BCTR,UN IQUOT
IQEND    ADDI,R3 1                 drop what follows the quote
         LODA,R0 *AINB,R3
         COMI,R0 0
         BCTA,EQ ISDONE
         COMI,R0 A','
         BCFR,EQ IQEND
ISDONE   LODZ    R2
         STRA,R0 *PDST
         BCTA,UN INEXT
*
*  number to A ; R1 = 1 when other variables follow
INPNUM   STRA,R1 IMORE
INPN1    BSTA,UN INPFLD
         LODI,R0 INBUF/256         TP = INBUF + R3, INBUF is aligned
         STRA,R0 TP
         LODZ    R3
         ADDI,R0 INBUF-INBUF/256*256
         STRA,R0 TP+1
         BSTA,UN PARSE
         BSTA,UN PEEKC             what follows the number
         COMI,R0 0
         BCTR,EQ INPOK
         COMI,R0 A','
         BCFR,EQ INPBAD
INPOK    LODA,R0 ERRFL
         COMI,R0 0
         BCFR,EQ INPBAD
         LODA,R0 TP+1              position of the separator
         SUBI,R0 INBUF-INBUF/256*256
         STRZ    R3
         BCTA,UN INEXT
INPBAD   LODI,R0 0
         STRA,R0 ERRFL
         STRA,R0 IHAVE
         LODI,R2 MSGRE-MSGS
         BSTA,UN PRMSG
         BSTA,UN CRLF
         BCTR,UN INPN1
*
*  VAL : A = the number at the start of the string [PSRC], else 0
SVAL     LODA,R0 *PSRC
         STRA,R0 SLEN2
         COMI,R0 127
         BCFR,GT SVAL0
         LODI,R0 127
         STRA,R0 SLEN2
SVAL0    LODI,R1 0
SVALC    COMA,R1 SLEN2
         BCTR,EQ SVALE
         ADDI,R1 1
         LODA,R0 *PSRC,R1
         SUBI,R1 1
         STRA,R0 *AINB,R1
         ADDI,R1 1
         BCTR,UN SVALC
SVALE    LODI,R0 0
         STRA,R0 *AINB,R1
         LODI,R0 INBUF/256
         STRA,R0 TP
         LODI,R0 INBUF-INBUF/256*256
         STRA,R0 TP+1
         BSTA,UN PARSE
         LODA,R0 ERRFL
         COMI,R0 0
         RETC,EQ
         LODI,R0 0
         STRA,R0 ERRFL
         BCTA,UN CLRA
*
*  read a line into INBUF, zero terminated, with echo
GETLINE  LODI,R3 0
GLNEXT   BSTA,UN CHIN
         COMI,R0 CTRLC
         BCTA,EQ ERBRK
         COMI,R0 CR
         BCTR,EQ GLEND
         COMI,R0 8
         BCTR,EQ GLBACK
         COMI,R0 127
         BCTR,EQ GLBACK
         COMI,R0 32
         BCTR,LT GLNEXT            other control characters
         COMI,R3 127
         BCTR,EQ GLNEXT
         STRA,R0 *AINB,R3
         ADDI,R3 1
         BSTA,UN PUTC
         BCTR,UN GLNEXT
GLBACK   COMI,R3 0
         BCTR,EQ GLNEXT
         SUBI,R3 1
         LODI,R0 8
         BSTA,UN COUT
         LODI,R0 A' '
         BSTA,UN COUT
         LODI,R0 8
         BSTA,UN COUT
         BCTA,UN GLNEXT
GLEND    LODI,R0 0
         STRA,R0 *AINB,R3
         BCTA,UN CRLF
*
*
*----------------------------------------------------------------------
*  PARSE : text at POS -> A     [-]123[.456][E[+-]12]
*----------------------------------------------------------------------
PARSE    BSTA,UN CLRA
         LODI,R0 63
         STRA,R0 AEXP
         LODI,R0 0
         STRA,R0 NSIG
         STRA,R0 POINT
         STRA,R0 SEEN
         BSTA,UN PEEKC
         COMI,R0 A'-'
         BCFR,EQ PALOOP
         LODI,R0 H'80'
         STRA,R0 ASIGN
         BSTA,UN SKIPC
         BSTA,UN PEEKC
PALOOP   LODA,R0 *TP
         COMI,R0 A'.'
         BCTA,EQ PADOT
         COMI,R0 A'E'
         BCTA,EQ PAEXP
         SUBI,R0 A'0'
         COMI,R0 10
         BCFA,LT PAEND             not a digit
         STRZ    R2                R2 = digit
         LODI,R0 1
         STRA,R0 SEEN
         LODA,R0 NSIG
         COMI,R0 0
         BCFR,EQ PASIG
         COMI,R2 0
         BCFR,EQ PASIG
         LODA,R0 POINT             leading zero
         COMI,R0 0
         BCTR,EQ PANEXT
         LODA,R0 AEXP              0.000x : exponent goes down
         SUBI,R0 1
         STRA,R0 AEXP
         BCTR,UN PANEXT
PASIG    LODA,R0 POINT
         COMI,R0 0
         BCFR,EQ PASTOR
         LODA,R0 AEXP              integer digit : exponent goes up
         ADDI,R0 1
         STRA,R0 AEXP
PASTOR   LODA,R1 NSIG
         COMI,R1 8
         BCFR,LT PANEXT            more than 8 digits : dropped
         ADDI,R1 1
         STRA,R1 NSIG
         LODZ    R2
         STRA,R0 AD,R1
PANEXT   BSTA,UN SKIPC
         BCTA,UN PALOOP
*
PADOT    LODA,R0 POINT
         COMI,R0 0
         BCFA,EQ PAEND             second point
         LODI,R0 1
         STRA,R0 POINT
         BCTR,UN PANEXT
*
PAEXP    BSTA,UN SKIPC
         LODI,R0 0
         STRA,R0 ESIGN
         STRA,R0 EVAL
         LODA,R0 *TP
         COMI,R0 A'+'
         BCTR,EQ PAESGN
         COMI,R0 A'-'
         BCFR,EQ PAEDIG
         STRA,R0 ESIGN
PAESGN   BSTA,UN SKIPC
PAEDIG   LODA,R0 *TP
         SUBI,R0 A'0'
         COMI,R0 10
         BCFR,LT PAEAPP
         STRZ    R2
         LODA,R1 EVAL              EVAL = EVAL * 10 + digit
         COMI,R1 7                 7x would not fit : error
         BCTR,LT PAEMUL
         LODI,R1 7
PAEMUL   LODZ    R1
         ADDZ    R1                x2
         STRZ    R1
         ADDZ    R1                x4
         ADDA,R0 EVAL              x5
         STRZ    R1
         ADDZ    R1                x10
         ADDZ    R2
         STRA,R0 EVAL
         COMI,R0 65
         BCTR,LT PAENXT
         LODI,R0 1                 exponent too big
         STRA,R0 ERRFL
         LODI,R0 0
         STRA,R0 EVAL
PAENXT   BSTA,UN SKIPC
         BCTR,UN PAEDIG
PAEAPP   LODA,R2 EVAL
         LODA,R0 ESIGN
         COMI,R0 A'-'
         BCTR,EQ PAENEG
         LODA,R0 AEXP
         ADDZ    R2
         BCTR,UN PAEPUT
PAENEG   LODA,R0 AEXP
         SUBZ    R2
PAEPUT   STRA,R0 AEXP
*
PAEND    LODA,R0 SEEN
         COMI,R0 0
         BCFA,EQ NORM
         LODI,R0 1                 no digit at all
         STRA,R0 ERRFL
         BCTA,UN CLRA
*
*----------------------------------------------------------------------
*  16 bit pointers
*----------------------------------------------------------------------
SKIPC    EQU     $                 SKIPC : TP = TP + 1, R0 is kept
         STRA,R0 KEEP
         LODA,R0 TP+1
         ADDI,R0 1
         STRA,R0 TP+1
         BCFR,EQ SKEND
         LODA,R0 TP
         ADDI,R0 1
         STRA,R0 TP
SKEND    LODA,R0 KEEP
         RETC,UN
*
*  R0 = next non blank character at TP
PEEKC    LODA,R0 *TP
         COMI,R0 A' '
         BCFR,EQ PKEND
         BSTA,UN SKIPC
         BCTR,UN PEEKC
PKEND    COMI,R0 0                 set the condition code
         RETC,UN
TP       RES     2
IHAVE    RES     1
IPOS     RES     1
IMORE    RES     1
NSIG     RES     1
POINT    RES     1
SEEN     RES     1
ESIGN    RES     1
EVAL     RES     1
*<INPUT
*>MATH
*----------------------------------------------------------------------
*  Mathematics, in the second page
*----------------------------------------------------------------------
FSIN     EQU     H'98'             the codes from here are in MATHFN
FCOS     EQU     H'99'
FTAN     EQU     H'9A'
FATN     EQU     H'9B'
FLOG     EQU     H'9C'
FEXP     EQU     H'9D'
RECHK    RETC,UN
*
NUMPUSH  RETC,UN
*
FNABS    LODI,R0 0
         STRA,R0 *AASIGN
         BCTR,UN NUMPUSH
*
*  INT : the digits after the point are dropped (INT(-8.54) = -8)
FNINT    LODA,R0 *AAEXP
         COMI,R0 64
         BCTR,LT INTZERO           smaller than 1
         COMI,R0 68
         BCTR,GT NUMPUSH           no digit after the point
         SUBI,R0 62                first digit to drop
         STRZ    R1
INTCLR   LODI,R0 0
         STRA,R0 *AAD,R1
         ADDI,R1 1
         COMI,R1 9
         BCFR,EQ INTCLR
         BCTR,UN NUMPUSH
INTZERO  BSTA,UN CLRA
         BCTR,UN NUMPUSH
*
*  ROUND : nearest integer, a half goes away from zero
*  (add 0.5 with the sign of X, then drop the decimals)
FNROUND  LODA,R0 *AAEXP
         COMI,R0 68
         BCTA,GT NUMPUSH           already an integer
         BSTA,UN ATOB              B = X
         LODA,R0 *AASIGN           packed 0.5 with the sign of X
         IORI,R0 H'3F'
         STRA,R0 *APNUM
         LODI,R1 1
         LODI,R0 H'50'
         STRA,R0 *APNUM,R1
         LODI,R1 2
         LODI,R0 0
         STRA,R0 *APNUM,R1
         LODI,R1 3
         STRA,R0 *APNUM,R1
         BSTA,UN UNPACK
         BSTA,UN FADD
         BCTA,UN FNINT
*
*  SGN : -1, 0 or 1
FNSGN    LODA,R0 *AAD1
         COMI,R0 0
         BCTA,EQ NUMPUSH           A is zero
         LODA,R0 *AASIGN
         STRA,R0 SGNSAV
         BSTA,UN CLRA
         LODI,R0 1
         STRA,R0 *AAD1
         LODI,R0 64
         STRA,R0 *AAEXP
         LODA,R0 SGNSAV
         STRA,R0 *AASIGN
         BCTA,UN NUMPUSH
*
*  SQR : exact square root, one digit at a time.
*  The digits of X are taken two by two ; for each pair the odd
*  numbers 20*ROOT+1, 20*ROOT+3 ... are subtracted from the remainder,
*  the number of subtractions is the next digit of the root.
FNSQR    LODA,R0 *AAD1
         COMI,R0 0
         BCTA,EQ NUMPUSH           SQR(0) = 0
         LODA,R0 *AASIGN
         COMI,R0 0
         BCFA,EQ ERVAL             negative
         LODI,R1 14                clear the pairs
         LODI,R0 0
SQCLQ    STRA,R0 QD,R1,-
         BRNR,R1 SQCLQ
         LODI,R1 9                 clear remainder and root
         LODI,R0 0
SQCLR    STRA,R0 REMD,R1,-
         STRA,R0 ROOT,R1
         BRNR,R1 SQCLR
         LODA,R0 *AAEXP            odd exponent : first pair is D1 D2
         ANDI,R0 H'01'             even exponent : it is 0 D1
         EORI,R0 H'01'
         STRZ    R2                R2 = position of D1 in QD
         LODI,R3 1                 digit of X
SQDIGS   LODZ    R3
         STRZ    R1
         LODA,R0 *AAD,R1
         STRA,R0 DIGSAV
         LODZ    R2
         STRZ    R1
         LODA,R0 DIGSAV
         STRA,R0 QD,R1
         ADDI,R2 1
         ADDI,R3 1
         COMI,R3 7
         BCFR,EQ SQDIGS
         LODA,R0 *AAEXP            exponent of the root : half of it
         ADDI,R0 64
         ANDI,R0 H'FE'
         RRR,R0
         STRA,R0 SQEXP
         LODI,R0 0
         STRA,R0 SQPOS             position of the pair
*        REM = REM * 100 + pair
SQPAIR   LODI,R1 0
SQSHR    LODA,R0 REMD+2,R1
         STRA,R0 REMD,R1
         ADDI,R1 1
         COMI,R1 7
         BCFR,EQ SQSHR
         LODA,R1 SQPOS
         LODA,R0 QD,R1
         STRA,R0 REMD+7
         LODA,R0 QD+1,R1
         STRA,R0 REMD+8
*        T = 20 * ROOT + 1
         LODI,R1 9
         LODI,R2 0                 carry
SQDBL    SUBI,R1 1
         LODA,R0 ROOT,R1
         ADDA,R0 ROOT,R1
         ADDZ    R2
         LODI,R2 0
         COMI,R0 10
         BCTR,LT SQDBLP
         SUBI,R0 10
         LODI,R2 1
SQDBLP   STRA,R0 TD,R1
         COMI,R1 0
         BCFR,EQ SQDBL
         LODI,R1 0
SQSHT    LODA,R0 TD+1,R1
         STRA,R0 TD,R1
         ADDI,R1 1
         COMI,R1 8
         BCFR,EQ SQSHT
         LODI,R0 1
         STRA,R0 TD+8
         LODI,R3 0                 R3 = next digit of the root
SQCMP    LODI,R1 0                 REM >= T ?
SQCLP    LODA,R0 REMD,R1
         COMA,R0 TD,R1
         BCTR,GT SQSUB
         BCTA,LT SQSTOP
         ADDI,R1 1
         COMI,R1 9
         BCFR,EQ SQCLP
SQSUB    LODI,R1 9                 REM = REM - T
         LODI,R2 0                 borrow
SQSLP    SUBI,R1 1
         LODA,R0 REMD,R1
         SUBZ    R2
         SUBA,R0 TD,R1
         LODI,R2 0
         COMI,R0 10
         BCTR,LT SQSPUT
         ADDI,R0 10
         LODI,R2 1
SQSPUT   STRA,R0 REMD,R1
         COMI,R1 0
         BCFR,EQ SQSLP
         LODI,R1 8                 T = T + 2
         LODA,R0 TD,R1
         ADDI,R0 2
SQINC    COMI,R0 10
         BCTR,LT SQINCE
         SUBI,R0 10
         STRA,R0 TD,R1
         SUBI,R1 1
         LODA,R0 TD,R1
         ADDI,R0 1
         BCTR,UN SQINC
SQINCE   STRA,R0 TD,R1
         ADDI,R3 1
         BCTA,UN SQCMP
SQSTOP   LODI,R1 0                 ROOT = ROOT * 10 + digit
SQSHP    LODA,R0 ROOT+1,R1
         STRA,R0 ROOT,R1
         ADDI,R1 1
         COMI,R1 8
         BCFR,EQ SQSHP
         STRA,R3 ROOT+8
         LODA,R0 SQPOS
         ADDI,R0 2
         STRA,R0 SQPOS
         COMI,R0 14                7 digits : one more for the rounding
         BCFA,EQ SQPAIR
         BSTA,UN CLRA
         LODI,R2 1
SQRES    LODZ    R2
         STRZ    R1
         LODA,R0 ROOT+1,R1
         STRA,R0 *AAD,R1
         ADDI,R2 1
         COMI,R2 8
         BCFR,EQ SQRES
         LODA,R0 SQEXP
         STRA,R0 *AAEXP
         BSTA,UN NORM
         BCTA,UN NUMPUSH
*
*  RND(x) : 0 <= result < 1. A negative x first sets the seed.
*  SEED = SEED * H'010101' + H'276D3B' (modulo 2 power 24)
FNRND    LODA,R0 *AASIGN
         COMI,R0 0
         BCTR,EQ RNDNEXT
         BSTA,UN PACK
         LODI,R1 1
         LODA,R0 *APNUM,R1
         STRA,R0 SEED
         LODI,R1 2
         LODA,R0 *APNUM,R1
         STRA,R0 SEED+1
         LODI,R1 3
         LODA,R0 *APNUM,R1
         STRA,R0 SEED+2
RNDNEXT  LODA,R0 SEED              high byte += middle + low
         ADDA,R0 SEED+1
         ADDA,R0 SEED+2
         STRA,R0 SEED
         CPSL    H'01'
         PPSL    WC                additions with carry
         LODA,R0 SEED+1            middle += low
         ADDA,R0 SEED+2
         STRA,R0 SEED+1
         LODA,R0 SEED
         ADDI,R0 0
         STRA,R0 SEED
         CPSL    H'01'
         LODA,R0 SEED+2            add the constant
         ADDI,R0 H'3B'
         STRA,R0 SEED+2
         LODA,R0 SEED+1
         ADDI,R0 H'6D'
         STRA,R0 SEED+1
         LODA,R0 SEED
         ADDI,R0 H'27'
         STRA,R0 SEED
         CPSL    WC
*        6 decimal digits of SEED / 2 power 24
         LODA,R0 SEED
         STRA,R0 FRAC
         LODA,R0 SEED+1
         STRA,R0 FRAC+1
         LODA,R0 SEED+2
         STRA,R0 FRAC+2
         BSTA,UN CLRA
         LODI,R2 1                 digit index
RNDDIG   LODI,R0 0                 ACC = FRAC * 10, R1 = overflow
         STRA,R0 ACC
         STRA,R0 ACC+1
         STRA,R0 ACC+2
         LODI,R1 0
         LODI,R3 10
RNDADD   CPSL    H'01'
         PPSL    WC
         LODA,R0 ACC+2
         ADDA,R0 FRAC+2
         STRA,R0 ACC+2
         LODA,R0 ACC+1
         ADDA,R0 FRAC+1
         STRA,R0 ACC+1
         LODA,R0 ACC
         ADDA,R0 FRAC
         STRA,R0 ACC
         CPSL    WC
         TPSL    H'01'
         BCFR,EQ RNDNOC
         ADDI,R1 1
RNDNOC   BDRR,R3 RNDADD
         LODA,R0 ACC
         STRA,R0 FRAC
         LODA,R0 ACC+1
         STRA,R0 FRAC+1
         LODA,R0 ACC+2
         STRA,R0 FRAC+2
         STRA,R1 DIGSAV
         LODZ    R2
         STRZ    R1
         LODA,R0 DIGSAV
         STRA,R0 *AAD,R1
         ADDI,R2 1
         COMI,R2 7
         BCFA,EQ RNDDIG
         LODI,R0 63
         STRA,R0 *AAEXP
         BSTA,UN NORM
         BCTA,UN NUMPUSH
RPOW     LODI,R0 0
         STRA,R0 PCOUNT
         STRA,R0 PNEG
         LODI,R1 1
         LODA,R0 *ABD,R1
         COMI,R0 0
         BCTA,EQ PWGO              B = 0 : the result is 1
         LODA,R0 *ABEXP
         COMI,R0 64
         BCTA,LT POWF              smaller than 1
         COMI,R0 69
         BCTR,GT PWINT             no digit after the point
         SUBI,R0 62                first digit after the point
         STRZ    R1
PWSCAN   LODA,R0 *ABD,R1
         COMI,R0 0
         BCFA,EQ POWF              not an integer
         ADDI,R1 1
         COMI,R1 9
         BCFR,EQ PWSCAN
PWINT    LODA,R0 *ABEXP
         COMI,R0 66
         BCTA,GT ERMATH             more than 3 digits
         SUBI,R0 63                number of integer digits
         STRZ    R2
         LODI,R1 1
PWDIG    LODA,R0 PCOUNT            PCOUNT = PCOUNT * 10 + digit
         COMI,R0 25
         BCTA,GT ERMATH
         STRZ    R3
         ADDZ    R3                x2
         STRZ    R3
         ADDZ    R3                x4
         ADDA,R0 PCOUNT            x5
         STRZ    R3
         ADDZ    R3                x10
         ADDA,R0 *ABD,R1
         STRA,R0 PCOUNT
         ADDI,R1 1
         BDRR,R2 PWDIG
PWFRAC   COMI,R1 9                 no digit may follow
         BCTR,EQ PWSIGN
         LODA,R0 *ABD,R1
         COMI,R0 0
         BCFA,EQ ERVAL
         ADDI,R1 1
         BCTR,UN PWFRAC
PWSIGN   LODA,R0 *ABSIGN
         STRA,R0 PNEG
PWGO     BSTA,UN PACK              keep the base
         LODI,R1 4
PWKEEP   LODA,R0 *APNUM,R1,-
         STRA,R0 PBASE,R1
         BRNR,R1 PWKEEP
         BSTA,UN PWONE             A = 1
         BSTA,UN PWSAVE
PWLOOP   LODA,R0 PCOUNT
         COMI,R0 0
         BCTR,EQ PWDONE
         SUBI,R0 1
         STRA,R0 PCOUNT
         LODI,R1 4
PWB      LODA,R0 PBASE,R1,-
         STRA,R0 *APNUM,R1
         BRNR,R1 PWB
         BSTA,UN UNPACK
         BSTA,UN ATOB              B = base
         BSTA,UN PWLOAD            A = result
         BSTA,UN FMUL
         LODA,R0 *AERRFL
         COMI,R0 0
         BCFA,EQ ERMATH
         BSTA,UN PWSAVE
         BCTR,UN PWLOOP
PWDONE   LODA,R0 PNEG
         COMI,R0 0
         BCTR,EQ PWRES
         BSTA,UN PWLOAD            1 / result
         BSTA,UN ATOB
         BSTA,UN PWONE
         BSTA,UN FDIV
         BCTA,UN RECHK
PWRES    BSTA,UN PWLOAD
         BCTA,UN RECHK
*
PWONE    BSTA,UN CLRA
         LODI,R0 1
         STRA,R0 *AAD1
         LODI,R0 64
         STRA,R0 *AAEXP
         RETC,UN
PWSAVE   BSTA,UN PACK
         LODI,R1 4
PWSV     LODA,R0 *APNUM,R1,-
         STRA,R0 PRES,R1
         BRNR,R1 PWSV
         RETC,UN
PWLOAD   LODI,R1 4
PWLD     LODA,R0 PRES,R1,-
         STRA,R0 *APNUM,R1
         BRNR,R1 PWLD
         BCTA,UN UNPACK
*
WX       EQU     0
WY       EQU     18
WT       EQU     36
WS       EQU     54
WR       EQU     72
WU       EQU     90
WMA      EQU     108               used by WMUL and WDIV
WZ       EQU     126
*
*  register R2 = 0
WCLR     ADDI,R2 18
         LODI,R1 18
         LODI,R0 0
WCLRL    STRA,R0 WREG,R2,-
         BDRR,R1 WCLRL
         RETC,UN
*
*  R2 = R3
WCPY     ADDI,R2 18
         ADDI,R3 18
         LODI,R1 18
WCPYL    LODA,R0 WREG,R3,-
         STRA,R0 WREG,R2,-
         BDRR,R1 WCPYL
         RETC,UN
*
*  R2 = R2 + R3
WADD     ADDI,R2 18
         ADDI,R3 18
         LODI,R0 0
         STRA,R0 WCY
         LODI,R1 18
WADDL    LODA,R0 WREG,R2,-
         ADDA,R0 WREG,R3,-
         ADDA,R0 WCY
         COMI,R0 10
         BCFR,LT WADDC
         STRA,R0 WREG,R2
         LODI,R0 0
         STRA,R0 WCY
         BDRR,R1 WADDL
         RETC,UN
WADDC    SUBI,R0 10
         STRA,R0 WREG,R2
         LODI,R0 1
         STRA,R0 WCY
         BDRR,R1 WADDL
         RETC,UN
*
*  R2 = R2 - R3 (R2 >= R3)
WSUB     ADDI,R2 18
         ADDI,R3 18
         LODI,R0 0
         STRA,R0 WCY
         LODI,R1 18
WSUBL    LODA,R0 WREG,R2,-
         SUBA,R0 WREG,R3,-
         SUBA,R0 WCY
         COMI,R0 10                unsigned : a negative digit is big
         BCFR,LT WSUBB
         STRA,R0 WREG,R2
         LODI,R0 0
         STRA,R0 WCY
         BDRR,R1 WSUBL
         RETC,UN
WSUBB    ADDI,R0 10
         STRA,R0 WREG,R2
         LODI,R0 1
         STRA,R0 WCY
         BDRR,R1 WSUBL
         RETC,UN
*
*  compare R2 with R3 : condition GT, EQ or LT
WCMP     SUBI,R2 1
         SUBI,R3 1
         LODI,R1 18
WCMPL    LODA,R0 WREG,R2,+
         COMA,R0 WREG,R3,+
         RETC,GT
         RETC,LT
         BDRR,R1 WCMPL
         RETC,UN
*
*  condition EQ when R2 = 0
WTSTZ    SUBI,R2 1
         LODI,R1 18
WTSTL    LODA,R0 WREG,R2,+
         COMI,R0 0
         RETC,GT
         BDRR,R1 WTSTL
         RETC,UN
*
*  R2 = R3 shifted R0 places to the right (R2 may be R3)
WSHR     STRA,R0 WN
         ADDI,R2 18
         ADDI,R3 18
         SUBA,R3 WN
         LODI,R1 18
         SUBA,R1 WN
WSHRL    LODA,R0 WREG,R3,-
         STRA,R0 WREG,R2,-
         BDRR,R1 WSHRL
         LODA,R1 WN
         COMI,R1 0
         RETC,EQ
         LODI,R0 0
WSHRZ    STRA,R0 WREG,R2,-
         BDRR,R1 WSHRZ
         RETC,UN
*
*  R2 = R2 * 10
WSHL     SUBI,R2 1
         LODI,R1 17
         LODZ    R2
         STRZ    R3
         ADDI,R3 1
WSHLL    LODA,R0 WREG,R3,+
         STRA,R0 WREG,R2,+
         BDRR,R1 WSHLL
         LODI,R0 0
         STRA,R0 WREG,R2,+
         RETC,UN
*
*  R2 = R2 / R0, R0 from 1 to 25
WDIVI    STRA,R0 WN
         SUBI,R2 1
         LODI,R3 0                 remainder
         LODI,R1 18
WDIVIL   LODZ    R3                remainder * 10 + digit
         ADDZ    R0                x2
         STRZ    R3
         ADDZ    R0                x4
         ADDZ    R0                x8
         ADDZ    R3                x10
         ADDA,R0 WREG,R2,+
         STRZ    R3
         LODI,R0 0
         STRA,R0 WCY               quotient digit
WDIVIS   COMA,R3 WN
         BCTR,LT WDIVIP
         SUBA,R3 WN
         LODA,R0 WCY
         ADDI,R0 1
         STRA,R0 WCY
         BCTR,UN WDIVIS
WDIVIP   LODA,R0 WCY
         STRA,R0 WREG,R2
         BDRR,R1 WDIVIL
         RETC,UN
*
*  R2 = R2 * R3, R3 < 10
WMUL     STRA,R2 WDST
         STRA,R3 WMO
         LODZ    R2
         STRZ    R3
         LODI,R2 WMA
         BSTA,UN WCPY              multiplicand
         LODA,R2 WDST
         BSTA,UN WCLR
         LODI,R0 17                digit of the multiplier
         STRA,R0 WMI
WMULD    LODA,R2 WDST              product = product / 10
         LODZ    R2
         STRZ    R3
         LODI,R0 1
         BSTA,UN WSHR
         LODA,R1 WMO
         ADDA,R1 WMI
         LODA,R0 WREG,R1
         STRA,R0 WMC
WMULR    LODA,R0 WMC
         COMI,R0 0
         BCTR,EQ WMULN
         SUBI,R0 1
         STRA,R0 WMC
         LODA,R2 WDST
         LODI,R3 WMA
         BSTA,UN WADD
         BCTR,UN WMULR
WMULN    LODA,R0 WMI
         SUBI,R0 1
         STRA,R0 WMI
         COMI,R0 4                 the units digit is number 5
         BCFR,EQ WMULD
         RETC,UN
*
*  R2 = R2 / R3, the quotient must be less than 10
WDIV     STRA,R2 WDST
         STRA,R3 WMO
         LODI,R2 WMA               quotient
         BSTA,UN WCLR
         LODI,R0 5
         STRA,R0 WMI
WDIVD    LODI,R0 0
         STRA,R0 WMC
WDIVS    LODA,R2 WDST
         LODA,R3 WMO
         BSTA,UN WCMP
         BCTR,LT WDIVN
         LODA,R2 WDST
         LODA,R3 WMO
         BSTA,UN WSUB
         LODA,R0 WMC
         ADDI,R0 1
         STRA,R0 WMC
         BCTR,UN WDIVS
WDIVN    LODA,R1 WMI
         LODA,R0 WMC
         STRA,R0 WREG+WMA,R1
         LODA,R2 WDST
         BSTA,UN WSHL
         LODA,R0 WMI
         ADDI,R0 1
         STRA,R0 WMI
         COMI,R0 18
         BCFR,EQ WDIVD
         LODA,R2 WDST
         LODI,R3 WMA
         BCTA,UN WCPY
*
*  R2 = constant at offset R3 of LNTAB, ATTAB
WLDLN    ADDI,R2 18
         ADDI,R3 18
         LODI,R1 18
WLDLNL   LODA,R0 LNTAB,R3,-
         STRA,R0 WREG,R2,-
         BDRR,R1 WLDLNL
         RETC,UN
WLDAT    ADDI,R2 18
         ADDI,R3 18
         LODI,R1 18
WLDATL   LODA,R0 ATTAB,R3,-
         STRA,R0 WREG,R2,-
         BDRR,R1 WLDATL
         RETC,UN
*  R2 = 2 pi shifted, R3 = first digit taken in TPTAB
WLDTP    ADDI,R2 18
         ADDI,R3 18
         LODI,R1 18
WLDTPL   LODA,R0 TPTAB,R3,-
         STRA,R0 WREG,R2,-
         BDRR,R1 WLDTPL
         RETC,UN
*
*  R2 = |A|, A < 1E6
FTOW     STRA,R2 WDST
         BSTA,UN WCLR
         LODI,R2 68                R2 + k = place of the digit k
         SUBA,R2 *AAEXP
         LODI,R1 1
FTOWL    LODZ    R2
         ADDZ    R1
         COMI,R0 18                outside : too small
         BCFR,LT FTOWN
         ADDA,R0 WDST
         STRZ    R3
         LODA,R0 *AAD,R1
         STRA,R0 WREG,R3
FTOWN    ADDI,R1 1
         COMI,R1 7
         BCFR,EQ FTOWL
         RETC,UN
*
*  A = R2, rounded to 6 digits, positive
WTOF     STRA,R2 WDST
         BSTA,UN CLRA
         LODI,R2 0                 first non zero digit
WTOFS    LODZ    R2
         ADDA,R0 WDST
         STRZ    R1
         LODA,R0 WREG,R1
         COMI,R0 0
         BCFR,EQ WTOFF
         ADDI,R2 1
         COMI,R2 18
         BCFR,EQ WTOFS
         RETC,UN                   zero
WTOFF    LODI,R0 69
         SUBZ    R2
         STRA,R0 *AAEXP
         LODI,R1 1                 6 digits and one to round
WTOFC    LODZ    R2
         ADDZ    R1
         SUBI,R0 1
         COMI,R0 18
         BCFR,LT WTOFE
         ADDA,R0 WDST
         STRZ    R3
         LODA,R0 WREG,R3
         STRA,R0 *AAD,R1
WTOFE    ADDI,R1 1
         COMI,R1 8
         BCFR,EQ WTOFC
         BCTA,UN NORM
*
*  the argument is in A
MATHFN   LODI,R0 0
         STRA,R0 MRET
         STRA,R0 MPASS
         LODA,R0 *AASIGN
         STRA,R0 MNEG
         LODA,R0 *AFCODE
         COMI,R0 FEXP
         BCTA,EQ MEXP
         COMI,R0 FLOG
         BCTA,EQ MLOG
         COMI,R0 FCOS
         BCTR,EQ MCOS
*        SIN TAN ATN : x itself when it is very small
         LODA,R0 *AAD1
         COMI,R0 0
         BCTA,EQ NUMPUSH
         LODA,R0 *AAEXP
         COMI,R0 61
         BCTA,LT NUMPUSH
         LODA,R0 *AFCODE
         COMI,R0 FATN
         BCTA,EQ MATN
         BCTR,UN MTRIG
*
MCOS     LODA,R0 *AAD1
         COMI,R0 0
         BCTR,EQ MONE
         LODA,R0 *AAEXP
         COMI,R0 61
         BCFR,LT MTRIG
MONE     BSTA,UN PWONE
         BCTA,UN NUMPUSH
*
*  WX = |x| modulo 2 pi, then the quadrant
MTRIG    LODA,R0 *AAEXP
         COMI,R0 69                1000000 and more : no digit left
         BCTA,GT ERVAL
         LODI,R2 WX
         BSTA,UN FTOW
         LODI,R0 4                 2 pi * 10000, then * 1000 ...
         STRA,R0 MK
MRED     LODI,R2 WT
         LODA,R3 MK
         BSTA,UN WLDTP
MREDS    LODI,R2 WX
         LODI,R3 WT
         BSTA,UN WCMP
         BCTR,LT MREDN
         LODI,R2 WX
         LODI,R3 WT
         BSTA,UN WSUB
         BCTR,UN MREDS
MREDN    LODA,R0 MK
         SUBI,R0 1
         STRA,R0 MK
         COMI,R0 255
         BCFR,EQ MRED
         LODI,R2 WT                pi / 2
         LODI,R3 108
         BSTA,UN WLDAT
         LODI,R0 0
         STRA,R0 MQ
MQUAD    LODI,R2 WX
         LODI,R3 WT
         BSTA,UN WCMP
         BCTR,LT MQDONE
         LODI,R2 WX
         LODI,R3 WT
         BSTA,UN WSUB
         LODA,R0 MQ
         ADDI,R0 1
         STRA,R0 MQ
         BCTR,UN MQUAD
MQDONE   LODA,R0 *AFCODE           COS(x) = SIN(x + pi / 2)
         COMI,R0 FCOS
         BCFR,EQ MOCT
         LODA,R0 MQ
         ADDI,R0 1
         STRA,R0 MQ
         LODI,R0 0                 and COS(-x) = COS(x)
         STRA,R0 MNEG
MOCT     LODI,R0 0                 series used : 0 sine, 1 cosine
         STRA,R0 MSC
         LODA,R0 MQ                in the odd quadrants SIN <-> COS
         ANDI,R0 1
         STRA,R0 MSC
         LODI,R2 WT                above pi / 4 : use pi / 2 - x
         LODI,R3 0
         BSTA,UN WLDAT             pi / 4
         LODI,R2 WX
         LODI,R3 WT
         BSTA,UN WCMP
         BCFR,GT MSIGN
         LODI,R2 WT
         LODI,R3 108
         BSTA,UN WLDAT
         LODI,R2 WT
         LODI,R3 WX
         BSTA,UN WSUB
         LODI,R2 WX
         LODI,R3 WT
         BSTA,UN WCPY
         LODA,R0 MSC
         EORI,R0 1
         STRA,R0 MSC
MSIGN    LODI,R2 WR                WR = x
         LODI,R3 WX
         BSTA,UN WCPY
         LODI,R2 WU                WU = x * x
         LODI,R3 WX
         BSTA,UN WCPY
         LODI,R2 WU
         LODI,R3 WR
         BSTA,UN WMUL
*        sine, cosine : negative in the quadrants 2 and 3
*        tangent      : negative in the quadrants 1 and 3
         LODA,R1 MQ
         ANDI,R1 2
         LODA,R0 *AFCODE
         COMI,R0 FTAN
         BCFR,EQ MSNEG
         LODA,R1 MQ
         ANDI,R1 1
MSNEG    COMI,R1 0
         BCTR,EQ MSER
         LODA,R0 MNEG
         EORI,R0 H'80'
         STRA,R0 MNEG
*        WS = sum, WT = term of the series
MSER     LODA,R0 MSC
         COMI,R0 0
         BCTR,EQ MSSIN
         LODI,R2 WT                cosine : first term 1
         BSTA,UN WCLR
         LODI,R0 1
         STRA,R0 WREG+WT+5
         LODI,R0 1                 then / (1 * 2), / (3 * 4) ...
         BCTR,UN MSGO
MSSIN    LODI,R2 WT                sine : first term x
         LODI,R3 WR
         BSTA,UN WCPY
         LODI,R0 2                 then / (2 * 3), / (4 * 5) ...
MSGO     STRA,R0 MD
         LODI,R2 WS
         LODI,R3 WT
         BSTA,UN WCPY
         LODI,R0 0
         STRA,R0 MK                0 : subtract the next term
MSLOOP   LODI,R2 WT
         LODI,R3 WU
         BSTA,UN WMUL
         LODI,R2 WT
         LODA,R0 MD
         BSTA,UN WDIVI
         LODI,R2 WT
         LODA,R0 MD
         ADDI,R0 1
         BSTA,UN WDIVI
         LODI,R2 WT
         BSTA,UN WTSTZ
         BCTR,EQ MSEND
         LODI,R2 WS
         LODI,R3 WT
         LODA,R0 MK
         COMI,R0 0
         BCFR,EQ MSADD
         BSTA,UN WSUB
         BCTR,UN MSNEXT
MSADD    BSTA,UN WADD
MSNEXT   LODA,R0 MK
         EORI,R0 1
         STRA,R0 MK
         LODA,R0 MD
         ADDI,R0 2
         STRA,R0 MD
         BCTA,UN MSLOOP
MSEND    LODA,R0 *AFCODE
         COMI,R0 FTAN
         BCTR,EQ MTAN
         LODI,R2 WS
         BSTA,UN WTOF
         BCTA,UN MFIN
*        TAN : first the sine or cosine of the denominator
MTAN     LODA,R0 MPASS
         COMI,R0 0
         BCFR,EQ MTAN2
         LODI,R0 1
         STRA,R0 MPASS
         LODI,R2 WZ                keep the first one
         LODI,R3 WS
         BSTA,UN WCPY
         LODA,R0 MSC               and compute the other one
         EORI,R0 1
         STRA,R0 MSC
         BCTA,UN MSER
*        WZ = the series asked first, WS = the other one
MTAN2    LODI,R2 WS
         BSTA,UN WTOF
         BSTA,UN ATOB              B = divisor
         LODI,R2 WZ
         BSTA,UN WTOF
         BSTA,UN FDIV
         LODA,R0 *AERRFL
         COMI,R0 0
         BCFA,EQ ERMATH
         BCTR,UN MFIN
*
*        give A the sign MNEG, unless it is zero
MFIN     LODA,R0 *AAD1
         COMI,R0 0
         BCTA,EQ NUMPUSH
         LODA,R0 MNEG
         STRA,R0 *AASIGN
         BCTA,UN NUMPUSH
*
*  ATN : rotate (WX, WY) = (1, x) down to angle 0, sum the angles
MATN     LODI,R0 0
         STRA,R0 MINV
         STRA,R0 *AASIGN
         LODA,R0 *AAEXP
         COMI,R0 64
         BCTR,LT MATSM
         BSTA,UN ATOB              x >= 1 : use 1 / x
         BSTA,UN PWONE
         BSTA,UN FDIV
         LODI,R0 1
         STRA,R0 MINV
MATSM    LODI,R2 WY
         BSTA,UN FTOW
         LODI,R2 WX
         BSTA,UN WCLR
         LODI,R0 1
         STRA,R0 WREG+WX+5
         LODI,R2 WS                the angle
         BSTA,UN WCLR
         LODI,R0 0
         STRA,R0 MJ
MATJ     LODI,R2 WT                WT = X * 10^-j
         LODI,R3 WX
         LODA,R0 MJ
         BSTA,UN WSHR
         LODI,R2 WY
         LODI,R3 WT
         BSTA,UN WCMP
         BCTR,LT MATNX
         LODI,R2 WU                WU = Y * 10^-j
         LODI,R3 WY
         LODA,R0 MJ
         BSTA,UN WSHR
         LODI,R2 WY
         LODI,R3 WT
         BSTA,UN WSUB
         LODI,R2 WX
         LODI,R3 WU
         BSTA,UN WADD
         LODA,R0 MJ                angle = angle + atan(10^-j)
         STRZ    R1
         LODA,R0 MUL18,R1
         STRZ    R3
         LODI,R2 WT
         BSTA,UN WLDAT
         LODI,R2 WS
         LODI,R3 WT
         BSTA,UN WADD
         BCTA,UN MATJ
MATNX    LODA,R0 MJ
         ADDI,R0 1
         STRA,R0 MJ
         COMI,R0 6
         BCFA,EQ MATJ
         LODI,R2 WY                what is left is Y / X
         LODI,R3 WX
         BSTA,UN WDIV
         LODI,R2 WS
         LODI,R3 WY
         BSTA,UN WADD
         LODA,R0 MINV
         COMI,R0 0
         BCTR,EQ MATOUT
         LODI,R2 WT                pi / 2 - angle
         LODI,R3 108
         BSTA,UN WLDAT
         LODI,R2 WT
         LODI,R3 WS
         BSTA,UN WSUB
         LODI,R2 WS
         LODI,R3 WT
         BSTA,UN WCPY
MATOUT   LODI,R2 WS
         BSTA,UN WTOF
         BCTA,UN MFIN
*
*  LOG : x = m * 10^e. m is multiplied by (1 + 10^-j) up to 10
MLOG     LODA,R0 *AAD1
         COMI,R0 0
         BCTA,EQ ERVAL
         LODA,R0 *AASIGN
         COMI,R0 0
         BCFA,EQ ERVAL
         LODA,R0 *AAEXP
         STRA,R0 MQ                e + 64
         LODI,R0 64                A = m
         STRA,R0 *AAEXP
         LODI,R2 WY
         BSTA,UN FTOW
         LODI,R2 WS                ln m = 0 when m = 1
         BSTA,UN WCLR
         LODI,R2 WT
         BSTA,UN WCLR
         LODI,R0 1
         STRA,R0 WREG+WT+5
         LODI,R2 WY
         LODI,R3 WT
         BSTA,UN WCMP
         BCTA,EQ MLEXP
         LODI,R2 WS                WS = ln 10
         LODI,R3 108
         BSTA,UN WLDLN
         LODI,R2 WZ                WZ = 10
         BSTA,UN WCLR
         LODI,R0 1
         STRA,R0 WREG+WZ+4
         LODI,R0 0
         STRA,R0 MJ
MLJ      LODI,R2 WT                WT = y * (1 + 10^-j)
         LODI,R3 WY
         LODA,R0 MJ
         BSTA,UN WSHR
         LODI,R2 WT
         LODI,R3 WY
         BSTA,UN WADD
         LODI,R2 WT
         LODI,R3 WZ
         BSTA,UN WCMP
         BCTR,GT MLNX
         LODI,R2 WY
         LODI,R3 WT
         BSTA,UN WCPY
         LODA,R0 MJ
         STRZ    R1
         LODA,R0 MUL18,R1
         STRZ    R3
         LODI,R2 WT
         BSTA,UN WLDLN
         LODI,R2 WS
         LODI,R3 WT
         BSTA,UN WSUB
         BCTA,UN MLJ
MLNX     LODA,R0 MJ
         ADDI,R0 1
         STRA,R0 MJ
         COMI,R0 6
         BCFA,EQ MLJ
         LODI,R2 WZ                what is left : (10 - y) / 10
         LODI,R3 WY
         BSTA,UN WSUB
         LODI,R2 WZ
         LODI,R3 WZ
         LODI,R0 1
         BSTA,UN WSHR
         LODI,R2 WS
         LODI,R3 WZ
         BSTA,UN WSUB
*        add e * ln 10
MLEXP    LODI,R2 WT
         LODI,R3 108
         BSTA,UN WLDLN
         LODI,R2 WX                |e| * ln 10
         BSTA,UN WCLR
         LODI,R0 0
         STRA,R0 MNEG
         LODA,R0 MQ
         SUBI,R0 64
         STRA,R0 MK
         LODA,R0 MQ
         COMI,R0 64
         BCFR,LT MLEMUL
         LODI,R0 64
         SUBA,R0 MQ
         STRA,R0 MK
         LODI,R0 H'80'
         STRA,R0 MNEG
MLEMUL   LODA,R0 MK
         COMI,R0 0
         BCTR,EQ MLESUM
         SUBI,R0 1
         STRA,R0 MK
         LODI,R2 WX
         LODI,R3 WT
         BSTA,UN WADD
         BCTR,UN MLEMUL
MLESUM   LODA,R0 MNEG
         COMI,R0 0
         BCFR,EQ MLENEG
         LODI,R2 WS
         LODI,R3 WX
         BSTA,UN WADD
         BCTR,UN MLOUT
MLENEG   LODI,R2 WX                - (|e| * ln 10 - ln m)
         LODI,R3 WS
         BSTA,UN WSUB
         LODI,R2 WS
         LODI,R3 WX
         BSTA,UN WCPY
MLOUT    LODA,R0 MRET
         COMI,R0 1
         BCTR,EQ PWMUL
         LODI,R2 WS
         BSTA,UN WTOF
         BCTA,UN MFIN
*
*  ^ : WS = |LOG(A)|, with all its digits. WX = WS * |B|
PWMUL    LODI,R1 4
PWM2     LODA,R0 MPEXP,R1,-
         STRA,R0 *APNUM,R1
         BRNR,R1 PWM2
         BSTA,UN UNPACK            A = B
         LODA,R0 *AASIGN
         EORA,R0 MNEG
         STRA,R0 MNEG              sign of the product
         LODA,R0 *AAEXP
         STRA,R0 MK
         LODI,R2 WX
         BSTA,UN WCLR
PWMUP    LODA,R0 MK                WS = WS * 10^e
         COMI,R0 64
         BCFR,GT PWMDN
         SUBI,R0 1
         STRA,R0 MK
         LODA,R0 WREG+WS           no room left : too big anyway
         COMI,R0 0
         BCFA,EQ MEBIG
         LODI,R2 WS
         BSTA,UN WSHL
         BCTR,UN PWMUP
PWMDN    LODA,R0 MK
         COMI,R0 64
         BCFR,LT PWMGO
         ADDI,R0 1
         STRA,R0 MK
         LODI,R2 WS
         LODI,R3 WS
         LODI,R0 1
         BSTA,UN WSHR
         BCTR,UN PWMDN
PWMGO    LODI,R0 1                 the 6 digits of B
         STRA,R0 MJ
PWMDIG   LODA,R1 MJ
         LODA,R0 *AAD,R1
         STRA,R0 MK
PWMADD   LODA,R0 MK
         COMI,R0 0
         BCTR,EQ PWMNX
         SUBI,R0 1
         STRA,R0 MK
         LODI,R2 WX
         LODI,R3 WS
         BSTA,UN WADD
         BCTR,UN PWMADD
PWMNX    LODI,R2 WS
         LODI,R3 WS
         LODI,R0 1
         BSTA,UN WSHR
         LODA,R0 MJ
         ADDI,R0 1
         STRA,R0 MJ
         COMI,R0 7
         BCFR,EQ PWMDIG
         LODI,R0 2
         STRA,R0 MRET
         LODA,R0 WREG+WX           1000 and more
         IORA,R0 WREG+WX+1
         IORA,R0 WREG+WX+2
         BCFA,EQ MEBIG
         BCTR,UN MEXPW
*
*  EXP : |x| = k * ln 10 + r
MEXP     LODA,R0 *AAD1
         COMI,R0 0
         BCTA,EQ MEONE
         LODA,R0 *AAEXP
         COMI,R0 66
         BCTA,GT MEBIG             1000 and more
         LODI,R2 WX
         BSTA,UN FTOW
MEXPW    LODI,R2 WT                100 * ln 10
         LODI,R3 108
         BSTA,UN WLDLN
         LODI,R2 WT
         BSTA,UN WSHL
         LODI,R2 WT
         BSTA,UN WSHL
         LODI,R0 0
         STRA,R0 MK                k
         STRA,R0 MJ                0, 1, 2 : hundreds, tens, units
MEKS     LODI,R2 WX
         LODI,R3 WT
         BSTA,UN WCMP
         BCTR,LT MEKN
         LODI,R2 WX
         LODI,R3 WT
         BSTA,UN WSUB
         LODA,R0 MJ
         STRZ    R1
         LODA,R0 MPOW10,R1
         ADDA,R0 MK
         STRA,R0 MK
         COMI,R0 150
         BCTA,GT MEBIG
         BCTR,UN MEKS
MEKN     LODI,R2 WT
         LODI,R3 WT
         LODI,R0 1
         BSTA,UN WSHR
         LODA,R0 MJ
         ADDI,R0 1
         STRA,R0 MJ
         COMI,R0 3
         BCFR,EQ MEKS
         LODA,R0 MNEG              e^-x = 10^-(k+1) * e^(ln 10 - r)
         COMI,R0 0
         BCTR,EQ MEDIG
         LODI,R2 WX
         BSTA,UN WTSTZ
         BCTR,EQ MEDIG
         LODA,R0 MK
         ADDI,R0 1
         STRA,R0 MK
         LODI,R2 WT
         LODI,R3 108
         BSTA,UN WLDLN
         LODI,R2 WT
         LODI,R3 WX
         BSTA,UN WSUB
         LODI,R2 WX
         LODI,R3 WT
         BSTA,UN WCPY
*        r = sum of nj * ln(1 + 10^-j) + rest
MEDIG    LODI,R0 0
         STRA,R0 MJ
MEDJ     LODA,R1 MJ
         LODI,R0 0
         STRA,R0 MNJ,R1
         LODA,R0 MUL18,R1
         STRZ    R3
         LODI,R2 WT
         BSTA,UN WLDLN
MEDS     LODI,R2 WX
         LODI,R3 WT
         BSTA,UN WCMP
         BCTR,LT MEDN
         LODI,R2 WX
         LODI,R3 WT
         BSTA,UN WSUB
         LODA,R1 MJ
         LODA,R0 MNJ,R1
         ADDI,R0 1
         STRA,R0 MNJ,R1
         BCTR,UN MEDS
MEDN     LODA,R0 MJ
         ADDI,R0 1
         STRA,R0 MJ
         COMI,R0 6
         BCFR,EQ MEDJ
         LODI,R0 1                 y = 1 + rest
         ADDA,R0 WREG+WX+5
         STRA,R0 WREG+WX+5
         LODI,R0 0
         STRA,R0 MJ
MEMJ     LODA,R1 MJ                then y = y * (1 + 10^-j), nj times
         LODA,R0 MNJ,R1
         COMI,R0 0
         BCTR,EQ MEMN
         SUBI,R0 1
         STRA,R0 MNJ,R1
         LODI,R2 WT
         LODI,R3 WX
         LODA,R0 MJ
         BSTA,UN WSHR
         LODI,R2 WX
         LODI,R3 WT
         BSTA,UN WADD
         BCTR,UN MEMJ
MEMN     LODA,R0 MJ
         ADDI,R0 1
         STRA,R0 MJ
         COMI,R0 6
         BCFR,EQ MEMJ
         LODI,R2 WX
         BSTA,UN WTOF
*        add k to the exponent, or subtract it
         LODA,R0 MNEG
         COMI,R0 0
         BCTR,EQ MEPOS
         LODA,R0 *AAEXP
         COMA,R0 MK
         BCTA,LT MEZERO
         SUBA,R0 MK
         STRA,R0 *AAEXP
         BCTR,UN MEOUT
MEPOS    LODA,R0 MK
         COMI,R0 64
         BCTA,GT ERMATH
         ADDA,R0 *AAEXP
         COMI,R0 127
         BCTA,GT ERMATH
         STRA,R0 *AAEXP
         BCTR,UN MEOUT
MEBIG    LODA,R0 MNEG
         COMI,R0 0
         BCTA,EQ ERMATH
MEZERO   BSTA,UN CLRA
         BCTR,UN MEOUT
MEONE    BSTA,UN PWONE
MEOUT    LODA,R0 MRET
         COMI,R0 2
         BCTA,EQ RECHK             end of ^
         BCTA,UN NUMPUSH
*
*  A ^ B with B not an integer : EXP(B * LOG(A)), A must be positive
POWF     LODA,R0 *AAD1
         COMI,R0 0
         BCFR,EQ POWF1
         LODA,R0 *ABSIGN           0 ^ B = 0 for B > 0
         COMI,R0 0
         BCTA,EQ RECHK
         BCTA,UN ERVAL
POWF1    LODA,R0 *AASIGN
         COMI,R0 0
         BCFA,EQ ERVAL
         BSTA,UN PACK              keep A
         LODI,R1 4
POWF2    LODA,R0 *APNUM,R1,-
         STRA,R0 PBASE,R1
         BRNR,R1 POWF2
         BSTA,UN BTOA
         BSTA,UN PACK              keep B
         LODI,R1 4
POWF3    LODA,R0 *APNUM,R1,-
         STRA,R0 MPEXP,R1
         BRNR,R1 POWF3
         LODI,R1 4
POWF4    LODA,R0 PBASE,R1,-
         STRA,R0 *APNUM,R1
         BRNR,R1 POWF4
         BSTA,UN UNPACK
         LODI,R0 1
         STRA,R0 MRET
         BCTA,UN MLOG
*
MUL18    DATA    0,18,36,54,72,90
MPOW10   DATA    100,10,1
*
*  ln(1 + 10^-0)
LNTAB    DATA    0,0,0,0,0,0,6,9,3,1,4,7,1,8,0,5,6,0
*  ln(1 + 10^-1)
         DATA    0,0,0,0,0,0,0,9,5,3,1,0,1,7,9,8,0,4
*  ln(1 + 10^-2)
         DATA    0,0,0,0,0,0,0,0,9,9,5,0,3,3,0,8,5,3
*  ln(1 + 10^-3)
         DATA    0,0,0,0,0,0,0,0,0,9,9,9,5,0,0,3,3,3
*  ln(1 + 10^-4)
         DATA    0,0,0,0,0,0,0,0,0,0,9,9,9,9,5,0,0,0
*  ln(1 + 10^-5)
         DATA    0,0,0,0,0,0,0,0,0,0,0,9,9,9,9,9,5,0
*  ln 10
         DATA    0,0,0,0,0,2,3,0,2,5,8,5,0,9,2,9,9,4
*  atan(10^-0)
ATTAB    DATA    0,0,0,0,0,0,7,8,5,3,9,8,1,6,3,3,9,7
*  atan(10^-1)
         DATA    0,0,0,0,0,0,0,9,9,6,6,8,6,5,2,4,9,1
*  atan(10^-2)
         DATA    0,0,0,0,0,0,0,0,9,9,9,9,6,6,6,6,8,7
*  atan(10^-3)
         DATA    0,0,0,0,0,0,0,0,0,9,9,9,9,9,9,6,6,7
*  atan(10^-4)
         DATA    0,0,0,0,0,0,0,0,0,1,0,0,0,0,0,0,0,0
*  atan(10^-5)
         DATA    0,0,0,0,0,0,0,0,0,0,1,0,0,0,0,0,0,0
*  pi / 2
         DATA    0,0,0,0,0,1,5,7,0,7,9,6,3,2,6,7,9,5
*  2 pi : 5 zeros, then 17 digits, read from any of the first places
TPTAB    DATA    0,0,0,0,0,6,2,8,3,1,8
         DATA    5,3,0,7,1,7,9,5,8,6,5
*
AERRFL    ACON    ERRFL
AFCODE   ACON    FCODE
AASIGN   ACON    ASIGN
AAEXP    ACON    AEXP
AAD      ACON    AD
AAD1     ACON    AD+1
APNUM    ACON    PNUM
ABD      ACON    BD
ABEXP    ACON    BEXP
ABSIGN   ACON    BSIGN
QD       RES     14                SQR : pairs of digits of X
REMD     RES     9                 SQR : remainder
TD       RES     9                 SQR : next odd number
ROOT     RES     9                 SQR : root
SQEXP    RES     1
SQPOS    RES     1
SGNSAV   RES     1
SEED     RES     3
FRAC     RES     3
ACC      RES     3
DIGSAV   RES     1
PCOUNT   RES     1                 ^
PNEG     RES     1
PBASE    RES     4
PRES     RES     4
WREG     RES     144               8 numbers of 18 digits
WCY      RES     1                 carry
WN       RES     1
WMO      RES     1                 WMUL, WDIV
WMI      RES     1
WMC      RES     1
WDST     RES     1
MRET     RES     1                 0 : function, 1, 2 : used by ^
MJ       RES     1
MK       RES     1
MQ       RES     1                 quadrant
MSC      RES     1                 0 : sine series, 1 : cosine
MD       RES     1
MNEG     RES     1
MSGN     RES     1
MINV     RES     1
MPASS    RES     1
MNJ      RES     6                 counts of each constant
MPEXP    RES     4                 ^ : the exponent
*<MATH
*>VM
*----------------------------------------------------------------------
*  Virtual machine of the compact target (basc -t 2650p).
*  The program is a list of operations : one byte (index in VMTAB,
*  times 2) followed by the addresses of the operands. It is read
*  through PIP, so it may be anywhere in memory.
*----------------------------------------------------------------------
VMLOOP   LODA,R0 *PIP
         STRZ    R1
         BSTA,UN INCIP
         LODA,R0 VMTAB,R1
         STRA,R0 HP
         LODA,R0 VMTAB+1,R1
         STRA,R0 HP+1
         BSTA,UN *HP
         BCTR,UN VMLOOP
*  next byte
INCIP    LODA,R0 PIP+1
         ADDI,R0 1
         STRA,R0 PIP+1
         RETC,GT
         RETC,LT
         LODA,R0 PIP
         ADDI,R0 1
         STRA,R0 PIP
         RETC,UN
*  R2 R3 = next address
GETP     LODA,R0 *PIP
         STRZ    R2
         BSTA,UN INCIP
         LODA,R0 *PIP
         STRZ    R3
         BCTR,UN INCIP
*  MASK = next byte
GETM     LODA,R0 *PIP
         STRA,R0 MASK
         BCTR,UN INCIP
*  operands : floats into A or B, integers into IA or IB
VFA      BSTA,UN GETP
         BCTA,UN FLDA
VFB      BSTA,UN GETP
         BCTA,UN FLDB
VFS      BSTA,UN GETP
         BCTA,UN FSTA
VFBA     BSTA,UN VFB
         BCTR,UN VFA
VIA      BSTA,UN GETP
         STRA,R2 P
         STRA,R3 P+1
         LODA,R0 *P
         STRA,R0 IA
         LODI,R1 1
         LODA,R0 *P,R1
         STRA,R0 IA+1
         RETC,UN
VIB      BSTA,UN GETP
         STRA,R2 P
         STRA,R3 P+1
         LODA,R0 *P
         STRA,R0 IB
         LODI,R1 1
         LODA,R0 *P,R1
         STRA,R0 IB+1
         RETC,UN
VIBA     BSTA,UN VIB
         BCTA,UN VIA
VIS      BSTA,UN GETP
         STRA,R2 P
         STRA,R3 P+1
         LODA,R0 IA
         STRA,R0 *P
         LODI,R1 1
         LODA,R0 IA+1
         STRA,R0 *P,R1
         RETC,UN
VSRC     BSTA,UN GETP
         BCTA,UN SRCA
VDST     BSTA,UN GETP
         BCTA,UN DSTA
SETIP    STRA,R2 PIP
         STRA,R3 PIP+1
         RETC,UN
*  arithmetic : b a d
H_FADD   BSTA,UN VFBA
         BSTA,UN FADD
         BCTA,UN VFS
H_FSUB   BSTA,UN VFBA
         BSTA,UN FSUB
         BCTA,UN VFS
H_FMUL   BSTA,UN VFBA
         BSTA,UN FMUL
         BCTA,UN VFS
H_FDIV   BSTA,UN VFBA
         BSTA,UN FDIV
         BCTA,UN VFS
H_IADD   BSTA,UN VIBA
         BSTA,UN IADD
         BCTA,UN VIS
H_ISUB   BSTA,UN VIBA
         BSTA,UN ISUB
         BCTA,UN VIS
H_IMUL   BSTA,UN VIBA
         BSTA,UN IMUL
         BCTA,UN VIS
*  comparisons : mask b a d  (strings : mask a b d)
H_FCMP   BSTA,UN GETM
         BSTA,UN VFBA
         BSTA,UN FCMP
         BCTR,UN CMPEND
H_ICMP   BSTA,UN GETM
         BSTA,UN VIBA
         BSTA,UN ICMP
         BCTR,UN CMPEND
H_SCMP   BSTA,UN GETM
         BSTA,UN VSRC
         BSTA,UN VDST
         BSTA,UN SCMP
CMPEND   ANDA,R0 MASK
         BSTA,UN BOOL
         BCTA,UN VIS
H_AND    BSTA,UN VIBA
         LODA,R0 IA
         ANDA,R0 IB
         STRA,R0 IA
         LODA,R0 IA+1
         ANDA,R0 IB+1
         STRA,R0 IA+1
         BCTA,UN VIS
H_OR     BSTA,UN VIBA
         LODA,R0 IA
         IORA,R0 IB
         STRA,R0 IA
         LODA,R0 IA+1
         IORA,R0 IB+1
         STRA,R0 IA+1
         BCTA,UN VIS
H_NOT    BSTA,UN VIA
         LODA,R0 IA
         EORI,R0 H'FF'
         STRA,R0 IA
         LODA,R0 IA+1
         EORI,R0 H'FF'
         STRA,R0 IA+1
         BCTA,UN VIS
*  one operand : a d
H_FNEG   BSTA,UN VFA
         BSTA,UN FNEG
         BCTA,UN VFS
H_INEG   BSTA,UN VIA
         BSTA,UN INEG
         BCTA,UN VIS
H_IABS   BSTA,UN VIA
         BSTA,UN IABS
         BCTA,UN VIS
H_ISGN   BSTA,UN VIA
         BSTA,UN ISGN
         BCTA,UN VIS
H_ITOF   BSTA,UN VIA
         BSTA,UN ITOF
         BCTA,UN VFS
H_FTOI   BSTA,UN VFA
         BSTA,UN FTOI
         BCTA,UN VIS
*  moves : a d
H_MOV4   BSTA,UN VSRC
         BSTA,UN VDST
         LODI,R1 4
         BCTA,UN BCOPY
H_MOV2   BSTA,UN VSRC
         BSTA,UN VDST
         LODI,R1 2
         BCTA,UN BCOPY
H_MOVS   BSTA,UN VSRC
         BSTA,UN VDST
         BCTA,UN SCOPY
*  arrays : IDX1 i desc, IDX2 i j desc set EA ; then GETx d or PUTx v
H_IDX2   BSTA,UN VIA
         BSTA,UN VIB
         BCTR,UN IDX
H_IDX1   BSTA,UN VIA
IDX      BSTA,UN GETP
         BSTA,UN ARRADR
         STRA,R2 EA
         STRA,R3 EA+1
         RETC,UN
H_GET4   BSTA,UN VDST
         LODA,R2 EA
         LODA,R3 EA+1
         BSTA,UN SRCA
         LODI,R1 4
         BCTA,UN BCOPY
H_GET2   BSTA,UN VDST
         LODA,R2 EA
         LODA,R3 EA+1
         BSTA,UN SRCA
         LODI,R1 2
         BCTA,UN BCOPY
H_GETS   BSTA,UN VDST
         LODA,R2 EA
         LODA,R3 EA+1
         BSTA,UN SRCA
         BCTA,UN SCOPY
H_PUT4   BSTA,UN VSRC
         LODA,R2 EA
         LODA,R3 EA+1
         BSTA,UN DSTA
         LODI,R1 4
         BCTA,UN BCOPY
H_PUT2   BSTA,UN VSRC
         LODA,R2 EA
         LODA,R3 EA+1
         BSTA,UN DSTA
         LODI,R1 2
         BCTA,UN BCOPY
H_PUTS   BSTA,UN VSRC
         LODA,R2 EA
         LODA,R3 EA+1
         BSTA,UN DSTA
         BCTA,UN SCOPY
*  strings
H_APP    BSTA,UN VSRC
         BSTA,UN VDST
         BCTA,UN SAPP
H_SUB    BSTA,UN VSRC
         BSTA,UN VIA
         BSTA,UN VIB
         BSTA,UN VDST
         BCTA,UN SSUB
H_RIGHT  BSTA,UN VSRC
         BSTA,UN VIB
         BSTA,UN VDST
         BCTA,UN SRIGHT
H_LEN    BSTA,UN VSRC
         BSTA,UN SLENF
         BSTA,UN ITOF
         BCTA,UN VFS
H_ASC    BSTA,UN VSRC
         BSTA,UN SASC
         BSTA,UN ITOF
         BCTA,UN VFS
H_CHR    BSTA,UN VIA
         BSTA,UN VDST
         BCTA,UN SCHR
H_STR    BSTA,UN VFA
         BSTA,UN VDST
         BCTA,UN SSTR
H_TRUNC  BSTA,UN VFA
         BSTA,UN FTRUNC
         BCTA,UN VIS
*  control
H_LINE   BSTA,UN GETP
         STRA,R2 LINENO
         STRA,R3 LINENO+1
         RETC,UN
H_JMP    BSTA,UN GETP
         BCTA,UN SETIP
H_JZ     BSTA,UN VIA
         BSTA,UN GETP
         LODA,R0 IA
         IORA,R0 IA+1
         BCTA,EQ SETIP
         RETC,UN
H_JNZ    BSTA,UN VIA
         BSTA,UN GETP
         LODA,R0 IA
         IORA,R0 IA+1
         RETC,EQ
         BCTA,UN SETIP
H_BRK    BCTA,UN CHKBRK
H_GOSUB  BSTA,UN GETP
         STRA,R2 TARGET
         STRA,R3 TARGET+1
         LODA,R2 PIP
         LODA,R3 PIP+1
         BSTA,UN GPUSH
         LODA,R2 TARGET
         LODA,R3 TARGET+1
         BCTA,UN SETIP
H_RET    LODA,R1 GSP
         COMI,R1 0
         BCTA,EQ ERRET
         SUBI,R1 2
         STRA,R1 GSP
         LODA,R0 GSTK,R1
         STRA,R0 PIP
         LODA,R0 GSTK+1,R1
         STRA,R0 PIP+1
         RETC,UN
H_END    BCTA,UN RTEND
*  PRINT
H_PRF    BSTA,UN VFA
         BCTA,UN PRFLT
H_PRI    BSTA,UN VIA
         BSTA,UN ITOF
         BCTA,UN PRFLT
H_PRS    BSTA,UN GETP
         BCTA,UN PRSTR
H_TAB    BCTA,UN PRTAB
H_COL    BSTA,UN VIA
         BCTA,UN PRCOL
H_NL     BCTA,UN CRLF
*
PIP      RES     2
HP       RES     2
EA       RES     2
TARGET   RES     2
MASK     RES     1
*<VM
*>VMINPUT
H_INP    BSTA,UN GETP
         BSTA,UN PRSTR
         BCTA,UN INPBEG
H_INB    BCTA,UN INPBEG
H_INF    BSTA,UN GETM
         LODA,R1 MASK
         BSTA,UN INPNUM
         BCTA,UN VFS
H_INI    BSTA,UN GETM
         LODA,R1 MASK
         BSTA,UN INPNUM
         BSTA,UN FTOI
         BCTA,UN VIS
H_INS    BSTA,UN GETM
         BSTA,UN VDST
         LODA,R1 MASK
         BCTA,UN INPSTR
H_VAL    BSTA,UN VSRC
         BSTA,UN SVAL
         BCTA,UN VFS
*<VMINPUT
*>VMMATH
H_POW    BSTA,UN VFBA
         BSTA,UN RPOW
         BCTA,UN VFS
H_ABS    BSTA,UN VFA
         BSTA,UN FNABS
         BCTA,UN VFS
H_SGN    BSTA,UN VFA
         BSTA,UN FNSGN
         BCTA,UN VFS
H_INT    BSTA,UN VFA
         BSTA,UN FNINT
         BCTA,UN VFS
H_ROUND  BSTA,UN VFA
         BSTA,UN FNROUND
         BCTA,UN VFS
H_SQR    BSTA,UN VFA
         BSTA,UN FNSQR
         BCTA,UN VFS
H_RND    BSTA,UN VFA
         BSTA,UN FNRND
         BCTA,UN VFS
H_SIN    BSTA,UN VFA
         LODI,R0 FSIN
         STRA,R0 FCODE
         BSTA,UN MATHFN
         BCTA,UN VFS
H_COS    BSTA,UN VFA
         LODI,R0 FCOS
         STRA,R0 FCODE
         BSTA,UN MATHFN
         BCTA,UN VFS
H_TAN    BSTA,UN VFA
         LODI,R0 FTAN
         STRA,R0 FCODE
         BSTA,UN MATHFN
         BCTA,UN VFS
H_ATN    BSTA,UN VFA
         LODI,R0 FATN
         STRA,R0 FCODE
         BSTA,UN MATHFN
         BCTA,UN VFS
H_LOG    BSTA,UN VFA
         LODI,R0 FLOG
         STRA,R0 FCODE
         BSTA,UN MATHFN
         BCTA,UN VFS
H_EXP    BSTA,UN VFA
         LODI,R0 FEXP
         STRA,R0 FCODE
         BSTA,UN MATHFN
         BCTA,UN VFS
*<VMMATH
*>READ
*----------------------------------------------------------------------
*  READ and DATA. The items are strings, one after the other ; H'FF'
*  and an address : the next item is there ; H'FE' : no more items.
*----------------------------------------------------------------------
*  RESTORE
RESTOR   LODI,R0 DSTART/256
         STRA,R0 DPTR
         LODI,R0 DSTART-DSTART/256*256
         STRA,R0 DPTR+1
         RETC,UN
*
*  copy the next item to the string [PDST]
SREAD    LODA,R0 DPTR
         STRA,R0 PSRC
         LODA,R0 DPTR+1
         STRA,R0 PSRC+1
         LODA,R0 *PSRC
         COMI,R0 H'FE'
         BCTR,EQ ERDATA
         COMI,R0 H'FF'
         BCFR,EQ SREAD1
         LODI,R1 1                 follow the link
         LODA,R0 *PSRC,R1
         STRA,R0 DPTR
         LODI,R1 2
         LODA,R0 *PSRC,R1
         STRA,R0 DPTR+1
         BCTR,UN SREAD
SREAD1   ADDI,R0 1                 length byte and characters
         ADDA,R0 DPTR+1
         STRA,R0 DPTR+1
         TPSL    H'01'
         BCFR,EQ SREAD2
         LODA,R0 DPTR
         ADDI,R0 1
         STRA,R0 DPTR
SREAD2   BCTA,UN SCOPY
ERDATA   LODI,R2 MSGOD-MSGS
         BCTA,UN RTERR
DPTR     RES     2
*<READ
*>VMREAD
H_READ   BSTA,UN VDST
         BCTA,UN SREAD
H_RESTOR BCTA,UN RESTOR
*<VMREAD
