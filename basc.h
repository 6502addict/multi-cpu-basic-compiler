/*
 * basc : a small BASIC compiler.
 *
 *   lexer.c    source line  -> tokens
 *   parser.c   tokens       -> intermediate code (independent of the CPU)
 *   be2650.c   intermediate -> assembler source for the Signetics 2650
 *   bec.c      intermediate -> C source
 *
 * A new processor needs one more backend file (and its runtime library),
 * added to the table of basc.c.
 *
 * PolyForm Noncommercial 1.0.0, see LICENSE.
 */
#ifndef BASC_H
#define BASC_H

#include <stdio.h>

#define MAX_LINE    256
#define MAX_TOKENS  200
#define MAX_SYMS    6000
#define MAX_INS     12000
#define MAX_LINES   2000
#define MAX_STRING  127             /* length of a string constant     */
#define INBUF_SIZE  128             /* the line buffer of INPUT          */
#define STRING_MAX 256              /* default size of a string buffer   */
#define MEMORY_TOP 0x7F00           /* default top of strings and arrays */
#define SBUG_TOP   0xDE00           /* 6809 with SBUG : its variables are at $DFC0 */
#define ALTAIR_DEFAULT_TOP  0xF800  /* 8080p Altair : ALTMON is above                */
#define ALCYANE_DEFAULT_TOP 0xFF00  /* 8080p Alcyane : RAM up to FFFF                */
#define CPM_DEFAULT_TOP     0xB800  /* 8080p CP/M : below the BDOS of the 56K (B900H)     */
#define SCMP_DEFAULT_TOP 0xF800     /* INS8060 : 3 pages of the runtime above, the 6850 at $FF00 */
#define FLEX9_TOP  0xBE00           /* 6809 with FLEX 9 : the user memory ends at $BFFF */
#define MAX_FN      26

/* ---------------------------------------------------------------- tokens */

enum token_kind { T_END, T_NUMBER, T_STRING, T_NAME, T_KEYWORD, T_PUNCT };

enum keyword {
    K_LET, K_PRINT, K_IF, K_THEN, K_GOTO, K_GOSUB, K_RETURN, K_FOR, K_TO,
    K_STEP, K_NEXT, K_REM, K_END, K_STOP, K_AND, K_OR, K_NOT,
    K_INPUT, K_DIM, K_TAB, K_ON, K_DEF, K_FN,
    K_READ, K_DATA, K_RESTORE,
    K_STRING_FUNCTION,          /* see enum string_function */
    K_FUNCTION,                 /* numeric function, see struct token */
    K_UNSUPPORTED               /* known, not compiled yet */
};

struct token {
    enum token_kind kind;
    enum keyword    key;
    int             function;         /* K_FUNCTION : enum function */
    char            text[MAX_LINE];   /* number, string, name or punctuation */
};

/* split a line (without its number) ; returns the number of tokens */
int lex_line(const char *line, struct token *tokens);

/* ---------------------------------------------------- intermediate code */

enum type { TY_FLOAT, TY_INT, TY_STRING };

enum sym_kind { S_VARIABLE, S_TEMPORARY, S_CONSTANT, S_ARRAY,
                S_DATA  /* one item of a DATA statement, in order */ };

enum string_function {
    SF_LEN, SF_LEFT, SF_RIGHT, SF_MID, SF_STR, SF_CHR, SF_ASC, SF_VAL
};

/* functions of one argument ; those from F_SIN need the mathematics */
enum function {
    F_ABS, F_SGN, F_INT, F_ROUND, F_SQR, F_RND,
    F_SIN, F_COS, F_TAN, F_ATN, F_LOG, F_EXP
};

struct symbol {
    enum sym_kind kind;
    enum type     type;
    char          name[16];           /* label in the assembler source */
    double        value;              /* numeric constant */
    char          text[MAX_STRING + 1];   /* string constant */
    int           n1, n2;             /* array : elements, n2 = 0 if one */
                                      /* subscript only                  */
};

enum opcode {
    IR_LINE,        /* a = line number : for the error messages          */
    IR_LABEL,       /* a = label                                          */
    IR_JUMP,        /* a = label                                          */
    IR_JZERO,       /* jump to a when the integer b is zero               */
    IR_JNZERO,      /* jump to a when the integer b is not zero           */
    IR_BREAK,       /* let the user stop the program                      */
    IR_GOSUB,       /* a = label                                          */
    IR_RETURN,
    IR_END,
    IR_MOVE,        /* d = a, same type                                   */
    IR_ITOF,        /* d (float) = a (integer)                            */
    IR_FTOI,        /* d (integer) = a (float), rounded                   */
    IR_ADD, IR_SUB, IR_MUL, IR_DIV,   /* d = a op b, type of d            */
    IR_NEG,         /* d = -a                                             */
    IR_COMPARE,     /* d = a ? b : -1 or 0 ; mask : 1 <, 2 =, 4 >         */
    IR_AND, IR_OR, IR_NOT,            /* integers, -1 or 0                */
    IR_POWER,       /* d = a ^ b, floats                                  */
    IR_FUNCTION,    /* d = function mask of a                             */
    IR_LOAD,        /* d = array a (subscripts b and mask, mask < 0 : one)*/
    IR_STORE,       /* array a (subscripts b and mask) = d                */
    IR_INPUT_START, /* a = prompt string or -1                            */
    IR_INPUT,       /* d = variable read ; mask = 1 : others follow       */
    IR_PRINT_COLUMN,/* TAB : blanks up to the column a (integer)          */
    IR_TRUNCATE,    /* d (integer) = integer part of a (float)            */
    IR_APPEND,      /* string d = d + a                                   */
    IR_SUBSTRING,   /* d = MID$(a, b, mask)                               */
    IR_RIGHT,       /* d = RIGHT$(a, mask)                                */
    IR_LEN,         /* d (float) = length of a                            */
    IR_ASC,         /* d (float) = code of the first character of a       */
    IR_CHR,         /* d = the character of code a (integer)              */
    IR_STR,         /* d = STR$(a)                                        */
    IR_VAL,         /* d (float) = VAL(a)                                 */
    IR_READ,        /* string d = the next DATA item                    */
    IR_RESTORE,     /* READ starts again at the first item                */
    IR_PRINT,       /* a = value                                          */
    IR_PRINT_TAB,   /* next column                                        */
    IR_PRINT_NL
};

struct instruction {
    enum opcode op;
    int         d, a, b;              /* symbols, labels or numbers */
    int         mask;                 /* IR_COMPARE */
};

struct program {
    struct symbol      syms[MAX_SYMS];
    int                nsyms;
    struct instruction ins[MAX_INS];
    int                nins;
    int                nlabels;       /* labels are numbers from 0 */
    char               label_name[MAX_INS][12];
    int                uses_input;    /* parts of the runtime needed */
    int                uses_math;
    int                uses_data;
};

/* parse the whole source file ; returns the number of errors */
int parse_file(FILE *in, const char *filename, struct program *prog);

/* -------------------------------------------------------------- backends */

struct backend {
    const char *name;
    const char *runtime;              /* file copied before the program */
    /* returns 0, or 1 if the program does not fit in the machine */
    int (*generate)(FILE *out, FILE *runtime, const struct program *prog);
};

/* option -w : integer + - * and negation wrap around instead of OVERFLOW ERROR */
extern int option_wrap;
/* option -e : the environment of the program, 0 the bare machine, 1 FLEX    */
extern int option_flex;
extern int option_alcyane;
extern int option_cpm;
/* option -s : size of a string buffer, a power of two from 16 to 256,   */
/* the first byte is the length, so 15 to 255 characters                 */
extern int option_string;
/* option -m : first address above the strings and arrays, a multiple of */
/* 256. The 6800 stack is in the 256 bytes above.                        */
extern long option_memtop;

extern const struct backend backend_2650;        /* native code, fast   */
extern const struct backend backend_2650p;       /* compact code, small */
extern const struct backend backend_6800;         /* Motorola 6800, compact */
extern const struct backend backend_6809;         /* Motorola 6809, compact */
extern const struct backend backend_8080;         /* Intel 8080 / 8085, compact */
extern const struct backend backend_8060;         /* National INS8060, compact */
extern const struct backend backend_6502;         /* MOS 6502, compact */
extern const struct backend backend_c;            /* ANSI C */

#endif
