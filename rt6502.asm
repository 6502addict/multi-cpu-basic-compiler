;  rt6502.asm : runtime library of the programs compiled by basc -t 6502p.
;  basc writes this file in front of the compiled program ; the sections
;  between ;>NAME and ;<NAME are copied when needed. Assemble with ca65.
;  Unlicense : free for all.
;
;  Same data formats as the 2650 and 6800 runtimes, except the order of
;  the bytes of the 16 bit values, which is the one of the 6502 :
;    floating point : 4 bytes packed BCD in memory, 6 digits
;      byte 0 = sign (bit 7) and exponent (64 = units), then 6 digits.
;      A = first operand and result, B = second operand : one digit per
;      byte, in the zero page (ASIGN AEXP AD0..AD8, BSIGN BEXP BD0..BD8).
;    integers : 2 bytes, low byte first, operands IA and IB, result IA.
;    strings : length byte, then the characters (255 at most).
;    addresses of the program : 2 bytes, low byte first.
;  The 6502 has no 16 bit register : the addresses are in pairs of zero
;  page bytes, used with LDA (pair),Y. X is the index in the digit
;  arrays of the floating point numbers. PUTC and COUT keep X and Y.
;  A comparison returns A = 1 (less), 2 (equal) or 4 (greater).
;
;>ZP
;======================================================================
;  Variables of the runtime : the zero page, from $10
;======================================================================
         .zeropage
ASIGN:   .res 1
AEXP:    .res 1
AD:      .res 9
BSIGN:   .res 1
BEXP:    .res 1
BD:      .res 9
PD:      .res 14
PNUM:    .res 4
ERRFL:   .res 1
COUNT:   .res 1
STICKY:  .res 1
PRTMP:   .res 1
COL:     .res 1
CHSAV:   .res 1
SLEN:    .res 1
SLEN2:   .res 1
CNT:     .res 1
TOSTR:   .res 1
SIGN:    .res 1
MCNT:    .res 1
NDIG:    .res 1
PIDX:    .res 1
PLAST:   .res 1
PINT:    .res 1
PCNT:    .res 1
MASK:    .res 1
IHAVE:   .res 1
IMORE:   .res 1
NSIG:    .res 1
POINT:   .res 1
SEEN:    .res 1
ESIGN:   .res 1
EVAL:    .res 1
FCODE:   .res 1
WRAP:    .res 1                  ; not 0 : integers wrap around instead of OVERFLOW ERROR
GSP:     .res 1                  ; index in the GOSUB stack
MX:      .res 1
TL:      .res 1
PH:      .res 1
PL:      .res 1
IA:      .res 2
IB:      .res 2
MA:      .res 2
MB:      .res 2
RH:      .res 1
RL:      .res 1
LINENO:  .res 2
PSRC:    .res 2
PDST:    .res 2
SWP:     .res 2
PIP:     .res 2
EA:      .res 2
TPA:     .res 2
TP:      .res 2
IPOS:    .res 2
DPTR:    .res 2
SDST:    .res 2
P:       .res 2
PEND:    .res 2
VJ:      .res 2
ADESC:   .res 7
;<ZP
;>BARE
;======================================================================
;  MACHINE INTERFACE : Apple 1 and Replica 1, WozMon
;  CHIN and COUT keep X and Y.
;======================================================================
KBD      = $D010                 ; keyboard : the key, bit 7 set
KBDCR    = $D011                 ; bit 7 set : a key is waiting
DSP      = $D012                 ; display : bit 7 set while it is busy
MONITOR  = $FF00                 ; WozMon : restart

MINIT:   rts

CHIN:    lda KBDCR
         bpl CHIN
         lda KBD
         and #$7F
         rts

COUT:    bit DSP
         bmi COUT
         and #$7F
         sta DSP
         rts

;  stop if Ctrl-C has been typed
CHKBRK:  lda KBDCR
         bpl CHKRET
         lda KBD
         and #$7F
         cmp #CTRLC
         bne CHKRET
         jmp ERBRK
CHKRET:  rts
;<BARE
;>CORE
CR       = 13
LF       = 10
SPACE    = 32
CTRLC    = 3

;  set the state of the runtime and clear the variables of the program
RTINIT:  lda #WRAPV              ; set by the compiler : option -w
         sta WRAP
         jsr MINIT               ; the console : the machine
         lda #0
         sta COL
         sta TOSTR
         sta ERRFL
         sta LINENO
         sta LINENO+1
         sta GSP
         lda #<VARBEG
         sta P
         lda #>VARBEG
         sta P+1
         lda #<VAREND
         sta PEND
         lda #>VAREND
         sta PEND+1
;  clear the memory from [P] to [PEND] excluded
MEMCLR:  ldy #0
MEMCL1:  lda P
         cmp PEND
         bne MEMCL3
         lda P+1
         cmp PEND+1
         beq MEMCL2
MEMCL3:  lda #0
         sta (P),y
         inc P
         bne MEMCL1
         inc P+1
         jmp MEMCL1
MEMCL2:  rts

;  end of the program
RTEND:   lda COL
         beq RTEND1
         jsr CRLF
RTEND1:  jmp MONITOR

;----------------------------------------------------------------------
;  Errors : Y = the offset of the message in MSGS
;----------------------------------------------------------------------
ERBRK:   ldy #MSGBK-MSGS
         bne RTERR
ERMATH:  ldy #MSGMA-MSGS
         bne RTERR
EROVF:   ldy #MSGOV-MSGS
         bne RTERR
ERSTR:   ldy #MSGSL-MSGS
         bne RTERR
ERVAL:   ldy #MSGVA-MSGS
         bne RTERR
ERSTK:   ldy #MSGST-MSGS
         bne RTERR
ERRET:   ldy #MSGRT-MSGS
RTERR:   lda COL
         beq RTERR1
         jsr CRLF
RTERR1:  jsr PRMSG
         lda LINENO
         ora LINENO+1
         beq RTERR2
         ldy #MSGIN-MSGS
         jsr PRMSG
         lda LINENO
         sta IA
         lda LINENO+1
         sta IA+1
         jsr ITOF
         jsr PRNUM
RTERR2:  jsr CRLF
         jmp MONITOR

;  print the text MSGS+Y, ended by 0
PRMSG:   lda MSGS,y
         beq PRMSGE
         jsr PUTC
         iny
         bne PRMSG
PRMSGE:  rts

MSGS:    .byte 0                 ; so that no offset is 0
MSGBK:   .byte "BREAK",0
MSGMA:   .byte "MATH ERROR",0
MSGOV:   .byte "OVERFLOW ERROR",0
MSGST:   .byte "MEMORY ERROR",0
MSGRT:   .byte "RETURN ERROR",0
MSGVA:   .byte "VALUE ERROR",0
MSGIN:   .byte " IN",0
MSGSL:   .byte "STRING TOO LONG",0
MSGRE:   .byte "REDO",0
MSGOD:   .byte "OUT OF DATA",0

;----------------------------------------------------------------------
;  GOSUB stack : 32 levels of 2 bytes
;----------------------------------------------------------------------
         .segment "BSS"
GSTK:    .res 64
         .segment "CODE"

;  push PIP
GPUSH:   ldx GSP
         cpx #64
         beq GPUSHE
         lda PIP
         sta GSTK,x
         lda PIP+1
         sta GSTK+1,x
         inx
         inx
         stx GSP
         rts
GPUSHE:  jmp ERSTK
;  RETURN : PIP = the address on the stack
GRET:    ldx GSP
         beq GRETE
         dex
         dex
         stx GSP
         lda GSTK,x
         sta PIP
         lda GSTK+1,x
         sta PIP+1
         rts
GRETE:   jmp ERRET

;----------------------------------------------------------------------
;  Floating point moves and operations
;----------------------------------------------------------------------
;  A = the number at [TPA]
FLDA:    ldy #3
FLDA1:   lda (TPA),y
         sta PNUM,y
         dey
         bpl FLDA1
         jmp UNPACK
;  B = the number at [TPA] (A is lost)
FLDB:    jsr FLDA
         jmp ATOB
;  the number at [TPA] = A, after an operation
FSTA:    lda ERRFL
         beq FSTA1
         jmp ERMATH
FSTA1:   jsr PACK
         ldy #3
FSTA2:   lda PNUM,y
         sta (TPA),y
         dey
         bpl FSTA2
         rts

FSUB:    jsr BNEG
         jmp FADD

FNEG:    lda AD+1
         beq FNEGR               ; zero has no sign
         lda ASIGN
         eor #$80
         sta ASIGN
FNEGR:   rts

BNEG:    lda BSIGN
         eor #$80
         sta BSIGN
         rts

;  compare A with B
FCMP:    jsr FSUB
         lda ERRFL
         beq FCMP1
         jmp ERMATH
FCMP1:   lda AD+1
         beq CMPEQ
         lda ASIGN
         beq CMPGT
CMPLT:   lda #1
         rts
CMPEQ:   lda #2
         rts
CMPGT:   lda #4
         rts

;----------------------------------------------------------------------
;  Blocks, strings and arrays. A string is its length, then characters.
;  PSRC and PDST are the addresses of the source and the destination.
;----------------------------------------------------------------------
;  copy the string [PSRC] to [PDST], or X bytes with BCOPY (0 = 256)
SCOPY:   ldy #0
         lda (PSRC),y
         cmp #SMAX               ; longer than a string of the program
         beq SCOPY1
         bcs SCOPYE
SCOPY1:  clc
         adc #1
         tax
BCOPY:   ldy #0
BCOPY1:  lda (PSRC),y
         sta (PDST),y
         iny
         dex
         bne BCOPY1
         rts
SCOPYE:  jmp ERSTR

;  compare the string [PSRC] with the string [PDST]
SCMP:    ldy #0
         lda (PSRC),y
         sta SLEN
         lda (PDST),y
         sta SLEN2
SCMPL:   lda SLEN
         beq SCMPE1
         lda SLEN2
         beq CMPGT               ; the second one is shorter
         dec SLEN
         dec SLEN2
         iny
         lda (PSRC),y
         cmp (PDST),y
         bcc CMPLT
         bne CMPGT
         beq SCMPL
SCMPE1:  lda SLEN2
         beq CMPEQ
         bne CMPLT

;  append the string [PSRC] to the string [PDST]
SAPP:    ldy #0
         lda (PDST),y
         sta SLEN                ; length before
         lda (PSRC),y
         sta SLEN2
         clc
         adc SLEN
         bcs SAPPE               ; more than 255 characters
         cmp #SMAX
         beq SAPP0
         bcs SAPPE
SAPP0:   sta (PDST),y            ; the new length
         lda SLEN2
         beq SAPPR
         inc PSRC                ; the characters of the source
         bne SAPP1
         inc PSRC+1
SAPP1:   sec                     ; PDST = PDST + SLEN + 1
         lda PDST
         adc SLEN
         sta PDST
         bcc SAPP2
         inc PDST+1
SAPP2:   ldx SLEN2
         jmp BCOPY
SAPPR:   rts
SAPPE:   jmp ERSTR

;  RIGHT$ : [PDST] = the last IB characters of [PSRC]
SRIGHT:  jsr SCOUNT
         ldy #0
         lda (PSRC),y
         sta SLEN2
         ldx #1                  ; start
         lda CNT
         cmp SLEN2
         bcs SSUB3               ; all of it
         sec
         lda SLEN2
         sbc CNT
         tax
         inx
         jmp SSUB3
;  CNT = IB, 255 at most
SCOUNT:  lda IB+1
         bmi SCNTE
         beq SCNT1
         lda #255
         sta CNT
         rts
SCNT1:   lda IB
         sta CNT
         rts
SCNTE:   jmp ERVAL

;  MID$ : [PDST] = IB characters of [PSRC] from the position IA (1...)
SSUB:    jsr SCOUNT
         lda IA+1
         bmi SCNTE
         ora IA
         beq SCNTE
         ldy #0
         lda (PSRC),y
         sta SLEN2
         ldx IA
         lda IA+1
         bne SSUB0               ; past 255 : nothing
SSUB3:   cpx SLEN2               ; X = start
         bcc SSUB1
         beq SSUB1
SSUB0:   lda #0
         sta CNT
         ldx #1
         bne SSUB2
SSUB1:   stx TL
         sec
         lda SLEN2               ; characters available
         sbc TL
         clc
         adc #1
         cmp CNT
         beq SSUB1S
         bcs SSUB2
SSUB1S:  sta CNT
SSUB2:   ldy #0
         lda CNT
         sta (PDST),y
         beq SSUBR
         txa                     ; PSRC = PSRC + start
         clc
         adc PSRC
         sta PSRC
         bcc SSUB4
         inc PSRC+1
SSUB4:   inc PDST
         bne SSUB5
         inc PDST+1
SSUB5:   ldx CNT
         jmp BCOPY
SSUBR:   rts

;  IA = length of [PSRC]
SLENF:   ldy #0
         lda (PSRC),y
         jmp SBYTE
;  IA = code of the first character of [PSRC]
SASC:    ldy #0
         lda (PSRC),y
         beq SASCE
         iny
         lda (PSRC),y
SBYTE:   sta IA
         lda #0
         sta IA+1
         rts
SASCE:   jmp ERVAL

;  [PDST] = the character of code IA
SCHR:    lda IA+1
         bne SCHRE
         ldy #1
         lda IA
         sta (PDST),y
         dey
         lda #1
         sta (PDST),y
         rts
SCHRE:   jmp ERVAL

;  [PDST] = the number A as PRINT writes it, without the blank
SSTR:    lda ERRFL
         beq SSTR1
         jmp ERMATH
SSTR1:   lda PDST
         sta SDST
         clc
         adc #1
         sta SWP
         lda PDST+1
         sta SDST+1
         adc #0
         sta SWP+1
         lda #0
         sta SLEN
         lda #1
         sta TOSTR
         jsr PRNUM
         lda #0
         sta TOSTR
         tay
         lda SLEN
         sta (SDST),y
         rts

;  EA = the address of the element IA (and IB) of the array described
;  at [TPA] : base (2), n1 (2), n2 (2, 0 = one subscript), log2 of the size
ARRADR:  ldy #6
ARRAD0:  lda (TPA),y
         sta ADESC,y
         dey
         bpl ARRAD0
         lda IA+1                ; 0 <= IA < n1
         cmp ADESC+3
         bcc ARR1
         bne ARRE
         lda IA
         cmp ADESC+2
         bcs ARRE
ARR1:    lda IA
         sta EA
         lda IA+1
         sta EA+1
         lda ADESC+4
         ora ADESC+5
         beq ARRSC               ; one subscript
         lda IB+1                ; 0 <= IB < n2
         cmp ADESC+5
         bcc ARR2
         bne ARRE
         lda IB
         cmp ADESC+4
         bcs ARRE
ARR2:    lda #0                  ; offset = IA * n2 + IB
         sta EA
         sta EA+1
         ldx #16
ARRM:    asl EA
         rol EA+1
         asl IA
         rol IA+1
         bcc ARRN
         clc
         lda EA
         adc ADESC+4
         sta EA
         lda EA+1
         adc ADESC+5
         sta EA+1
ARRN:    dex
         bne ARRM
         clc
         lda EA
         adc IB
         sta EA
         lda EA+1
         adc IB+1
         sta EA+1
ARRSC:   ldx ADESC+6             ; offset in bytes
         beq ARRB
ARRSH:   asl EA
         rol EA+1
         dex
         bne ARRSH
ARRB:    clc                     ; + base
         lda EA
         adc ADESC
         sta EA
         lda EA+1
         adc ADESC+1
         sta EA+1
         rts
ARRE:    jmp ERVAL

;----------------------------------------------------------------------
;  Integers
;----------------------------------------------------------------------
;  compare IA with IB, signed
ICMP:    lda IA+1
         eor IB+1
         bpl ICSAME
         lda IA+1                ; not the same sign : the negative one is lower
         bmi ICLT
         bpl ICGT
ICSAME:  lda IA+1
         cmp IB+1
         bcc ICLT
         bne ICGT
         lda IA
         cmp IB
         bcc ICLT
         bne ICGT
         lda #2
         rts
ICLT:    lda #1
         rts
ICGT:    lda #4
         rts

;  IA = IA + IB, error if the result does not fit
IADD:    clc
         lda IA
         adc IB
         sta IA
         lda IA+1
         adc IB+1
         bvs IOVF
         sta IA+1
         rts
;  IA = IA - IB
ISUB:    sec
         lda IA
         sbc IB
         sta IA
         lda IA+1
         sbc IB+1
         bvs IOVF
         sta IA+1
         rts
IOVF:    ldx WRAP                ; the result is in A, wrapped
         beq IOVERR
         sta IA+1
         rts
IOVERR:  jmp EROVF

;  IA = -IA
INEG:    lda IA
         sta IB
         lda IA+1
         sta IB+1
         lda #0
         sta IA
         sta IA+1
         jmp ISUB

;  IA = ABS(IA)
IABS:    lda IA+1
         bpl IABSR
         jmp INEG
IABSR:   rts
;  IA = SGN(IA)
ISGN:    lda IA+1
         bmi ISGNM
         ora IA
         beq ISGNR
         lda #0
         sta IA+1
         lda #1
         sta IA
ISGNR:   rts
ISGNM:   lda #$FF
         sta IA
         sta IA+1
         rts

;  MA = -MA
NEGMA:   sec
         lda #0
         sbc MA
         sta MA
         lda #0
         sbc MA+1
         sta MA+1
         rts

;  IA = IA * IB : shift and add on the absolute values
IMUL:    lda IA+1
         eor IB+1
         sta SIGN
         lda IA
         sta MA
         lda IA+1
         sta MA+1
         bpl IMUL1
         jsr NEGMA
IMUL1:   lda MA                  ; MB = MA, MA = |IB|
         sta MB
         lda MA+1
         sta MB+1
         lda IB
         sta MA
         lda IB+1
         sta MA+1
         bpl IMUL2
         jsr NEGMA
IMUL2:   lda #0
         sta RH
         sta RL
         lda #16
         sta MCNT
IMULL:   asl RL                  ; result = result * 2
         rol RH
         bcc IMOK1
         lda WRAP                ; wrap : the carry is dropped
         beq IMOVF
IMOK1:   asl MB                  ; MB = MB * 2, the bit taken out
         rol MB+1
         bcc IMULN               ; bit 0 : nothing to add
         clc
         lda RL
         adc MA
         sta RL
         lda RH
         adc MA+1
         sta RH
         bcc IMULN
         lda WRAP
         beq IMOVF
IMULN:   dec MCNT
         bne IMULL
         lda RH
         bpl IMUL3               ; below 32768 : it fits
         ldx WRAP                ; wrap : any value is fine
         bne IMUL3
         ldx SIGN                ; -32768 is the only other value
         bpl IMOVF
         cmp #$80
         bne IMOVF
         lda RL
         bne IMOVF
IMUL3:   lda RL
         sta IA
         lda RH
         sta IA+1
         lda SIGN
         bpl IMUL4
         lda IA
         sta MA
         lda IA+1
         sta MA+1
         jsr NEGMA
         lda MA
         sta IA
         lda MA+1
         sta IA+1
IMUL4:   rts
IMOVF:   jmp EROVF

;  A = IA
ITOF:    jsr ACLR
         lda IA
         sta MA
         lda IA+1
         sta MA+1
         lda #0
         sta SIGN
         lda MA+1
         bpl ITOF1
         lda #$80
         sta SIGN
         jsr NEGMA
ITOF1:   ldx #0
ITDIG:   ldy #0                  ; the next digit of MA : the power of ten X
ITS:     sec
         lda MA
         sbc ITPLO,x
         sta TL
         lda MA+1
         sbc ITPHI,x
         bcc ITN                 ; MA < power
         sta MA+1
         lda TL
         sta MA
         iny
         bne ITS
ITN:     tya
         sta AD+1,x
         inx
         cpx #5
         bne ITDIG
         lda #68                 ; the first digit is 10000
         sta AEXP
         lda SIGN
         sta ASIGN
         jmp NORM
ITPLO:   .byte <10000, <1000, <100, <10, <1
ITPHI:   .byte >10000, >1000, >100, >10, >1

;  IA = the integer part of A (toward zero, as INT)
FTRUNC:  lda AEXP
         cmp #64
         bcc FTR0
         cmp #69
         bcs FTRF
         sec
         sbc #62                 ; first digit to drop
         tax
FTRL:    lda #0
         sta AD,x
         inx
         cpx #9
         bne FTRL
FTRF:    jmp FTOI
FTR0:    lda #0
         sta IA
         sta IA+1
         rts

;  IA = A rounded to the nearest integer (a half goes away from zero)
FTOI:    lda ERRFL
         beq FTOI0
         jmp ERMATH
FTOI0:   lda #0
         sta MA
         sta MA+1
         lda AEXP
         cmp #63
         bcc FTOI4               ; below 0.1 : 0
         cmp #69
         bcs FTOVF               ; 100000 and more
         sec
         sbc #63                 ; number of digits before the point
         sta NDIG
         ldx #1
FTOID:   lda NDIG
         beq FTOIR
         dec NDIG
         asl MA                  ; magnitude = magnitude * 10 + digit
         rol MA+1
         bcs FTOVF
         lda MA
         sta TL
         lda MA+1
         sta PH                  ; x2
         asl MA
         rol MA+1
         bcs FTOVF
         asl MA
         rol MA+1
         bcs FTOVF               ; x8
         clc
         lda MA
         adc TL
         sta MA
         lda MA+1
         adc PH
         sta MA+1
         bcs FTOVF               ; x10
         clc
         lda MA
         adc AD,x
         sta MA
         bcc FTOIN
         inc MA+1
         beq FTOVF
FTOIN:   inx
         jmp FTOID
FTOIR:   lda AD,x                ; first digit after the point
         cmp #5
         bcc FTOI4
         inc MA
         bne FTOI4
         inc MA+1
         beq FTOVF
FTOI4:   lda MA+1
         bpl FTOI5
         cmp #$80                ; 32768 only if negative
         bne FTOVF
         lda MA
         bne FTOVF
         lda ASIGN
         beq FTOVF
FTOI5:   lda ASIGN
         beq FTOI6
         jsr NEGMA
FTOI6:   lda MA
         sta IA
         lda MA+1
         sta IA+1
         rts
FTOVF:   jmp EROVF

;----------------------------------------------------------------------
;  PRINT
;----------------------------------------------------------------------
;  A, followed by a space
PRFLT:   lda ERRFL
         beq PRFLT1
         jmp ERMATH
PRFLT1:  jsr PRNUM
         lda #SPACE
         jmp PUTC
;  the string at [TPA] (length, characters)
PRSTR:   ldy #0
         lda (TPA),y
         sta PCNT
         beq PRSR
PRSL:    iny
         lda (TPA),y
         jsr PUTC
         dec PCNT
         bne PRSL
PRSR:    rts
;  TAB : blanks up to the column IA (127 at most)
PRCOL:   lda IA+1
         bmi PRCE
         bne PRCMAX
         lda IA
         cmp #128
         bcc PRCL1
PRCMAX:  lda #127
         sta IA
PRCL1:   lda COL
         cmp IA
         bcs PRCR
         lda #SPACE
         jsr PUTC
         jmp PRCL1
PRCR:    rts
PRCE:    jmp ERVAL

;  next column multiple of 13
PRTAB:   lda #SPACE
         jsr PUTC
         lda COL
PRZONE:  cmp #13
         bcc PRZEND
         sbc #13
         jmp PRZONE
PRZEND:  cmp #0
         bne PRTAB
         rts

;  print A and count the column, or add it to a string (STR$)
PUTC:    sta CHSAV
         lda TOSTR
         beq PCCON
         lda CHSAV
         cmp #SPACE
         beq PCRET
         tya                     ; Y is kept
         pha
         ldy #0
         lda CHSAV
         sta (SWP),y
         inc SWP
         bne PCSW
         inc SWP+1
PCSW:    inc SLEN
         pla
         tay
PCRET:   lda CHSAV
         rts
PCCON:   lda CHSAV
         cmp #CR
         beq PCCR
         inc COL
         bne PCPUT
PCCR:    lda #0
         sta COL
PCPUT:   lda CHSAV
         jmp COUT

CRLF:    lda #CR
         jmp PUTC

;----------------------------------------------------------------------
;  Records A and B : one sign byte, one exponent byte, 9 digits
;----------------------------------------------------------------------
ACLR:    ldx #11
         lda #0
ACLR1:   sta ASIGN-1,x
         dex
         bne ACLR1
         rts

ATOB:    ldx #11
ATOB1:   lda ASIGN-1,x
         sta BSIGN-1,x
         dex
         bne ATOB1
         rts

BTOA:    ldx #11
BTOA1:   lda BSIGN-1,x
         sta ASIGN-1,x
         dex
         bne BTOA1
         rts

SWAPAB:  ldx #11
SWAP1:   lda ASIGN-1,x
         ldy BSIGN-1,x
         sta BSIGN-1,x
         tya
         sta ASIGN-1,x
         dex
         bne SWAP1
         rts

;  A digits : one place right (divide by 10)
SHRA:    ldx #8
SHRA1:   lda AD-1,x
         sta AD,x
         dex
         bne SHRA1
         lda #0
         sta AD
         rts

SHRB:    ldx #8
SHRB1:   lda BD-1,x
         sta BD,x
         dex
         bne SHRB1
         lda #0
         sta BD
         rts

;  A digits : one place left (multiply by 10)
SHLA:    ldx #0
SHLA1:   lda AD+1,x
         sta AD,x
         inx
         cpx #8
         bne SHLA1
         lda #0
         sta AD+8
         rts

;----------------------------------------------------------------------
;  NORM : normalise A, round to 6 digits, check the exponent
;----------------------------------------------------------------------
NORM:    lda AD
         beq NOZERO
         jsr SHRA
         inc AEXP
         jmp ROUND
NOZERO:  ldx #9                  ; is the mantissa null ?
NZLOOP:  lda AD-1,x
         bne NOLEFT
         dex
         bne NZLOOP
         jmp ACLR                ; A = 0
NOLEFT:  lda AD+1
         bne ROUND
         jsr SHLA
         dec AEXP
         jmp NOLEFT

ROUND:   lda AD+7
         cmp #5
         bcc CHKEXP
         ldx #7                  ; add 1 to the last digit
RNDLP:   lda AD-1,x
         clc
         adc #1
         cmp #10
         bcc RNDPUT
         lda #0
         sta AD-1,x
         dex                     ; D0 is 0, the carry stops there
         jmp RNDLP
RNDPUT:  sta AD-1,x
         lda AD
         beq CHKEXP
         jsr SHRA                ; 9.99999 -> 10.0000
         inc AEXP
CHKEXP:  lda #0
         sta AD+7
         sta AD+8
;        0..127 : good, 128..191 : overflow, 192..255 : underflow
         lda AEXP
         cmp #128
         bcc CHKOK
         cmp #192
         bcs CHKUND
         lda #1
         sta ERRFL
CHKUND:  jmp ACLR
CHKOK:   rts

;----------------------------------------------------------------------
;  FADD : A = A + B
;----------------------------------------------------------------------
FADD:    lda BD+1
         bne FADD1
         rts                     ; B = 0
FADD1:   lda AD+1
         bne FADD2
         jmp BTOA                ; A = 0
;        put the biggest magnitude in A
FADD2:   lda AEXP
         cmp BEXP
         beq FADDEQ
         bcs ALIGN
         bcc DOSWAP
FADDEQ:  ldx #1
CMPLP:   lda AD,x
         cmp BD,x
         bne CMPNE
         inx
         cpx #7
         bne CMPLP
         beq ALIGN
CMPNE:   bcs ALIGN
DOSWAP:  jsr SWAPAB
ALIGN:   lda #0                  ; a non zero digit was lost
         sta STICKY
         lda AEXP
         sec
         sbc BEXP
         cmp #9
         bcs FADDR               ; B is too small to matter
         sta COUNT
ALLOOP:  lda COUNT
         beq ALDONE
         dec COUNT
         lda BD+8                ; digit about to be lost
         beq ALSHFT
         lda #1
         sta STICKY
ALSHFT:  jsr SHRB
         jmp ALLOOP
ALDONE:  ldx #9                  ; digit index, from D8 to D0
         lda ASIGN
         cmp BSIGN
         bne DOSUB
         clc                     ; the carry flag carries from digit to digit
ADDLP:   lda AD-1,x
         adc BD-1,x
         cmp #10
         bcc ADDPUT
         sbc #10
ADDPUT:  sta AD-1,x
         dex
         bne ADDLP
         jmp NORM
DOSUB:   lda STICKY              ; then the true value is lower
         eor #1
         lsr a                   ; carry set : no borrow
SUBLP:   lda AD-1,x
         sbc BD-1,x
         bcs SUBPUT
         adc #10                 ; the result was negative
         clc
SUBPUT:  sta AD-1,x
         dex
         bne SUBLP
         jmp NORM
FADDR:   rts

;----------------------------------------------------------------------
;  FMUL : A = A * B
;----------------------------------------------------------------------
FMUL:    lda AD+1
         beq FMUL0
         lda BD+1
         bne FMUL1
FMUL0:   jmp ACLR
FMUL1:   lda ASIGN
         eor BSIGN
         sta ASIGN
         clc
         lda AEXP
         adc BEXP
         sec
         sbc #64
         sta AEXP
         ldx #14
         lda #0
MCLR:    sta PD-1,x
         dex
         bne MCLR
         lda #6                  ; multiplier digit, from D6 to D1
         sta MX
MDIGIT:  ldx #12                 ; product = product / 10
MSHIFT:  lda PD-1,x
         sta PD,x
         dex
         bne MSHIFT
         lda #0
         sta PD
         ldx MX
         lda BD,x
         sta COUNT
MREP:    lda COUNT               ; add A, COUNT times
         beq MNEXT
         dec COUNT
         ldx #7
         clc
MADD:    lda PD-1,x
         adc AD-1,x
         cmp #10
         bcc MPUT
         sbc #10
MPUT:    sta PD-1,x
         dex
         bne MADD
         jmp MREP
MNEXT:   dec MX
         bne MDIGIT
PTOA:    ldx #9
PTOA1:   lda PD-1,x
         sta AD-1,x
         dex
         bne PTOA1
         jmp NORM

;----------------------------------------------------------------------
;  FDIV : A = A / B     (A holds the remainder, PD the quotient)
;----------------------------------------------------------------------
FDIV:    lda BD+1
         bne DVOK
         lda #1                  ; division by zero
         sta ERRFL
         jmp ACLR
DVOK:    lda AD+1
         bne DVOK1
         rts                     ; 0 / x = 0
DVOK1:   lda ASIGN
         eor BSIGN
         sta ASIGN
         sec
         lda AEXP
         sbc BEXP
         clc
         adc #64
         sta AEXP
         lda #0
         sta PD
         lda #1                  ; quotient digit, from 1 to 8
         sta MX
DVDIG:   lda #0
         sta COUNT
DVCMP:   ldx #0                  ; remainder >= B ?
DVCLP:   lda AD,x
         cmp BD,x
         bne DVNE
         inx
         cpx #7
         bne DVCLP
         beq DVSUB
DVNE:    bcc DVSTOP
DVSUB:   ldx #7                  ; remainder = remainder - B
         sec
DVSLP:   lda AD-1,x
         sbc BD-1,x
         bcs DVSPUT
         adc #10
         clc
DVSPUT:  sta AD-1,x
         dex
         bne DVSLP
         inc COUNT
         jmp DVCMP
DVSTOP:  ldx MX
         lda COUNT
         sta PD,x
         jsr SHLA
         inc MX
         lda MX
         cmp #9
         bne DVDIG
         jmp PTOA

;----------------------------------------------------------------------
;  PACK : A -> PNUM          UNPACK : PNUM -> A
;----------------------------------------------------------------------
PACK:    lda AEXP
         ora ASIGN
         sta PNUM
         lda AD+1
         asl a
         asl a
         asl a
         asl a
         ora AD+2
         sta PNUM+1
         lda AD+3
         asl a
         asl a
         asl a
         asl a
         ora AD+4
         sta PNUM+2
         lda AD+5
         asl a
         asl a
         asl a
         asl a
         ora AD+6
         sta PNUM+3
         rts

UNPACK:  jsr ACLR
         lda PNUM
         and #$80
         sta ASIGN
         lda PNUM
         and #$7F
         sta AEXP
         lda PNUM+1
         pha
         lsr a
         lsr a
         lsr a
         lsr a
         sta AD+1
         pla
         and #$0F
         sta AD+2
         lda PNUM+2
         pha
         lsr a
         lsr a
         lsr a
         lsr a
         sta AD+3
         pla
         and #$0F
         sta AD+4
         lda PNUM+3
         pha
         lsr a
         lsr a
         lsr a
         lsr a
         sta AD+5
         pla
         and #$0F
         sta AD+6
         rts

;----------------------------------------------------------------------
;  PRNUM : print A
;     0.1 <= |A| < 1E6 : plain, else d.dddddE+nn
;----------------------------------------------------------------------
PRNUM:   lda AD+1
         bne PRNZ
         lda #SPACE
         jsr PUTC
         lda #'0'
         jmp PUTC
PRNZ:    lda ASIGN
         beq PRBLANK
         lda #'-'
         jsr PUTC
         jmp PRPOS
PRBLANK: lda #SPACE
         jsr PUTC
PRPOS:   ldx #6                  ; last non zero digit
PRLAST:  lda AD,x
         bne PRSEL
         dex
         jmp PRLAST
PRSEL:   stx PLAST
         lda AEXP
         cmp #63
         bcc PRSCI
         cmp #70
         bcs PRSCI
         cmp #63
         bne PRINT
         lda #'0'                ; 0.ddd
         jsr PUTC
         lda #'.'
         jsr PUTC
         lda #1
         sta PIDX
PRFRAC:  jsr PRDIG
         lda PLAST
         cmp PIDX
         bcs PRFRAC
         rts
PRINT:   sec
         sbc #63                 ; number of integer digits
         sta PINT
         lda #1
         sta PIDX
PRILP:   jsr PRDIG
         dec PINT
         bne PRILP
         lda PLAST               ; something after the point ?
         cmp PIDX
         bcc PRNR
         lda #'.'
         jsr PUTC
PRDEC:   jsr PRDIG
         lda PLAST
         cmp PIDX
         bcs PRDEC
PRNR:    rts

PRSCI:   lda #1
         sta PIDX
         jsr PRDIG
         lda PLAST
         cmp #1
         beq PRE
         lda #'.'
         jsr PUTC
         lda #2
         sta PIDX
PRSLP:   jsr PRDIG
         lda PLAST
         cmp PIDX
         bcs PRSLP
PRE:     lda #'E'
         jsr PUTC
         lda AEXP
         cmp #64
         bcc PRENEG
         sec
         sbc #64
         sta PRTMP
         lda #'+'
         jmp PRESGN
PRENEG:  lda #64
         sec
         sbc AEXP
         sta PRTMP
         lda #'-'
PRESGN:  jsr PUTC
         lda PRTMP               ; two digits
         ldx #'0'
PRTENS:  cmp #10
         bcc PRUNIT
         sbc #10
         inx
         jmp PRTENS
PRUNIT:  sta PRTMP
         txa
         jsr PUTC
         lda PRTMP
         clc
         adc #'0'
         jmp PUTC

;  print the digit of index PIDX, then PIDX + 1
PRDIG:   ldx PIDX
         lda AD,x
         clc
         adc #'0'
         inc PIDX
         jmp PUTC
;<CORE
;>INPUT
;----------------------------------------------------------------------
;  INPUT : values are separated by commas, "? " asks for a new line.
;  The last string of a statement takes the rest of the line.
;----------------------------------------------------------------------
INPBEG:  lda #0                  ; nothing typed yet
         sta IHAVE
         rts

;  TP = TP + 1 (A, X and Y are kept)
INCTP:   inc TP
         bne INCTP1
         inc TP+1
INCTP1:  rts
;  A = the character at TP (Z set at the end of the text)
TPCH:    ldy #0
         lda (TP),y
         rts

;  read a line if needed, TP = the start of the next value
INPFLD:  lda IHAVE
         bne INPF1
         lda #'?'
         jsr PUTC
         lda #SPACE
         jsr PUTC
         jsr GETLINE
         lda #<INBUF
         sta IPOS
         lda #>INBUF
         sta IPOS+1
INPF1:   lda IPOS
         sta TP
         lda IPOS+1
         sta TP+1
INPF2:   jsr TPCH
         cmp #SPACE
         bne INPF3
         jsr INCTP
         jmp INPF2
INPF3:   rts

;  TP = end of a value : remember whether another one follows
INEXT:   jsr TPCH
         cmp #','
         bne INEXT0
         jsr INCTP
         lda TP
         sta IPOS
         lda TP+1
         sta IPOS+1
         lda #1
         sta IHAVE
         rts
INEXT0:  lda #0
         sta IHAVE
         rts

;  string to [PDST] ; MASK = 1 when other variables follow
INPSTR:  lda MASK
         sta IMORE
         jsr INPFLD
         lda PDST
         sta SDST
         lda PDST+1
         sta SDST+1
         lda #0
         sta CNT
         jsr TPCH
         cmp #'"'
         beq IQUOT
ISRAW:   jsr TPCH
         beq ISDONE
         cmp #','
         bne ISPUT
         ldx IMORE
         bne ISDONE
ISPUT:   jsr ISADD
         jmp ISRAW
IQUOT:   jsr INCTP
IQL:     jsr TPCH
         beq ISDONE
         cmp #'"'
         beq IQEND
         jsr ISADD
         jmp IQL
IQEND:   jsr INCTP               ; drop what follows the quote
IQE2:    jsr TPCH
         beq ISDONE
         cmp #','
         beq ISDONE
         jsr INCTP
         jmp IQE2
ISDONE:  ldy #0
         lda CNT
         sta (SDST),y
         jmp INEXT
;  add the character A to the string and move TP
ISADD:   ldy CNT
         cpy #SMAX
         beq ISADD2              ; string full : the character is dropped
         iny
         sta (SDST),y
         inc CNT
ISADD2:  jmp INCTP

;  number to A ; MASK = 1 when other variables follow
INPNUM:  lda MASK
         sta IMORE
INPN1:   jsr INPFLD
         jsr PARSE
         jsr PEEKC               ; what follows the number
         beq INPOK
         cmp #','
         bne INPBAD
INPOK:   lda ERRFL
         bne INPBAD
         jmp INEXT
INPBAD:  lda #0
         sta ERRFL
         sta IHAVE
         ldy #MSGRE-MSGS
         jsr PRMSG
         jsr CRLF
         jmp INPN1

;  VAL : A = the number at the start of the string [PSRC], else 0
SVAL:    ldy #0
         lda (PSRC),y
         cmp #128
         bcc SVAL0
         lda #127
SVAL0:   sta SLEN2
         ldy #0
SVALC:   cpy SLEN2
         beq SVALE
         iny
         lda (PSRC),y
         sta INBUF-1,y
         jmp SVALC
SVALE:   lda #0
         sta INBUF,y
         lda #<INBUF
         sta TP
         lda #>INBUF
         sta TP+1
         jsr PARSE
         lda ERRFL
         beq SVALR
         lda #0
         sta ERRFL
         jmp ACLR
SVALR:   rts

;  read a line into INBUF, zero terminated, with echo
GETLINE: lda #0
         sta CNT
GLNEXT:  jsr CHIN
         cmp #CTRLC
         beq GLBRK
         cmp #CR
         beq GLEND
         cmp #8
         beq GLBACK
         cmp #127
         beq GLBACK
         cmp #'_'                 ; the rubout of the Apple 1 keyboard
         beq GLBACK
         cmp #SPACE
         bcc GLNEXT              ; other control characters
         ldy CNT
         cpy #127
         beq GLNEXT
         sta INBUF,y
         inc CNT
         jsr PUTC
         jmp GLNEXT
GLBRK:   jmp ERBRK
GLBACK:  lda CNT
         beq GLNEXT
         dec CNT
         lda #8
         jsr COUT
         lda #SPACE
         jsr COUT
         lda #8
         jsr COUT
         jmp GLNEXT
GLEND:   ldy CNT
         lda #0
         sta INBUF,y
         jmp CRLF

;----------------------------------------------------------------------
;  PARSE : text at TP -> A     [-]123[.456][E[+-]12]
;----------------------------------------------------------------------
PARSE:   jsr ACLR
         lda #63
         sta AEXP
         lda #0
         sta NSIG
         sta POINT
         sta SEEN
         jsr PEEKC
         cmp #'-'
         bne PALOOP
         lda #$80
         sta ASIGN
         jsr INCTP
         jsr PEEKC
PALOOP:  jsr TPCH
         cmp #'.'
         beq PADOT
         cmp #'E'
         beq PAEXP
         sec
         sbc #'0'
         cmp #10
         bcc PADIG
         jmp PAEND               ; not a digit
PADIG:   tax                     ; X = the digit
         lda #1
         sta SEEN
         lda NSIG
         bne PASIG
         txa
         bne PASIG
         lda POINT               ; leading zero
         beq PANEXT
         dec AEXP                ; 0.000x : exponent goes down
         jmp PANEXT
PASIG:   lda POINT
         bne PASTOR
         inc AEXP                ; integer digit : exponent goes up
PASTOR:  lda NSIG
         cmp #8
         bcs PANEXT              ; more than 8 digits : dropped
         clc
         adc #1
         sta NSIG
         tay
         txa
         sta AD,y
PANEXT:  jsr INCTP
         jmp PALOOP

PADOT:   lda POINT
         bne PAEND               ; second point
         lda #1
         sta POINT
         jmp PANEXT

PAEXP:   jsr INCTP
         lda #0
         sta ESIGN
         sta EVAL
         jsr TPCH
         cmp #'+'
         beq PAESGN
         cmp #'-'
         bne PAEDIG
         sta ESIGN
PAESGN:  jsr INCTP
PAEDIG:  jsr TPCH
         sec
         sbc #'0'
         cmp #10
         bcs PAEAPP
         tax                     ; X = the digit
         lda EVAL                ; EVAL = EVAL * 10 + digit
         cmp #7                  ; 7x would not fit : error
         bcc PAEMUL
         lda #7
PAEMUL:  sta PRTMP
         asl a
         asl a
         clc
         adc PRTMP               ; x5
         asl a                   ; x10
         stx PRTMP
         clc
         adc PRTMP
         sta EVAL
         cmp #65
         bcc PAENXT
         lda #1                  ; exponent too big
         sta ERRFL
         lda #0
         sta EVAL
PAENXT:  jsr INCTP
         jmp PAEDIG
PAEAPP:  lda ESIGN
         cmp #'-'
         beq PAENEG
         clc
         lda AEXP
         adc EVAL
         jmp PAEPUT
PAENEG:  sec
         lda AEXP
         sbc EVAL
PAEPUT:  sta AEXP

PAEND:   lda SEEN
         beq PANODIG
         jmp NORM
PANODIG: lda #1                  ; no digit at all
         sta ERRFL
         jmp ACLR

;  A = next non blank character at TP (Z set at the end of the text)
PEEKC:   jsr TPCH
         cmp #SPACE
         bne PKEND
         jsr INCTP
         jmp PEEKC
PKEND:   cmp #0
         rts
;<INPUT
;>VM
;----------------------------------------------------------------------
;  Virtual machine of the compact target (basc -t 6502p).
;  The program is a list of operations : one byte (index in VMTAB,
;  times 2) followed by the addresses of the operands.
;----------------------------------------------------------------------
VMLOOP:  ldy #0
         lda (PIP),y
         tax
         inc PIP
         bne VM1
         inc PIP+1
VM1:     lda VMTAB,x
         sta VJ
         lda VMTAB+1,x
         sta VJ+1
         jsr VMCALL
         jmp VMLOOP
VMCALL:  jmp (VJ)

;  TPA = the next address (or value) of the program
GETP:    ldy #0
         lda (PIP),y
         sta TPA
         iny
         lda (PIP),y
         sta TPA+1
         clc
         lda PIP
         adc #2
         sta PIP
         bcc GETP1
         inc PIP+1
GETP1:   rts
;  MASK = next byte
GETM:    ldy #0
         lda (PIP),y
         sta MASK
         inc PIP
         bne GETM1
         inc PIP+1
GETM1:   rts
;  operands : floats into A or B, integers into IA or IB
VFA:     jsr GETP
         jmp FLDA
VFB:     jsr GETP
         jmp FLDB
VFS:     jsr GETP
         jmp FSTA
VFBA:    jsr VFB
         jmp VFA
VIA:     jsr GETP
         ldy #0
         lda (TPA),y
         sta IA
         iny
         lda (TPA),y
         sta IA+1
         rts
VIB:     jsr GETP
         ldy #0
         lda (TPA),y
         sta IB
         iny
         lda (TPA),y
         sta IB+1
         rts
VIBA:    jsr VIB
         jmp VIA
VIS:     jsr GETP
         ldy #0
         lda IA
         sta (TPA),y
         iny
         lda IA+1
         sta (TPA),y
         rts
VSRC:    jsr GETP
         lda TPA
         sta PSRC
         lda TPA+1
         sta PSRC+1
         rts
VDST:    jsr GETP
         lda TPA
         sta PDST
         lda TPA+1
         sta PDST+1
         rts
;  arithmetic : b a d
HFADD:   jsr VFBA
         jsr FADD
         jmp VFS
HFSUB:   jsr VFBA
         jsr FSUB
         jmp VFS
HFMUL:   jsr VFBA
         jsr FMUL
         jmp VFS
HFDIV:   jsr VFBA
         jsr FDIV
         jmp VFS
HIADD:   jsr VIBA
         jsr IADD
         jmp VIS
HISUB:   jsr VIBA
         jsr ISUB
         jmp VIS
HIMUL:   jsr VIBA
         jsr IMUL
         jmp VIS
;  comparisons : mask b a d  (strings : mask a b d)
HFCMP:   jsr GETM
         jsr VFBA
         jsr FCMP
         jmp CMPEND
HICMP:   jsr GETM
         jsr VIBA
         jsr ICMP
         jmp CMPEND
HSCMP:   jsr GETM
         jsr VSRC
         jsr VDST
         jsr SCMP
CMPEND:  and MASK
         beq CMPEND1
         lda #$FF
CMPEND1: sta IA
         sta IA+1
         jmp VIS
HAND:    jsr VIBA
         lda IA
         and IB
         sta IA
         lda IA+1
         and IB+1
         sta IA+1
         jmp VIS
HOR:     jsr VIBA
         lda IA
         ora IB
         sta IA
         lda IA+1
         ora IB+1
         sta IA+1
         jmp VIS
HNOT:    jsr VIA
         lda IA
         eor #$FF
         sta IA
         lda IA+1
         eor #$FF
         sta IA+1
         jmp VIS
;  one operand : a d
HFNEG:   jsr VFA
         jsr FNEG
         jmp VFS
HINEG:   jsr VIA
         jsr INEG
         jmp VIS
HIABS:   jsr VIA
         jsr IABS
         jmp VIS
HISGN:   jsr VIA
         jsr ISGN
         jmp VIS
HITOF:   jsr VIA
         jsr ITOF
         jmp VFS
HFTOI:   jsr VFA
         jsr FTOI
         jmp VIS
;  moves : a d
HMOV4:   jsr VSRC
         jsr VDST
         ldx #4
         jmp BCOPY
HMOV2:   jsr VSRC
         jsr VDST
         ldx #2
         jmp BCOPY
HMOVS:   jsr VSRC
         jsr VDST
         jmp SCOPY
;  arrays : IDX1 i desc, IDX2 i j desc set EA ; then GETx d or PUTx v
HIDX2:   jsr VIA
         jsr VIB
         jmp IDX
HIDX1:   jsr VIA
IDX:     jsr GETP
         jmp ARRADR
EASRC:   lda EA
         sta PSRC
         lda EA+1
         sta PSRC+1
         rts
EADST:   lda EA
         sta PDST
         lda EA+1
         sta PDST+1
         rts
HGET4:   jsr VDST
         jsr EASRC
         ldx #4
         jmp BCOPY
HGET2:   jsr VDST
         jsr EASRC
         ldx #2
         jmp BCOPY
HGETS:   jsr VDST
         jsr EASRC
         jmp SCOPY
HPUT4:   jsr VSRC
         jsr EADST
         ldx #4
         jmp BCOPY
HPUT2:   jsr VSRC
         jsr EADST
         ldx #2
         jmp BCOPY
HPUTS:   jsr VSRC
         jsr EADST
         jmp SCOPY
;  strings
HAPP:    jsr VSRC
         jsr VDST
         jmp SAPP
HSUB:    jsr VSRC
         jsr VIA
         jsr VIB
         jsr VDST
         jmp SSUB
HRIGHT:  jsr VSRC
         jsr VIB
         jsr VDST
         jmp SRIGHT
HLEN:    jsr VSRC
         jsr SLENF
         jsr ITOF
         jmp VFS
HASC:    jsr VSRC
         jsr SASC
         jsr ITOF
         jmp VFS
HCHR:    jsr VIA
         jsr VDST
         jmp SCHR
HSTR:    jsr VFA
         jsr VDST
         jmp SSTR
HTRUNC:  jsr VFA
         jsr FTRUNC
         jmp VIS
;  control
HLINE:   jsr GETP
         lda TPA
         sta LINENO
         lda TPA+1
         sta LINENO+1
         rts
SETIP:   lda TPA
         sta PIP
         lda TPA+1
         sta PIP+1
         rts
HJMP:    jsr GETP
         jmp SETIP
HJZ:     jsr VIA
         jsr GETP
         lda IA
         ora IA+1
         beq SETIP
         rts
HJNZ:    jsr VIA
         jsr GETP
         lda IA
         ora IA+1
         bne SETIP
         rts
HBRK:    jmp CHKBRK
HGOSUB:  jsr GETP
         jsr GPUSH
         jmp SETIP
HRET:    jmp GRET
HEND:    jmp RTEND
;  PRINT
HPRF:    jsr VFA
         jmp PRFLT
HPRI:    jsr VIA
         jsr ITOF
         jmp PRFLT
HPRS:    jsr GETP
         jmp PRSTR
HTAB:    jmp PRTAB
HCOL:    jsr VIA
         jmp PRCOL
HNL:     jmp CRLF
;<VM
;>VMINPUT
HINP:    jsr GETP
         jsr PRSTR
         jmp INPBEG
HINB:    jmp INPBEG
HINF:    jsr GETM
         jsr INPNUM
         jmp VFS
HINI:    jsr GETM
         jsr INPNUM
         jsr FTOI
         jmp VIS
HINS:    jsr GETM
         jsr VDST
         jmp INPSTR
HVAL:    jsr VSRC
         jsr SVAL
         jmp VFS
;<VMINPUT
;>READ
;----------------------------------------------------------------------
;  READ and DATA. The items are strings, one after the other ; $FF
;  and an address : the next item is there ; $FE : no more items.
;----------------------------------------------------------------------
RESTOR:  lda #<DSTART
         sta DPTR
         lda #>DSTART
         sta DPTR+1
         rts

;  copy the next item to the string [PDST]
SREAD:   ldy #0
         lda (DPTR),y
         cmp #$FE
         beq ERDATA
         cmp #$FF
         bne SREAD1
         iny                     ; follow the link
         lda (DPTR),y
         tax
         iny
         lda (DPTR),y
         sta DPTR+1
         stx DPTR
         jmp SREAD
SREAD1:  lda DPTR
         sta PSRC
         lda DPTR+1
         sta PSRC+1
         lda (DPTR),y            ; DPTR = DPTR + length + 1
         sec
         adc DPTR
         sta DPTR
         bcc SREAD2
         inc DPTR+1
SREAD2:  jmp SCOPY
ERDATA:  ldy #MSGOD-MSGS
         jmp RTERR
;<READ
;>VMREAD
HREAD:   jsr VDST
         jmp SREAD
HRESTOR: jmp RESTOR
;<VMREAD
;>ZPMATH
;  variables of the mathematics (zero page)
         .zeropage
SEED:    .res 3
FRAC:    .res 3
ACC:     .res 3
DIGSAV:  .res 1
SQEXP:   .res 1
SQPOS:   .res 1
SQDIG:   .res 1
PCOUNT:  .res 1
PNEG:    .res 1
PBASE:   .res 4
PRES:    .res 4
QD:      .res 14
REMD:    .res 9
ROOT:    .res 9
TD:      .res 9
;  trigonometry, logarithms : codes of the functions
FSIN     = $98
FCOS     = $99
FTAN     = $9A
FATN     = $9B
FLOG     = $9C
FEXP     = $9D
;  offsets of the 18 digit work registers in WREG
WX       = 0
WY       = 18
WT       = 36
WS       = 54
WR       = 72
WU       = 90
WMA      = 108                   ; used by WMUL and WDIV
WZ       = 126
WPB:     .res 2                  ; pointer to a constant of a table
WTMP:    .res 1
WN:      .res 1
WI:      .res 1
WMO:     .res 1                  ; WMUL, WDIV
WMI:     .res 1
WMC:     .res 1
WDST:    .res 1
MRET:    .res 1                  ; 0 : function, 1, 2 : used by ^
MJ:      .res 1
MK:      .res 1
MQ:      .res 1                  ; quadrant
MSC:     .res 1                  ; 0 : sine series, 1 : cosine
MD:      .res 1
MNEG:    .res 1
MINV:    .res 1
MPASS:   .res 1
MNJ      = TD                    ; 6 counts, SQR is not running
MPEXP    = QD                    ; ^ : the exponent, 4 bytes
;<ZPMATH
;>VMMATH
HPOW:    jsr VFBA
         jsr RPOW
         jmp VFS
HABS:    jsr VFA
         lda #0
         sta ASIGN
         jmp VFS
HSGN:    jsr VFA
         jsr FNSGN
         jmp VFS
HINT:    jsr VFA
         jsr FNINT
         jmp VFS
HROUND:  jsr VFA
         jsr FNROUND
         jmp VFS
HSQR:    jsr VFA
         jsr FNSQR
         jmp VFS
HRND:    jsr VFA
         jsr FNRND
         jmp VFS
HSIN:    jsr VFA
         lda #FSIN
         jmp HMATH
HCOS:    jsr VFA
         lda #FCOS
         jmp HMATH
HTAN:    jsr VFA
         lda #FTAN
         jmp HMATH
HATN:    jsr VFA
         lda #FATN
         jmp HMATH
HLOG:    jsr VFA
         lda #FLOG
         jmp HMATH
HEXP:    jsr VFA
         lda #FEXP
HMATH:   sta FCODE
         jsr MATHFN
         jmp VFS
;<VMMATH
;>MATH
;----------------------------------------------------------------------
;  Mathematics
;----------------------------------------------------------------------
;  INT : the digits after the point are dropped (INT(-8.54) = -8)
FNINT:   lda AEXP
         cmp #64
         bcc INTZERO             ; smaller than 1
         cmp #69
         bcs INTRET              ; no digit after the point
         sec
         sbc #62                 ; first digit to drop
         tax
         lda #0
INTCLR:  sta AD,x
         inx
         cpx #9
         bne INTCLR
INTRET:  rts
INTZERO: jmp ACLR

;  ROUND : nearest integer, a half goes away from zero
;  (add 0.5 with the sign of X, then drop the decimals)
FNROUND: lda AEXP
         cmp #69
         bcs INTRET              ; already an integer
         jsr ATOB                ; B = X
         lda ASIGN               ; packed 0.5 with the sign of X
         ora #$3F
         sta PNUM
         lda #$50
         sta PNUM+1
         lda #0
         sta PNUM+2
         sta PNUM+3
         jsr UNPACK
         jsr FADD
         jmp FNINT

;  SGN : -1, 0 or 1
FNSGN:   lda AD+1
         beq SGNRET              ; A is zero
         lda ASIGN
         pha
         jsr ACLR
         lda #1
         sta AD+1
         lda #64
         sta AEXP
         pla
         sta ASIGN
SGNRET:  rts

;  SQR : exact square root, one digit at a time.
;  The digits of X are taken two by two ; for each pair the odd
;  numbers 20*ROOT+1, 20*ROOT+3 ... are subtracted from the remainder,
;  the number of subtractions is the next digit of the root.
FNSQR:   lda AD+1
         beq SGNRET              ; SQR(0) = 0
         lda ASIGN
         beq SQ1
         jmp ERVAL               ; negative
SQ1:     ldx #14                 ; clear the pairs
         lda #0
SQCLQ:   sta QD-1,x
         dex
         bne SQCLQ
         ldx #9                  ; clear remainder and root
SQCLR:   sta REMD-1,x
         sta ROOT-1,x
         dex
         bne SQCLR
         lda AEXP                ; odd exponent : first pair is D1 D2
         and #1                  ; even exponent : it is 0 D1
         beq SQEVEN
         ldx #0
SQODD1:  lda AD+1,x
         sta QD,x
         inx
         cpx #6
         bne SQODD1
         jmp SQEXPO
SQEVEN:  ldx #1
SQEVN1:  lda AD,x
         sta QD,x
         inx
         cpx #7
         bne SQEVN1
SQEXPO:  lda AEXP                ; exponent of the root : half of it
         clc
         adc #64
         and #$FE
         lsr a
         sta SQEXP
         lda #0
         sta SQPOS               ; position of the pair
;        REM = REM * 100 + pair
SQPAIR:  ldx #0
SQSHR:   lda REMD+2,x
         sta REMD,x
         inx
         cpx #7
         bne SQSHR
         ldx SQPOS
         lda QD,x
         sta REMD+7
         lda QD+1,x
         sta REMD+8
;        T = 20 * ROOT + 1
         ldx #9
         clc
SQDBL:   lda ROOT-1,x
         adc ROOT-1,x            ; the carry of the digit on the right comes in
         cmp #10
         bcc SQDBLP
         sbc #10
SQDBLP:  sta TD-1,x
         dex
         bne SQDBL
         ldx #0
SQSHT:   lda TD+1,x
         sta TD,x
         inx
         cpx #8
         bne SQSHT
         lda #1
         sta TD+8
         lda #0                  ; the next digit of the root
         sta SQDIG
SQCMP:   ldx #0                  ; REM >= T ?
SQCLP:   lda REMD,x
         cmp TD,x
         bne SQNE
         inx
         cpx #9
         bne SQCLP
         beq SQSUB
SQNE:    bcc SQSTOP
SQSUB:   ldx #9                  ; REM = REM - T
         sec
SQSLP:   lda REMD-1,x
         sbc TD-1,x
         bcs SQSPUT
         adc #10
         clc
SQSPUT:  sta REMD-1,x
         dex
         bne SQSLP
         ldx #8                  ; T = T + 2
         lda TD+8
         clc
         adc #2
SQINC:   cmp #10
         bcc SQINCE
         sbc #10
         sta TD,x
         dex
         lda TD,x
         clc
         adc #1
         jmp SQINC
SQINCE:  sta TD,x
         inc SQDIG
         jmp SQCMP
SQSTOP:  ldx #0                  ; ROOT = ROOT * 10 + digit
SQSHP:   lda ROOT+1,x
         sta ROOT,x
         inx
         cpx #8
         bne SQSHP
         lda SQDIG
         sta ROOT+8
         lda SQPOS
         clc
         adc #2
         sta SQPOS
         cmp #14                 ; 7 digits : one more for the rounding
         beq SQDONE
         jmp SQPAIR
SQDONE:  jsr ACLR
         ldx #1
SQRES:   lda ROOT+1,x
         sta AD,x
         inx
         cpx #8
         bne SQRES
         lda SQEXP
         sta AEXP
         jmp NORM

;  RND(x) : 0 <= result < 1. A negative x first sets the seed.
;  SEED = SEED * $010101 + $276D3B (modulo 2 power 24), high byte first
FNRND:   lda ASIGN
         beq RNDNEXT
         jsr PACK
         lda PNUM+1
         sta SEED
         lda PNUM+2
         sta SEED+1
         lda PNUM+3
         sta SEED+2
RNDNEXT: clc                     ; high byte += middle + low
         lda SEED
         adc SEED+1
         clc
         adc SEED+2
         sta SEED
         lda SEED+1              ; middle += low
         clc
         adc SEED+2
         sta SEED+1
         lda SEED
         adc #0
         sta SEED
         lda SEED+2              ; add the constant
         clc
         adc #$3B
         sta SEED+2
         lda SEED+1
         adc #$6D
         sta SEED+1
         lda SEED
         adc #$27
         sta SEED
;        6 decimal digits of SEED / 2 power 24
         lda SEED
         sta FRAC
         lda SEED+1
         sta FRAC+1
         lda SEED+2
         sta FRAC+2
         jsr ACLR
         lda #1                  ; digit index
         sta PIDX
RNDDIG:  lda #0                  ; ACC = FRAC * 10, DIGSAV = overflow
         sta ACC
         sta ACC+1
         sta ACC+2
         sta DIGSAV
         lda #10
         sta COUNT
RNDADD:  clc
         lda ACC+2
         adc FRAC+2
         sta ACC+2
         lda ACC+1
         adc FRAC+1
         sta ACC+1
         lda ACC
         adc FRAC
         sta ACC
         bcc RNDNOC
         inc DIGSAV
RNDNOC:  dec COUNT
         bne RNDADD
         lda ACC
         sta FRAC
         lda ACC+1
         sta FRAC+1
         lda ACC+2
         sta FRAC+2
         ldx PIDX
         lda DIGSAV
         sta AD,x
         inc PIDX
         lda PIDX
         cmp #7
         bne RNDDIG
         lda #63
         sta AEXP
         jmp NORM

;  A ^ B : the exponent must be an integer
RPOW:    lda #0
         sta PCOUNT
         sta PNEG
         lda BD+1
         beq PWGO                ; B = 0 : the result is 1
         lda BEXP
         cmp #64
         bcc POWF                ; smaller than 1
         cmp #70
         bcs PWINT               ; no digit after the point
         sec
         sbc #62                 ; first digit after the point
         tax
PWSCAN:  lda BD,x
         bne POWF                ; not an integer
         inx
         cpx #9
         bne PWSCAN
PWINT:   lda BEXP
         cmp #67
         bcs PWERR               ; more than 3 digits
         sec
         sbc #63                 ; number of integer digits
         sta PINT
         ldx #1
PWDIG:   lda PCOUNT              ; PCOUNT = PCOUNT * 10 + digit
         cmp #26
         bcs PWERR
         sta PRTMP
         asl a
         asl a
         clc
         adc PRTMP               ; x5
         asl a                   ; x10
         clc
         adc BD,x
         sta PCOUNT
         inx
         dec PINT
         bne PWDIG
PWFRAC:  cpx #9                  ; no digit may follow
         beq PWSIGN
         lda BD,x
         bne PWVAL
         inx
         jmp PWFRAC
PWVAL:   jmp ERVAL
PWERR:   jmp ERMATH
POWF:    jmp POWFX               ; not an integer exponent
PWSIGN:  lda BSIGN
         sta PNEG
PWGO:    jsr PACK                ; keep the base
         ldx #4
PWKEEP:  lda PNUM-1,x
         sta PBASE-1,x
         dex
         bne PWKEEP
         jsr PWONE               ; A = 1
         jsr PWSAVE
PWLOOP:  lda PCOUNT
         beq PWDONE
         dec PCOUNT
         ldx #4
PWB:     lda PBASE-1,x
         sta PNUM-1,x
         dex
         bne PWB
         jsr UNPACK
         jsr ATOB                ; B = base
         jsr PWLOAD              ; A = result
         jsr FMUL
         lda ERRFL
         bne PWERR
         jsr PWSAVE
         jmp PWLOOP
PWDONE:  lda PNEG
         beq PWRES
         jsr PWLOAD              ; 1 / result
         jsr ATOB
         jsr PWONE
         jmp FDIV
PWRES:   jmp PWLOAD

PWONE:   jsr ACLR
         lda #1
         sta AD+1
         lda #64
         sta AEXP
         rts
PWSAVE:  jsr PACK
         ldx #4
PWSV:    lda PNUM-1,x
         sta PRES-1,x
         dex
         bne PWSV
         rts
PWLOAD:  ldx #4
PWLD:    lda PRES-1,x
         sta PNUM-1,x
         dex
         bne PWLD
         jmp UNPACK
;----------------------------------------------------------------------
;  18 digit registers : WREG holds 8 numbers, WX ... WZ are the offsets.
;  The digit 0 is the most significant. The register A is given in Y,
;  the register B (or the offset in a table) in X ; both are offsets
;  in WREG. The digits are read and written with LDA WREG,X and
;  STA WREG,Y.
;----------------------------------------------------------------------
         .segment "BSS"
WREG:    .res 144
         .segment "CODE"

;  A = 0
WCLR:    tya
         clc
         adc #17
         tay                     ; the last digit
         ldx #18
         lda #0
WCLRL:   sta WREG,y
         dey
         dex
         bne WCLRL
         rts

;  A = B
WCPY:    lda #18
         sta WI
WCPYL:   lda WREG,x
         sta WREG,y
         inx
         iny
         dec WI
         bne WCPYL
         rts

;  A = A + B
WADD:    tya
         clc
         adc #17
         tay
         txa
         clc
         adc #17
         tax
         lda #18
         sta WI
         clc
WADDL:   lda WREG,y
         adc WREG,x
         cmp #10
         bcc WADDS
         sbc #10
WADDS:   sta WREG,y
         dey
         dex
         dec WI
         bne WADDL
         rts

;  A = A - B (A >= B)
WSUB:    tya
         clc
         adc #17
         tay
         txa
         clc
         adc #17
         tax
         lda #18
         sta WI
         sec
WSUBL:   lda WREG,y
         sbc WREG,x
         bcs WSUBS
         adc #10
         clc
WSUBS:   sta WREG,y
         dey
         dex
         dec WI
         bne WSUBL
         rts

;  compare A with B, as CMP does : carry clear lower, Z equal, else higher
WCMP:    lda #18
         sta WI
WCMPL:   lda WREG,y
         cmp WREG,x
         bne WCMPR
         iny
         inx
         dec WI
         bne WCMPL
WCMPR:   rts

;  Z = 1 when A = 0
WTSTZ:   ldx #18
WTSTL:   lda WREG,y
         bne WTSTR
         iny
         dex
         bne WTSTL
WTSTR:   rts

;  A = B shifted WN places to the right (A may be B)
WSHR:    tya
         clc
         adc #17
         tay
         txa
         clc
         adc #17
         sec
         sbc WN
         tax
         lda #18
         sec
         sbc WN
         sta WI
WSHRL:   lda WREG,x
         sta WREG,y
         dey
         dex
         dec WI
         bne WSHRL
         ldx WN
         beq WSHRX
         lda #0
WSHRZ:   sta WREG,y
         dey
         dex
         bne WSHRZ
WSHRX:   rts

;  A = A * 10
WSHL:    ldx #17
WSHLL:   lda WREG+1,y
         sta WREG,y
         iny
         dex
         bne WSHLL
         lda #0
         sta WREG,y
         rts

;  A = A / WN, WN from 1 to 25
WDIVI:   lda #18
         sta WI
         ldx #0                  ; remainder
WDVL:    txa                     ; remainder * 10 + digit
         asl a
         sta WTMP
         asl a
         asl a
         clc
         adc WTMP
         clc
         adc WREG,y
         ldx #0                  ; quotient digit
WDVS:    cmp WN
         bcc WDVP
         sbc WN
         inx
         jmp WDVS
WDVP:    sta WTMP
         txa
         sta WREG,y
         ldx WTMP
         iny
         dec WI
         bne WDVL
         rts

;  A = A * B, B < 10 : 13 digits of the multiplier
WMUL:    sty WDST
         stx WMO
         ldy #WMA                ; multiplicand
         ldx WDST
         jsr WCPY
         ldy WDST
         jsr WCLR
         lda #1
         sta WN
         lda #17                 ; digit of the multiplier
         sta WMI
WMULD:   ldy WDST                ; product = product / 10
         ldx WDST
         jsr WSHR
         lda WMO
         clc
         adc WMI
         tax
         lda WREG,x
         sta WMC
WMULR:   lda WMC
         beq WMULN
         dec WMC
         ldy WDST
         ldx #WMA
         jsr WADD
         jmp WMULR
WMULN:   dec WMI
         lda WMI
         cmp #4                  ; the units digit is number 5
         bne WMULD
         rts

;  A = A / B, the quotient must be less than 10
WDIV:    sty WDST
         stx WMO
         ldy #WMA                ; quotient
         jsr WCLR
         lda #5
         sta WMI
WDIVD:   lda #0
         sta WMC
WDIVS:   ldy WDST
         ldx WMO
         jsr WCMP
         bcc WDIVN
         ldy WDST
         ldx WMO
         jsr WSUB
         inc WMC
         jmp WDIVS
WDIVN:   lda #WMA
         clc
         adc WMI
         tax
         lda WMC
         sta WREG,x
         ldy WDST
         jsr WSHL
         inc WMI
         lda WMI
         cmp #18
         bne WDIVD
         ldy WDST
         ldx #WMA
         jmp WCPY

;  A = constant at offset X of LNTAB, ATTAB, TPTAB
WLDLN:   lda #<LNTAB
         sta WPB
         lda #>LNTAB
         jmp WLDT
WLDAT:   lda #<ATTAB
         sta WPB
         lda #>ATTAB
         jmp WLDT
WLDTP:   lda #<TPTAB
         sta WPB
         lda #>TPTAB
WLDT:    sta WPB+1
         txa
         clc
         adc WPB
         sta WPB
         bcc WLDT1
         inc WPB+1
WLDT1:   tya
         tax
         ldy #0
WLDL:    lda (WPB),y
         sta WREG,x
         inx
         iny
         cpy #18
         bne WLDL
         rts

;  X = 18 * MJ
MUL18:   lda MJ
         asl a
         sta WTMP
         asl a
         asl a
         asl a
         clc
         adc WTMP
         tax
         rts

;  Y = the register A, A = |A|, A < 1E6
FTOW:    sty WDST
         jsr WCLR
         lda #68                 ; WN + k = place of the digit k
         sec
         sbc AEXP
         sta WN
         ldx #1
FTOWL:   txa
         clc
         adc WN
         cmp #18                 ; outside : too small
         bcs FTOWN
         clc
         adc WDST
         tay
         lda AD,x
         sta WREG,y
FTOWN:   inx
         cpx #7
         bne FTOWL
         rts

;  A = register Y, rounded to 6 digits, positive
WTOF:    sty WDST
         jsr ACLR
         lda #0                  ; first non zero digit
         sta WN
WTOFS:   lda WN
         clc
         adc WDST
         tax
         lda WREG,x
         bne WTOFF
         inc WN
         lda WN
         cmp #18
         bne WTOFS
         rts                     ; zero
WTOFF:   lda #69
         sec
         sbc WN
         sta AEXP
         ldx #1                  ; 6 digits and one to round
WTOFC:   txa
         clc
         adc WN
         sec
         sbc #1
         cmp #18
         bcs WTOFE
         clc
         adc WDST
         tay
         lda WREG,y
         sta AD,x
WTOFE:   inx
         cpx #8
         bne WTOFC
         jmp NORM

;  the argument is in A
MATHFN:  lda #0
         sta MRET
         sta MPASS
         lda ASIGN
         sta MNEG
         lda FCODE
         cmp #FEXP
         bne MF1
         jmp MEXP
MF1:     cmp #FLOG
         bne MF2
         jmp MLOG
MF2:     cmp #FCOS
         beq MCOS
;        SIN TAN ATN : x itself when it is very small
         lda AD+1
         bne MF3
         rts
MF3:     lda AEXP
         cmp #61
         bcs MF4
         rts
MF4:     lda FCODE
         cmp #FATN
         bne MTRIG
         jmp MATN

MCOS:    lda AD+1
         beq MONE
         lda AEXP
         cmp #61
         bcs MTRIG
MONE:    jmp PWONE

;  WX = |x| modulo 2 pi, then the quadrant
MTRIG:   lda AEXP
         cmp #70                 ; 1000000 and more : no digit left
         bcc MTR1
         jmp ERVAL
MTR1:    ldy #WX
         jsr FTOW
         lda #4                  ; 2 pi * 10000, then * 1000 ...
         sta MK
MRED:    ldy #WT
         ldx MK
         jsr WLDTP
MREDS:   ldy #WX
         ldx #WT
         jsr WCMP
         bcc MREDN
         ldy #WX
         ldx #WT
         jsr WSUB
         jmp MREDS
MREDN:   dec MK
         bpl MRED
         ldy #WT                 ; pi / 2
         ldx #108
         jsr WLDAT
         lda #0
         sta MQ
MQUAD:   ldy #WX
         ldx #WT
         jsr WCMP
         bcc MQDONE
         ldy #WX
         ldx #WT
         jsr WSUB
         inc MQ
         jmp MQUAD
MQDONE:  lda FCODE               ; COS(x) = SIN(x + pi / 2)
         cmp #FCOS
         bne MOCT
         inc MQ
         lda #0                  ; and COS(-x) = COS(x)
         sta MNEG
MOCT:    lda MQ                  ; in the odd quadrants SIN <-> COS
         and #1
         sta MSC                 ; series used : 0 sine, 1 cosine
         ldy #WT                 ; above pi / 4 : use pi / 2 - x
         ldx #0
         jsr WLDAT               ; pi / 4
         ldy #WX
         ldx #WT
         jsr WCMP
         bcc MSIGN
         beq MSIGN
         ldy #WT
         ldx #108
         jsr WLDAT
         ldy #WT
         ldx #WX
         jsr WSUB
         ldy #WX
         ldx #WT
         jsr WCPY
         lda MSC
         eor #1
         sta MSC
MSIGN:   ldy #WR                 ; WR = x
         ldx #WX
         jsr WCPY
         ldy #WU                 ; WU = x * x
         ldx #WX
         jsr WCPY
         ldy #WU
         ldx #WR
         jsr WMUL
;        sine, cosine : negative in the quadrants 2 and 3
;        tangent      : negative in the quadrants 1 and 3
         lda MQ
         and #2
         sta WTMP
         lda FCODE
         cmp #FTAN
         bne MSNEG
         lda MQ
         and #1
         sta WTMP
MSNEG:   lda WTMP
         beq MSER
         lda MNEG
         eor #$80
         sta MNEG
;        WS = sum, WT = term of the series
MSER:    lda MSC
         beq MSSIN
         ldy #WT                 ; cosine : first term 1
         jsr WCLR
         lda #1
         sta WREG+WT+5
         lda #1                  ; then / (1 * 2), / (3 * 4) ...
         jmp MSGO
MSSIN:   ldy #WT                 ; sine : first term x
         ldx #WR
         jsr WCPY
         lda #2                  ; then / (2 * 3), / (4 * 5) ...
MSGO:    sta MD
         ldy #WS
         ldx #WT
         jsr WCPY
         lda #0                  ; 0 : subtract the next term
         sta MK
MSLOOP:  ldy #WT
         ldx #WU
         jsr WMUL
         lda MD
         sta WN
         ldy #WT
         jsr WDIVI
         lda MD
         clc
         adc #1
         sta WN
         ldy #WT
         jsr WDIVI
         ldy #WT
         jsr WTSTZ
         beq MSEND
         ldy #WS
         ldx #WT
         lda MK
         bne MSADD
         jsr WSUB
         jmp MSNEXT
MSADD:   jsr WADD
MSNEXT:  lda MK
         eor #1
         sta MK
         lda MD
         clc
         adc #2
         sta MD
         jmp MSLOOP
MSEND:   lda FCODE
         cmp #FTAN
         beq MTAN
         ldy #WS
         jsr WTOF
         jmp MFIN
;        TAN : first the sine or cosine of the denominator
MTAN:    lda MPASS
         bne MTAN2
         lda #1
         sta MPASS
         ldy #WZ                 ; keep the first one
         ldx #WS
         jsr WCPY
         lda MSC                 ; and compute the other one
         eor #1
         sta MSC
         jmp MSER
;        WZ = the series asked first, WS = the other one
MTAN2:   ldy #WS
         jsr WTOF
         jsr ATOB                ; B = divisor
         ldy #WZ
         jsr WTOF
         jsr FDIV
         lda ERRFL
         bne MTERR
         jmp MFIN
MTERR:   jmp ERMATH

;        give A the sign MNEG, unless it is zero
MFIN:    lda AD+1
         beq MFRET
         lda MNEG
         sta ASIGN
MFRET:   rts

;  ATN : rotate (WX, WY) = (1, x) down to angle 0, sum the angles
MATN:    lda #0
         sta MINV
         sta ASIGN
         lda AEXP
         cmp #64
         bcc MATSM
         jsr ATOB                ; x >= 1 : use 1 / x
         jsr PWONE
         jsr FDIV
         lda #1
         sta MINV
MATSM:   ldy #WY
         jsr FTOW
         ldy #WX
         jsr WCLR
         lda #1
         sta WREG+WX+5
         ldy #WS                 ; the angle
         jsr WCLR
         lda #0
         sta MJ
MATJ:    lda MJ                  ; WT = X * 10^-j
         sta WN
         ldy #WT
         ldx #WX
         jsr WSHR
         ldy #WY
         ldx #WT
         jsr WCMP
         bcc MATNX
         lda MJ                  ; WU = Y * 10^-j
         sta WN
         ldy #WU
         ldx #WY
         jsr WSHR
         ldy #WY
         ldx #WT
         jsr WSUB
         ldy #WX
         ldx #WU
         jsr WADD
         jsr MUL18               ; angle = angle + atan(10^-j)
         ldy #WT
         jsr WLDAT
         ldy #WS
         ldx #WT
         jsr WADD
         jmp MATJ
MATNX:   inc MJ
         lda MJ
         cmp #6
         beq MATEND
         jmp MATJ
MATEND:  ldy #WY                 ; what is left is Y / X
         ldx #WX
         jsr WDIV
         ldy #WS
         ldx #WY
         jsr WADD
         lda MINV
         beq MATOUT
         ldy #WT                 ; pi / 2 - angle
         ldx #108
         jsr WLDAT
         ldy #WT
         ldx #WS
         jsr WSUB
         ldy #WS
         ldx #WT
         jsr WCPY
MATOUT:  ldy #WS
         jsr WTOF
         jmp MFIN

;  LOG : x = m * 10^e. m is multiplied by (1 + 10^-j) up to 10
MLOG:    lda AD+1
         bne ML1
         jmp ERVAL
ML1:     lda ASIGN
         beq ML2
         jmp ERVAL
ML2:     lda AEXP
         sta MQ                  ; e + 64
         lda #64                 ; A = m
         sta AEXP
         ldy #WY
         jsr FTOW
         ldy #WS                 ; ln m = 0 when m = 1
         jsr WCLR
         ldy #WT
         jsr WCLR
         lda #1
         sta WREG+WT+5
         ldy #WY
         ldx #WT
         jsr WCMP
         bne ML3
         jmp MLEXP
ML3:     ldy #WS                 ; WS = ln 10
         ldx #108
         jsr WLDLN
         ldy #WZ                 ; WZ = 10
         jsr WCLR
         lda #1
         sta WREG+WZ+4
         lda #0
         sta MJ
MLJ:     lda MJ                  ; WT = y * (1 + 10^-j)
         sta WN
         ldy #WT
         ldx #WY
         jsr WSHR
         ldy #WT
         ldx #WY
         jsr WADD
         ldy #WT
         ldx #WZ
         jsr WCMP
         beq MLOK
         bcs MLNX
MLOK:    ldy #WY
         ldx #WT
         jsr WCPY
         jsr MUL18
         ldy #WT
         jsr WLDLN
         ldy #WS
         ldx #WT
         jsr WSUB
         jmp MLJ
MLNX:    inc MJ
         lda MJ
         cmp #6
         beq MLREST
         jmp MLJ
MLREST:  ldy #WZ                 ; what is left : (10 - y) / 10
         ldx #WY
         jsr WSUB
         lda #1
         sta WN
         ldy #WZ
         ldx #WZ
         jsr WSHR
         ldy #WS
         ldx #WZ
         jsr WSUB
;        add e * ln 10
MLEXP:   ldy #WT
         ldx #108
         jsr WLDLN
         ldy #WX                 ; |e| * ln 10
         jsr WCLR
         lda #0
         sta MNEG
         lda MQ
         sec
         sbc #64
         sta MK
         lda MQ
         cmp #64
         bcs MLEMUL
         lda #64
         sec
         sbc MQ
         sta MK
         lda #$80
         sta MNEG
MLEMUL:  lda MK
         beq MLESUM
         dec MK
         ldy #WX
         ldx #WT
         jsr WADD
         jmp MLEMUL
MLESUM:  lda MNEG
         bne MLENEG
         ldy #WS
         ldx #WX
         jsr WADD
         jmp MLOUT
MLENEG:  ldy #WX                 ; - (|e| * ln 10 - ln m)
         ldx #WS
         jsr WSUB
         ldy #WS
         ldx #WX
         jsr WCPY
MLOUT:   lda MRET
         cmp #1
         beq PWMUL
         ldy #WS
         jsr WTOF
         jmp MFIN

;  ^ : WS = |LOG(A)|, with all its digits. WX = WS * |B|
PWMUL:   ldx #4
PWM2:    lda MPEXP-1,x
         sta PNUM-1,x
         dex
         bne PWM2
         jsr UNPACK              ; A = B
         lda ASIGN
         eor MNEG
         sta MNEG                ; sign of the product
         lda AEXP
         sta MK
         ldy #WX
         jsr WCLR
PWMUP:   lda MK                  ; WS = WS * 10^e
         cmp #65
         bcc PWMDN
         sec
         sbc #1
         sta MK
         lda WREG+WS             ; no room left : too big anyway
         beq PWMUP2
         jmp MEBIG
PWMUP2:  ldy #WS
         jsr WSHL
         jmp PWMUP
PWMDN:   lda MK
         cmp #64
         bcs PWMGO
         clc
         adc #1
         sta MK
         lda #1
         sta WN
         ldy #WS
         ldx #WS
         jsr WSHR
         jmp PWMDN
PWMGO:   lda #1                  ; the 6 digits of B
         sta MJ
PWMDIG:  ldx MJ
         lda AD,x
         sta MK
PWMADD:  lda MK
         beq PWMNX
         dec MK
         ldy #WX
         ldx #WS
         jsr WADD
         jmp PWMADD
PWMNX:   lda #1
         sta WN
         ldy #WS
         ldx #WS
         jsr WSHR
         inc MJ
         lda MJ
         cmp #7
         bne PWMDIG
         lda #2
         sta MRET
         lda WREG+WX             ; 1000 and more
         ora WREG+WX+1
         ora WREG+WX+2
         beq MEXPW
         jmp MEBIG

;  EXP : |x| = k * ln 10 + r
MEXP:    lda AD+1
         bne MEXP1
         jmp MEONE
MEXP1:   lda AEXP
         cmp #67
         bcc MEXP2
         jmp MEBIG               ; 1000 and more
MEXP2:   ldy #WX
         jsr FTOW
MEXPW:   ldy #WT                 ; 100 * ln 10
         ldx #108
         jsr WLDLN
         ldy #WT
         jsr WSHL
         ldy #WT
         jsr WSHL
         lda #0
         sta MK                  ; k
         sta MJ                  ; 0, 1, 2 : hundreds, tens, units
MEKS:    ldy #WX
         ldx #WT
         jsr WCMP
         bcc MEKN
         ldy #WX
         ldx #WT
         jsr WSUB
         lda MJ
         beq MEK100
         cmp #1
         beq MEK10
         lda #1
         jmp MEKADD
MEK100:  lda #100
         jmp MEKADD
MEK10:   lda #10
MEKADD:  clc
         adc MK
         sta MK
         cmp #151
         bcs MEKBIG
         jmp MEKS
MEKBIG:  jmp MEBIG
MEKN:    lda #1
         sta WN
         ldy #WT
         ldx #WT
         jsr WSHR
         inc MJ
         lda MJ
         cmp #3
         bne MEKS
         lda MNEG                ; e^-x = 10^-(k+1) * e^(ln 10 - r)
         beq MEDIG
         ldy #WX
         jsr WTSTZ
         beq MEDIG
         inc MK
         ldy #WT
         ldx #108
         jsr WLDLN
         ldy #WT
         ldx #WX
         jsr WSUB
         ldy #WX
         ldx #WT
         jsr WCPY
;        r = sum of nj * ln(1 + 10^-j) + rest
MEDIG:   lda #0
         sta MJ
MEDJ:    ldx MJ
         lda #0
         sta MNJ,x
         jsr MUL18
         ldy #WT
         jsr WLDLN
MEDS:    ldy #WX
         ldx #WT
         jsr WCMP
         bcc MEDN
         ldy #WX
         ldx #WT
         jsr WSUB
         ldx MJ
         inc MNJ,x
         jmp MEDS
MEDN:    inc MJ
         lda MJ
         cmp #6
         bne MEDJ
         lda WREG+WX+5           ; y = 1 + rest
         clc
         adc #1
         sta WREG+WX+5
         lda #0
         sta MJ
MEMJ:    ldx MJ                  ; then y = y * (1 + 10^-j), nj times
         lda MNJ,x
         beq MEMN
         sec
         sbc #1
         sta MNJ,x
         lda MJ
         sta WN
         ldy #WT
         ldx #WX
         jsr WSHR
         ldy #WX
         ldx #WT
         jsr WADD
         jmp MEMJ
MEMN:    inc MJ
         lda MJ
         cmp #6
         bne MEMJ
         ldy #WX
         jsr WTOF
;        add k to the exponent, or subtract it
         lda MNEG
         beq MEPOS
         lda AEXP
         cmp MK
         bcc MEZERO
         sec
         sbc MK
         sta AEXP
         rts
MEPOS:   lda MK
         cmp #65
         bcs MEERR
         clc
         adc AEXP
         cmp #128
         bcs MEERR
         sta AEXP
         rts
MEERR:   jmp ERMATH
MEBIG:   lda MNEG
         bne MEZERO
         jmp ERMATH
MEZERO:  jmp ACLR
MEONE:   jmp PWONE

;  A ^ B with B not an integer : EXP(B * LOG(A)), A must be positive
POWFX:   lda AD+1
         bne POWF1
         lda BSIGN               ; 0 ^ B = 0 for B > 0
         bne POWFV
         rts
POWFV:   jmp ERVAL
POWF1:   lda ASIGN
         bne POWFV
         jsr PACK                ; keep A
         ldx #4
POWF2:   lda PNUM-1,x
         sta PBASE-1,x
         dex
         bne POWF2
         jsr BTOA
         jsr PACK                ; keep B
         ldx #4
POWF3:   lda PNUM-1,x
         sta MPEXP-1,x
         dex
         bne POWF3
         ldx #4
POWF4:   lda PBASE-1,x
         sta PNUM-1,x
         dex
         bne POWF4
         jsr UNPACK
         lda #1
         sta MRET
         jmp MLOG

;  ln(1 + 10^-0), ... ln(1 + 10^-5), ln 10
LNTAB:   .byte 0,0,0,0,0,0,6,9,3,1,4,7,1,8,0,5,6,0
         .byte 0,0,0,0,0,0,0,9,5,3,1,0,1,7,9,8,0,4
         .byte 0,0,0,0,0,0,0,0,9,9,5,0,3,3,0,8,5,3
         .byte 0,0,0,0,0,0,0,0,0,9,9,9,5,0,0,3,3,3
         .byte 0,0,0,0,0,0,0,0,0,0,9,9,9,9,5,0,0,0
         .byte 0,0,0,0,0,0,0,0,0,0,0,9,9,9,9,9,5,0
         .byte 0,0,0,0,0,2,3,0,2,5,8,5,0,9,2,9,9,4
;  atan(10^-0), ... atan(10^-5), pi / 2
ATTAB:   .byte 0,0,0,0,0,0,7,8,5,3,9,8,1,6,3,3,9,7
         .byte 0,0,0,0,0,0,0,9,9,6,6,8,6,5,2,4,9,1
         .byte 0,0,0,0,0,0,0,0,9,9,9,9,6,6,6,6,8,7
         .byte 0,0,0,0,0,0,0,0,0,9,9,9,9,9,9,6,6,7
         .byte 0,0,0,0,0,0,0,0,0,1,0,0,0,0,0,0,0,0
         .byte 0,0,0,0,0,0,0,0,0,0,1,0,0,0,0,0,0,0
         .byte 0,0,0,0,0,1,5,7,0,7,9,6,3,2,6,7,9,5
;  2 pi : 5 zeros, then 17 digits, read from any of the first places
TPTAB:   .byte 0,0,0,0,0,6,2,8,3,1,8
         .byte 5,3,0,7,1,7,9,5,8,6,5
;<MATH
