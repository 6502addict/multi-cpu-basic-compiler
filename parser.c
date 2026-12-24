/*
 * parser.c : BASIC lines -> intermediate code. Nothing here depends on
 * the target processor.
 *
 * Types, as in Microsoft BASIC : A is a float, A% an integer, A$ a string.
 * A whole constant (-32768..32767) is an integer only when it meets an
 * integer ; 200*200 alone is computed in floating point.
 */
#include <ctype.h>
#include <setjmp.h>
#include <stdarg.h>
#include <stdlib.h>
#include <string.h>
#include "basc.h"

/* type of an expression : those of enum type, plus a whole constant */
#define E_LITERAL 3

struct value {
    int    type;        /* TY_FLOAT, TY_INT, TY_STRING or E_LITERAL */
    int    sym;         /* not used for E_LITERAL */
    double number;      /* E_LITERAL */
    int    boolean;     /* already -1 or 0 */
};

struct source_line {
    int  number;
    int  file_line;
    int  label;
    char text[MAX_LINE];
};

struct for_loop {
    int var, limit, step;
    int top;                    /* label */
    int step_sign;              /* 1, -1 or 0 when not known */
    int open;
};

static struct program    *prog;
static struct source_line lines[MAX_LINES];
static int                nlines;

static struct token tokens[MAX_TOKENS];
static struct token *tk;                /* current token */

static struct for_loop loops[200];
static int             nloops;

/* temporaries, reused by each statement ; a DEF FN has its own ones */
#define TEMPS_EACH 64
static int      temps[3][TEMPS_EACH * (MAX_FN + 1)];
static int      temps_made[3][MAX_FN + 1], temps_used[3];
static int      temps_owner;            /* 0 : the program, else a DEF FN */

struct def_function {
    char name[4];                       /* 2 characters count */
    char parameter[4];
    int  label, argument, result;
};

static struct def_function defs[MAX_FN];
static int                 ndefs;
static const struct def_function *in_def;   /* body being compiled */
static int      current;                /* index of the line being compiled */
static int      line_noted;             /* IR_LINE already emitted */
static int      errors;
static const char *source_name;
static jmp_buf  error_jump;

/* ------------------------------------------------------------------ errors */

static void error(const char *format, ...)
{
    va_list ap;

    fprintf(stderr, "%s:%d: line %d: ", source_name,
            lines[current].file_line, lines[current].number);
    va_start(ap, format);
    vfprintf(stderr, format, ap);
    va_end(ap);
    fprintf(stderr, "\n");
    errors++;
    longjmp(error_jump, 1);
}

/* ---------------------------------------------------------- code and names */

static void emit(enum opcode op, int d, int a, int b)
{
    struct instruction *i;

    if (prog->nins >= MAX_INS)
        error("program too long");
    i = &prog->ins[prog->nins++];
    i->op = op;
    i->d = d;
    i->a = a;
    i->b = b;
    i->mask = 0;
}

/* an operation which can fail at run time : note the line first */
static void emit_checked(enum opcode op, int d, int a, int b)
{
    if (!line_noted) {
        emit(IR_LINE, 0, lines[current].number, 0);
        line_noted = 1;
    }
    emit(op, d, a, b);
}

static int new_label(const char *prefix, int number)
{
    int l = prog->nlabels++;

    snprintf(prog->label_name[l], sizeof prog->label_name[l], "%s%d",
             prefix, number < 0 ? l : number);
    return l;
}

static int new_symbol(enum sym_kind kind, enum type type, const char *name)
{
    struct symbol *s;

    if (prog->nsyms >= MAX_SYMS)
        error("too many variables and constants");
    s = &prog->syms[prog->nsyms];
    s->kind = kind;
    s->type = type;
    snprintf(s->name, sizeof s->name, "%s", name);
    return prog->nsyms++;
}

/* variable : only 2 characters of the name count, as in the interpreter */
static int variable(const char *text)
{
    char      name[16];
    enum type type = TY_FLOAT;
    int       i, len = (int) strlen(text);

    if (text[len - 1] == '$') {
        type = TY_STRING;
        len--;
    } else if (text[len - 1] == '%') {
        type = TY_INT;
        len--;
    }
    snprintf(name, sizeof name, "%c_%.*s", "VIS"[type], len < 2 ? len : 2, text);
    if (in_def != NULL && type == TY_FLOAT && strcmp(name + 2, in_def->parameter) == 0)
        return in_def->argument;
    for (i = 0; i < prog->nsyms; i++)
        if (prog->syms[i].kind == S_VARIABLE && strcmp(prog->syms[i].name, name) == 0)
            return i;
    return new_symbol(S_VARIABLE, type, name);
}

/* array : A(..) and the variable A are different things */
static int array(const char *text, int subscripts)
{
    char      name[16];
    enum type type = TY_FLOAT;
    int       i, len = (int) strlen(text);

    if (text[len - 1] == '$') {
        type = TY_STRING;
        len--;
    } else if (text[len - 1] == '%') {
        type = TY_INT;
        len--;
    }
    snprintf(name, sizeof name, "%cA_%.*s", "VIS"[type], len < 2 ? len : 2, text);
    for (i = 0; i < prog->nsyms; i++)
        if (prog->syms[i].kind == S_ARRAY && strcmp(prog->syms[i].name, name) == 0) {
            if ((prog->syms[i].n2 != 0) != (subscripts == 2))
                error("wrong number of subscripts for %s()", text);
            return i;
        }
    i = new_symbol(S_ARRAY, type, name);
    prog->syms[i].n1 = 11;                  /* without DIM : 0 to 10 */
    prog->syms[i].n2 = subscripts == 2 ? 11 : 0;
    return i;
}

static int constant(enum type type, double number, const char *text)
{
    char name[16];
    int  i, n = 0;

    for (i = 0; i < prog->nsyms; i++) {
        const struct symbol *s = &prog->syms[i];

        if (s->kind != S_CONSTANT || s->type != type)
            continue;
        n++;
        if (type == TY_STRING ? strcmp(s->text, text) == 0 : s->value == number)
            return i;
    }
    snprintf(name, sizeof name, "K%c%d", "FIS"[type], n);
    i = new_symbol(S_CONSTANT, type, name);
    prog->syms[i].value = number;
    if (text != NULL)
        snprintf(prog->syms[i].text, sizeof prog->syms[i].text, "%s", text);
    return i;
}

static int temporary(enum type type)
{
    int  n = temps_used[type];
    int *made = &temps_made[type][temps_owner];
    int *slot = &temps[type][temps_owner * TEMPS_EACH + n];

    if (n == *made) {
        char name[16];

        if (n == TEMPS_EACH)
            error("expression too complex");
        snprintf(name, sizeof name, "T%c%d", "FIS"[type],
                 temps_owner * TEMPS_EACH + n);
        *slot = new_symbol(S_TEMPORARY, type, name);
        (*made)++;
    }
    temps_used[type]++;
    return *slot;
}

/* ------------------------------------------------------------- conversions */

static struct value symbol_value(int sym)
{
    struct value v;

    memset(&v, 0, sizeof v);
    v.type = prog->syms[sym].type;
    v.sym = sym;
    return v;
}

/* the symbol holding v converted to the wanted type */
static int convert(struct value v, enum type wanted)
{
    int t;

    if ((v.type == TY_STRING) != (wanted == TY_STRING))
        error("type mismatch");
    if (v.type == E_LITERAL)
        return constant(wanted, v.number, NULL);
    if (v.type == (int) wanted)
        return v.sym;
    t = temporary(wanted);
    if (wanted == TY_FLOAT)
        emit(IR_ITOF, t, v.sym, 0);
    else
        emit_checked(IR_FTOI, t, v.sym, 0);
    return t;
}

/* the type in which two numbers are combined */
static enum type common_type(struct value a, struct value b)
{
    if (a.type == TY_STRING || b.type == TY_STRING)
        error("strings are not supported in this operation yet");
    if (a.type == TY_FLOAT || b.type == TY_FLOAT)
        return TY_FLOAT;
    if (a.type == TY_INT || b.type == TY_INT)
        return TY_INT;
    return TY_FLOAT;                        /* two constants */
}

/* -1 or 0, for AND OR NOT IF */
static int truth(struct value v)
{
    struct value zero;
    int          a, b, t;
    enum type    type;

    if (v.boolean)
        return v.sym;
    memset(&zero, 0, sizeof zero);
    zero.type = E_LITERAL;
    type = common_type(v, zero);
    a = convert(v, type);
    b = convert(zero, type);
    t = temporary(TY_INT);
    emit_checked(IR_COMPARE, t, a, b);
    prog->ins[prog->nins - 1].mask = 5;     /* less or greater */
    return t;
}

static struct value boolean_value(int sym)
{
    struct value v = symbol_value(sym);

    v.boolean = 1;
    return v;
}

/* ------------------------------------------------------------- expressions */

static int is_punct(const char *text)
{
    return tk->kind == T_PUNCT && strcmp(tk->text, text) == 0;
}

static int is_keyword(enum keyword key)
{
    return tk->kind == T_KEYWORD && tk->key == key;
}

static void expect_punct(const char *text)
{
    if (!is_punct(text))
        error("'%s' expected", text);
    tk++;
}

static struct value expression(void);

/* an array element, after its name : the '(' is the current token */
struct element {
    int array, first, second;               /* second = -1 : one subscript */
};

/* the integer part of an expression, as a symbol of type integer */
static int whole_part(void)
{
    struct value v = expression();
    int          t;

    if (v.type == E_LITERAL)
        return constant(TY_INT, v.number, NULL);
    if (v.type == TY_FLOAT) {
        t = temporary(TY_INT);
        emit_checked(IR_TRUNCATE, t, v.sym, 0);
        return t;
    }
    return convert(v, TY_INT);
}

static struct element subscripts(const char *name)
{
    struct element e;

    expect_punct("(");
    e.first = whole_part();
    e.second = -1;
    if (is_punct(",")) {
        tk++;
        e.second = whole_part();
    }
    expect_punct(")");
    e.array = array(name, e.second < 0 ? 1 : 2);
    return e;
}

static void element_access(enum opcode op, int value, struct element e)
{
    emit_checked(op, value, e.array, e.first);
    prog->ins[prog->nins - 1].mask = e.second;
}

/* ABS(x) ... : the current token follows the name */
static struct value function_call(int function)
{
    struct value v;
    int          t;
    enum type    type = TY_FLOAT;

    expect_punct("(");
    v = expression();
    expect_punct(")");
    if (v.type == TY_STRING)
        error("type mismatch");
    if (v.type == TY_INT && (function == F_INT || function == F_ROUND)) {
        v.boolean = 0;
        return v;                           /* nothing to do */
    }
    if (v.type == TY_INT && (function == F_ABS || function == F_SGN))
        type = TY_INT;                      /* done by the runtime core */
    else
        prog->uses_math = 1;
    t = temporary(type);
    emit_checked(IR_FUNCTION, t, convert(v, type), 0);
    prog->ins[prog->nins - 1].mask = function;
    return symbol_value(t);
}

/* a string expression, as a symbol */
static int string_value(void)
{
    struct value v = expression();

    if (v.type != TY_STRING)
        error("a string is expected");
    return v.sym;
}

static int number_value(enum type type)
{
    return convert(expression(), type);
}

/* LEFT$(a, n) ... : the current token follows the name */
static struct value string_function(int function)
{
    int t, s, n, count;

    expect_punct("(");
    switch (function) {
    case SF_LEN:
    case SF_ASC:
    case SF_VAL:
        s = string_value();
        t = temporary(TY_FLOAT);
        emit_checked(function == SF_LEN ? IR_LEN : function == SF_ASC ? IR_ASC : IR_VAL,
                     t, s, 0);
        if (function == SF_VAL)
            prog->uses_input = 1;           /* it reads a number */
        break;
    case SF_STR:
        n = number_value(TY_FLOAT);
        t = temporary(TY_STRING);
        emit_checked(IR_STR, t, n, 0);
        break;
    case SF_CHR:
        n = whole_part();
        t = temporary(TY_STRING);
        emit_checked(IR_CHR, t, n, 0);
        break;
    default:                                /* LEFT$ RIGHT$ MID$ */
        s = string_value();
        expect_punct(",");
        n = whole_part();
        if (function == SF_MID) {
            if (is_punct(",")) {
                tk++;
                count = whole_part();
            } else {
                count = constant(TY_INT, 255, NULL);
            }
            t = temporary(TY_STRING);
            emit_checked(IR_SUBSTRING, t, s, n);
        } else {
            count = n;
            t = temporary(TY_STRING);
            if (function == SF_LEFT)
                emit_checked(IR_SUBSTRING, t, s, constant(TY_INT, 1, NULL));
            else
                emit_checked(IR_RIGHT, t, s, 0);
        }
        prog->ins[prog->nins - 1].mask = count;
        break;
    }
    expect_punct(")");
    return symbol_value(t);
}

/* the 2 significant characters of a function name */
static const struct def_function *find_def(const char *text)
{
    char name[4];
    int  i;

    snprintf(name, sizeof name, "%.2s", text);
    for (i = 0; i < ndefs; i++)
        if (strcmp(defs[i].name, name) == 0)
            return &defs[i];
    return NULL;
}

/* FNx(expression) : the current token follows FN */
static struct value def_call(void)
{
    const struct def_function *d;
    int                        value, t;

    if (tk->kind != T_NAME || (d = find_def(tk->text)) == NULL)
        error("function FN%s is not defined", tk->text);
    tk++;
    expect_punct("(");
    value = number_value(TY_FLOAT);
    expect_punct(")");
    emit(IR_MOVE, d->argument, value, 0);
    emit_checked(IR_GOSUB, 0, d->label, 0);
    line_noted = 0;                         /* the body changed it */
    t = temporary(TY_FLOAT);
    emit(IR_MOVE, t, d->result, 0);
    return symbol_value(t);
}

static struct value primary(void)
{
    struct value v;

    memset(&v, 0, sizeof v);
    if (tk->kind == T_NUMBER) {
        double number = strtod(tk->text, NULL);

        if (strpbrk(tk->text, ".E") == NULL && strpbrk(tk->text, "e") == NULL &&
            number <= 32767) {
            v.type = E_LITERAL;
            v.number = number;
        } else {
            v = symbol_value(constant(TY_FLOAT, number, NULL));
        }
        tk++;
    } else if (tk->kind == T_STRING) {
        if (strlen(tk->text) > MAX_STRING)
            error("string too long");
        v = symbol_value(constant(TY_STRING, 0, tk->text));
        tk++;
    } else if (tk->kind == T_NAME) {
        const char *name = tk->text;

        tk++;
        if (is_punct("(")) {
            struct element e = subscripts(name);
            int            t = temporary(prog->syms[e.array].type);

            element_access(IR_LOAD, t, e);
            v = symbol_value(t);
        } else {
            v = symbol_value(variable(name));
        }
    } else if (is_keyword(K_STRING_FUNCTION)) {
        int function = tk->function;

        tk++;
        v = string_function(function);
    } else if (is_keyword(K_FN)) {
        tk++;
        v = def_call();
    } else if (is_keyword(K_FUNCTION)) {
        int function = tk->function;

        tk++;
        v = function_call(function);
    } else if (is_punct("(")) {
        tk++;
        v = expression();
        expect_punct(")");
    } else if (tk->kind == T_KEYWORD) {
        error("%s is not supported yet", tk->text);
    } else {
        error("syntax error at '%s'", tk->text);
    }
    return v;
}

/* ^ binds more than the unary minus : -2^2 = -4 ; 2^-1 is accepted */
static struct value power(void)
{
    struct value v = primary();

    while (is_punct("^")) {
        struct value w;
        int          negative = 0, x, y, t;

        tk++;
        while (is_punct("-") || is_punct("+")) {
            negative ^= is_punct("-");
            tk++;
        }
        w = primary();
        if (negative && w.type == E_LITERAL) {
            w.number = -w.number;
        } else if (negative) {
            if (w.type == TY_STRING)
                error("type mismatch");
            t = temporary((enum type) w.type);
            emit_checked(IR_NEG, t, w.sym, 0);
            w = symbol_value(t);
        }
        x = convert(v, TY_FLOAT);
        y = convert(w, TY_FLOAT);
        t = temporary(TY_FLOAT);
        emit_checked(IR_POWER, t, x, y);
        prog->uses_math = 1;
        v = symbol_value(t);
    }
    return v;
}

static struct value negation(void)
{
    struct value v, r;
    int          t;

    if (is_punct("+")) {
        tk++;
        return negation();
    }
    if (!is_punct("-"))
        return power();
    tk++;
    v = negation();
    if (v.type == E_LITERAL) {
        v.number = -v.number;
        return v;
    }
    if (v.type == TY_STRING)
        error("type mismatch");
    t = temporary((enum type) v.type);
    emit_checked(IR_NEG, t, v.sym, 0);
    r = symbol_value(t);
    return r;
}

static struct value arithmetic(enum opcode op, struct value a, struct value b)
{
    enum type type = common_type(a, b);
    int       x, y, t;

    if (op == IR_DIV)
        type = TY_FLOAT;
    x = convert(a, type);
    y = convert(b, type);
    t = temporary(type);
    emit_checked(op, t, x, y);
    return symbol_value(t);
}

static struct value term(void)
{
    struct value v = negation();

    while (is_punct("*") || is_punct("/")) {
        enum opcode op = is_punct("*") ? IR_MUL : IR_DIV;

        tk++;
        v = arithmetic(op, v, negation());
    }
    return v;
}

static struct value sum(void)
{
    struct value v = term();
    int          joined = -1;           /* temporary holding a concatenation */

    while (is_punct("+") || is_punct("-")) {
        enum opcode op = is_punct("+") ? IR_ADD : IR_SUB;

        tk++;
        if (v.type == TY_STRING && op == IR_ADD) {
            struct value w = term();

            if (w.type != TY_STRING)
                error("type mismatch");
            if (v.sym != joined) {
                joined = temporary(TY_STRING);
                emit(IR_MOVE, joined, v.sym, 0);
            }
            emit_checked(IR_APPEND, joined, w.sym, 0);
            v = symbol_value(joined);
        } else {
            v = arithmetic(op, v, term());
        }
    }
    return v;
}

static int relation_mask(void)
{
    static const struct { const char *text; int mask; } relations[] = {
        { "<", 1 }, { "=", 2 }, { "<=", 3 }, { ">", 4 }, { "<>", 5 }, { ">=", 6 }
    };
    int i;

    for (i = 0; i < 6; i++)
        if (is_punct(relations[i].text))
            return relations[i].mask;
    return 0;
}

static struct value relation(void)
{
    struct value v = sum();
    int          mask;

    while ((mask = relation_mask()) != 0) {
        struct value w;
        enum type    type;
        int          x, y, t;

        tk++;
        w = sum();
        if (v.type == TY_STRING && w.type == TY_STRING)
            type = TY_STRING;
        else
            type = common_type(v, w);
        x = convert(v, type);
        y = convert(w, type);
        t = temporary(TY_INT);
        emit_checked(IR_COMPARE, t, x, y);
        prog->ins[prog->nins - 1].mask = mask;
        v = boolean_value(t);
    }
    return v;
}

static struct value logical_not(void)
{
    int a, t;

    if (!is_keyword(K_NOT))
        return relation();
    tk++;
    a = truth(logical_not());
    t = temporary(TY_INT);
    emit(IR_NOT, t, a, 0);
    return boolean_value(t);
}

static struct value logical_and(void)
{
    struct value v = logical_not();

    while (is_keyword(K_AND)) {
        int a, b, t;

        tk++;
        a = truth(v);
        b = truth(logical_not());
        t = temporary(TY_INT);
        emit(IR_AND, t, a, b);
        v = boolean_value(t);
    }
    return v;
}

static struct value expression(void)
{
    struct value v = logical_and();

    while (is_keyword(K_OR)) {
        int a, b, t;

        tk++;
        a = truth(v);
        b = truth(logical_and());
        t = temporary(TY_INT);
        emit(IR_OR, t, a, b);
        v = boolean_value(t);
    }
    return v;
}

/* -------------------------------------------------------------- statements */

/* does this instruction write its result in d ? */
static int is_operation(enum opcode op)
{
    return op >= IR_ITOF && op <= IR_NOT;
}

/* store the value of an expression in a variable */
static void assign(int var)
{
    struct value v = expression();
    enum type    type = prog->syms[var].type;
    int          source = convert(v, type);

    /* the result of the last operation goes directly to the variable */
    if (prog->syms[source].kind == S_TEMPORARY && prog->nins > 0 &&
        prog->ins[prog->nins - 1].d == source &&
        is_operation(prog->ins[prog->nins - 1].op))
        prog->ins[prog->nins - 1].d = var;
    else
        emit(IR_MOVE, var, source, 0);
}

static void assignment(void)
{
    const char *name = tk->text;

    if (tk->kind != T_NAME)
        error("syntax error at '%s'", tk->text);
    tk++;
    if (is_punct("(")) {
        struct element e = subscripts(name);
        enum type      type = prog->syms[e.array].type;

        expect_punct("=");
        element_access(IR_STORE, convert(expression(), type), e);
    } else {
        int var = variable(name);

        expect_punct("=");
        assign(var);
    }
}

static int end_of_statement(void)
{
    return tk->kind == T_END || is_punct(":");
}

static void print_statement(void)
{
    int newline = 1;

    while (!end_of_statement()) {
        if (is_punct(";")) {
            tk++;
            newline = 0;
        } else if (is_punct(",")) {
            tk++;
            emit(IR_PRINT_TAB, 0, 0, 0);
            newline = 0;
        } else if (is_keyword(K_TAB)) {
            tk++;
            expect_punct("(");
            {
                int column = whole_part();

                expect_punct(")");
                emit_checked(IR_PRINT_COLUMN, 0, column, 0);
            }
            newline = 1;
        } else {
            struct value v = expression();
            int          sym;

            if (v.type == E_LITERAL)
                sym = constant(TY_FLOAT, v.number, NULL);
            else
                sym = v.sym;
            emit_checked(IR_PRINT, 0, sym, 0);
            newline = 1;
        }
    }
    if (newline)
        emit(IR_PRINT_NL, 0, 0, 0);
}

static void input_statement(void)
{
    int prompt = -1, more;

    prog->uses_input = 1;
    if (tk->kind == T_STRING) {
        prompt = constant(TY_STRING, 0, tk->text);
        tk++;
        if (!is_punct(";") && !is_punct(","))
            error("';' expected");
        tk++;
    }
    emit_checked(IR_INPUT_START, 0, prompt, 0);
    do {
        const char    *name = tk->text;
        struct element e;
        int            target, is_element;

        if (tk->kind != T_NAME)
            error("variable expected in INPUT");
        tk++;
        is_element = is_punct("(");
        if (is_element) {
            e = subscripts(name);
            target = temporary(prog->syms[e.array].type);
        } else {
            target = variable(name);
        }
        more = is_punct(",");
        emit_checked(IR_INPUT, target, 0, 0);
        prog->ins[prog->nins - 1].mask = more;
        if (is_element)
            element_access(IR_STORE, target, e);
        if (more)
            tk++;
    } while (more);
}

/* DATA : the items are kept in the order of the lines */
static void data_statement(void)
{
    prog->uses_data = 1;
    while (tk->kind == T_STRING) {
        char name[16];
        int  sym;

        if (strlen(tk->text) > MAX_STRING)
            error("DATA item too long");
        snprintf(name, sizeof name, "DT%d", prog->nsyms);
        sym = new_symbol(S_DATA, TY_STRING, name);
        strcpy(prog->syms[sym].text, tk->text);
        tk++;
    }
}

/* READ A,B$,C(I) : a number is read as a text, then converted by VAL */
static void read_statement(void)
{
    int text = -1, number = -1, more;

    prog->uses_data = 1;
    do {
        const char    *name = tk->text;
        struct element e;
        enum type      type;
        int            target = -1, is_element;

        if (tk->kind != T_NAME)
            error("variable expected in READ");
        tk++;
        is_element = is_punct("(");
        if (is_element) {
            e = subscripts(name);
            type = prog->syms[e.array].type;
        } else {
            target = variable(name);
            type = prog->syms[target].type;
        }

        /* one temporary of each type is enough for the whole statement */
        if (type == TY_STRING) {
            if (is_element) {
                if (text < 0)
                    text = temporary(TY_STRING);
                target = text;
            }
            emit_checked(IR_READ, target, 0, 0);
        } else {
            int value = target;

            prog->uses_input = 1;           /* VAL is with INPUT */
            if (text < 0)
                text = temporary(TY_STRING);
            if (is_element || type != TY_FLOAT) {
                if (number < 0)
                    number = temporary(TY_FLOAT);
                value = number;
            }
            emit_checked(IR_READ, text, 0, 0);
            emit_checked(IR_VAL, value, text, 0);
            if (is_element)
                target = convert(symbol_value(value), type);
            else if (type != TY_FLOAT)
                emit_checked(IR_FTOI, target, value, 0);
        }
        if (is_element)
            element_access(IR_STORE, target, e);

        more = is_punct(",");
        if (more)
            tk++;
    } while (more);
}

/* DIM A(10),B$(5,3) : read before the program, the sizes are constants */
static void dimension(void)
{
    do {
        const char *name;
        int         n[2] = { 0, 0 }, count = 0, sym;

        if (tk->kind != T_NAME)
            error("array name expected after DIM");
        name = tk->text;
        tk++;
        expect_punct("(");
        do {
            if (tk->kind != T_NUMBER || count == 2)
                error("DIM : one or two constant sizes");
            n[count] = atoi(tk->text) + 1;
            if (n[count] < 1 || n[count] > 8192)
                error("array too large");
            count++;
            tk++;
        } while (is_punct(",") && tk++);
        expect_punct(")");
        for (sym = 0; sym < prog->nsyms; sym++)
            if (prog->syms[sym].kind == S_ARRAY && prog->syms[sym].n1 < 0)
                break;
        sym = array(name, count);
        if (prog->syms[sym].text[0] != '\0')
            error("%s() dimensioned twice", name);
        strcpy(prog->syms[sym].text, "D");
        prog->syms[sym].n1 = n[0];
        prog->syms[sym].n2 = n[1];
    } while (is_punct(",") && tk++);
}

static void declare_def(void);

static void read_dimensions(void)
{
    for (current = 0; current < nlines; current++) {
        if (setjmp(error_jump) != 0)
            continue;
        lex_line(lines[current].text, tokens);
        for (tk = tokens; tk->kind != T_END; tk++)
            if (is_keyword(K_DIM)) {
                tk++;
                dimension();
                tk--;
            } else if (is_keyword(K_DEF)) {
                tk++;
                declare_def();
                tk--;
            }
    }
}

static int line_label(void)
{
    int number, i;

    if (tk->kind != T_NUMBER)
        error("line number expected");
    number = atoi(tk->text);
    tk++;
    for (i = 0; i < nlines; i++)
        if (lines[i].number == number)
            return lines[i].label;
    error("line %d does not exist", number);
    return 0;
}

/* ON n GOTO a,b,c  or  ON n GOSUB a,b,c */
static void on_statement(void)
{
    int value = whole_part();
    int test = temporary(TY_INT);
    int done = new_label("M", -1);
    int gosub, k = 0;

    if (is_keyword(K_GOTO))
        gosub = 0;
    else if (is_keyword(K_GOSUB))
        gosub = 1;
    else
        error("GOTO or GOSUB expected");
    tk++;
    emit(IR_BREAK, 0, 0, 0);
    for (;;) {
        int label = line_label();

        emit_checked(IR_COMPARE, test, value, constant(TY_INT, ++k, NULL));
        prog->ins[prog->nins - 1].mask = 2;             /* equal */
        if (gosub) {
            int skip = new_label("M", -1);

            emit(IR_JZERO, 0, skip, test);
            emit_checked(IR_GOSUB, 0, label, 0);
            emit(IR_JUMP, 0, done, 0);
            emit(IR_LABEL, 0, skip, 0);
        } else {
            emit(IR_JNZERO, 0, label, test);
        }
        if (!is_punct(","))
            break;
        tk++;
    }
    emit(IR_LABEL, 0, done, 0);
    if (gosub)
        line_noted = 0;
}

/* DEF FNx(p)=expression : a subroutine, jumped over */
static void def_statement(void)
{
    const struct def_function *d;
    struct value               v;
    int                        over, saved[3], i;

    if (!is_keyword(K_FN))
        error("FN expected after DEF");
    tk++;
    d = find_def(tk->text);
    if (d == NULL)
        error("syntax error in DEF");
    tk++;
    expect_punct("(");
    tk++;                               /* the parameter, already known */
    expect_punct(")");
    expect_punct("=");

    over = new_label("M", -1);
    emit(IR_JUMP, 0, over, 0);
    emit(IR_LABEL, 0, d->label, 0);
    for (i = 0; i < 3; i++) {
        saved[i] = temps_used[i];
        temps_used[i] = 0;
    }
    temps_owner = (int) (d - defs) + 1;
    in_def = d;
    line_noted = 0;
    v = expression();
    emit(IR_MOVE, d->result, convert(v, TY_FLOAT), 0);
    emit(IR_RETURN, 0, 0, 0);
    in_def = NULL;
    temps_owner = 0;
    for (i = 0; i < 3; i++)
        temps_used[i] = saved[i];
    line_noted = 0;
    emit(IR_LABEL, 0, over, 0);
}

/* the functions are known before the program is compiled */
static void declare_def(void)
{
    struct def_function *d;
    char                 name[16];

    if (!is_keyword(K_FN) || tk[1].kind != T_NAME)
        error("FN expected after DEF");
    tk++;
    if (find_def(tk->text) != NULL)
        error("FN%s defined twice", tk->text);
    if (ndefs == MAX_FN)
        error("too many DEF FN");
    d = &defs[ndefs];
    snprintf(d->name, sizeof d->name, "%.2s", tk->text);
    tk++;
    expect_punct("(");
    if (tk->kind != T_NAME || strpbrk(tk->text, "$%") != NULL)
        error("DEF FN : the parameter is a float variable");
    snprintf(d->parameter, sizeof d->parameter, "%.2s", tk->text);
    d->label = new_label("N", ndefs);
    snprintf(name, sizeof name, "PA%d", ndefs);
    d->argument = new_symbol(S_VARIABLE, TY_FLOAT, name);
    snprintf(name, sizeof name, "RS%d", ndefs);
    d->result = new_symbol(S_VARIABLE, TY_FLOAT, name);
    ndefs++;
}

static void for_statement(void)
{
    struct for_loop *f;
    struct value     v;
    enum type        type;
    char             name[16];
    int              var;

    if (tk->kind != T_NAME)
        error("variable expected after FOR");
    var = variable(tk->text);
    type = prog->syms[var].type;
    if (type == TY_STRING)
        error("type mismatch");
    tk++;
    expect_punct("=");
    assign(var);
    if (!is_keyword(K_TO))
        error("TO expected");
    tk++;
    if (nloops == 200)
        error("too many FOR");
    f = &loops[nloops];
    f->var = var;
    f->open = 1;

    snprintf(name, sizeof name, "LIM%d", nloops);
    f->limit = new_symbol(S_TEMPORARY, type, name);
    emit(IR_MOVE, f->limit, convert(expression(), type), 0);

    if (is_keyword(K_STEP)) {
        tk++;
        v = expression();
    } else {
        memset(&v, 0, sizeof v);
        v.type = E_LITERAL;
        v.number = 1;
    }
    f->step_sign = 0;
    if (v.type == E_LITERAL)
        f->step_sign = v.number < 0 ? -1 : 1;
    snprintf(name, sizeof name, "STP%d", nloops);
    f->step = new_symbol(S_TEMPORARY, type, name);
    emit(IR_MOVE, f->step, convert(v, type), 0);

    f->top = new_label("F", -1);
    emit(IR_LABEL, 0, f->top, 0);
    line_noted = 0;                 /* NEXT comes back here */
    nloops++;
}

/* jump back to the top while var <= limit (mask 3) or var >= limit (6) */
static void loop_test(const struct for_loop *f, int mask)
{
    int t = temporary(TY_INT);

    emit_checked(IR_COMPARE, t, f->var, f->limit);
    prog->ins[prog->nins - 1].mask = mask;
    emit(IR_JNZERO, 0, f->top, t);
}

/* NEXT matches the FOR which precedes it in the text */
static void next_loop(int var)
{
    struct for_loop *f = NULL;
    int              i;

    for (i = nloops - 1; i >= 0 && f == NULL; i--)      /* still open */
        if (loops[i].open && (var < 0 || loops[i].var == var))
            f = &loops[i];
    for (i = nloops - 1; i >= 0 && f == NULL; i--)      /* second NEXT */
        if (var >= 0 && loops[i].var == var)
            f = &loops[i];
    if (f == NULL)
        error("NEXT without FOR");
    f->open = 0;

    emit(IR_BREAK, 0, 0, 0);
    emit_checked(IR_ADD, f->var, f->var, f->step);
    if (f->step_sign > 0) {
        loop_test(f, 3);
    } else if (f->step_sign < 0) {
        loop_test(f, 6);
    } else {
        int down = new_label("M", -1), out = new_label("M", -1);
        int sign = temporary(TY_INT), zero;

        zero = constant(prog->syms[f->var].type, 0, NULL);
        emit_checked(IR_COMPARE, sign, f->step, zero);
        prog->ins[prog->nins - 1].mask = 6;             /* step >= 0 */
        emit(IR_JZERO, 0, down, sign);
        loop_test(f, 3);
        emit(IR_JUMP, 0, out, 0);
        emit(IR_LABEL, 0, down, 0);
        loop_test(f, 6);
        emit(IR_LABEL, 0, out, 0);
    }
}

static void next_statement(void)
{
    if (tk->kind != T_NAME) {
        next_loop(-1);
        return;
    }
    for (;;) {
        if (tk->kind != T_NAME)
            error("variable expected after NEXT");
        next_loop(variable(tk->text));
        tk++;
        if (!is_punct(","))
            break;
        tk++;
    }
}

static void statement_list(int end_label);

static void statement(int end_label)
{
    temps_used[TY_FLOAT] = temps_used[TY_INT] = temps_used[TY_STRING] = 0;

    if (tk->kind != T_KEYWORD) {
        assignment();
        return;
    }
    switch ((tk++)->key) {
    case K_LET:
        assignment();
        break;
    case K_PRINT:
        print_statement();
        break;
    case K_REM:
        break;
    case K_ON:
        on_statement();
        break;
    case K_DEF:
        def_statement();
        break;
    case K_INPUT:
        input_statement();
        break;
    case K_DATA:
        data_statement();
        break;
    case K_READ:
        read_statement();
        break;
    case K_RESTORE:
        prog->uses_data = 1;
        emit(IR_RESTORE, 0, 0, 0);
        break;
    case K_DIM:
        while (tk->kind != T_END && !is_punct(":"))
            tk++;                       /* already done */
        break;
    case K_GOTO: {
        int label = line_label();

        emit(IR_BREAK, 0, 0, 0);
        emit(IR_JUMP, 0, label, 0);
        break;
    }
    case K_GOSUB:
        emit_checked(IR_GOSUB, 0, line_label(), 0);
        line_noted = 0;             /* RETURN comes back here */
        break;
    case K_RETURN:
        emit_checked(IR_RETURN, 0, 0, 0);
        break;
    case K_END:
    case K_STOP:
        emit(IR_END, 0, 0, 0);
        break;
    case K_FOR:
        for_statement();
        break;
    case K_NEXT:
        next_statement();
        break;
    case K_IF: {
        int condition = truth(expression());

        emit(IR_JZERO, 0, end_label, condition);
        if (is_keyword(K_GOTO)) {
            statement_list(end_label);
            break;
        }
        if (!is_keyword(K_THEN))
            error("THEN expected");
        tk++;
        if (tk->kind == T_NUMBER) {
            int label = line_label();

            emit(IR_BREAK, 0, 0, 0);
            emit(IR_JUMP, 0, label, 0);
        } else {
            statement_list(end_label);
        }
        break;
    }
    default:
        tk--;
        error("%s is not supported yet", tk->text);
    }
}

static void statement_list(int end_label)
{
    for (;;) {
        while (is_punct(":"))
            tk++;
        if (tk->kind == T_END)
            return;
        statement(end_label);
        if (tk->kind != T_END && !is_punct(":"))
            error("syntax error at '%s'", tk->text);
    }
}

/* -------------------------------------------------------------------- file */

static int by_number(const void *a, const void *b)
{
    const struct source_line *x = a, *y = b;

    if (x->number != y->number)
        return x->number - y->number;
    return x->file_line - y->file_line;
}

static void read_lines(FILE *in)
{
    char buffer[MAX_LINE];
    int  file_line = 0, i, n;

    while (fgets(buffer, sizeof buffer, in) != NULL) {
        char *p = buffer;

        file_line++;
        buffer[strcspn(buffer, "\r\n\x1a")] = '\0';
        while (*p == ' ')
            p++;
        if (!isdigit((unsigned char) *p))
            continue;                   /* only numbered lines */
        if (nlines == MAX_LINES) {
            fprintf(stderr, "%s: too many lines\n", source_name);
            errors++;
            break;
        }
        lines[nlines].number = (int) strtol(p, &p, 10);
        lines[nlines].file_line = file_line;
        snprintf(lines[nlines].text, MAX_LINE, "%s", p);
        nlines++;
    }
    qsort(lines, (size_t) nlines, sizeof lines[0], by_number);

    /* as in the interpreter, the last line with a number wins */
    for (i = 0, n = 0; i < nlines; i++)
        if (i + 1 == nlines || lines[i + 1].number != lines[i].number)
            lines[n++] = lines[i];
    nlines = n;
}

int parse_file(FILE *in, const char *filename, struct program *program)
{
    int i;

    prog = program;
    source_name = filename;
    read_lines(in);
    for (i = 0; i < nlines; i++)
        lines[i].label = new_label("L", lines[i].number);
    read_dimensions();

    for (current = 0; current < nlines; current++) {
        int end_label;

        if (setjmp(error_jump) != 0)
            continue;                   /* go on with the next line */
        line_noted = 0;
        emit(IR_LABEL, 0, lines[current].label, 0);
        end_label = new_label("M", -1);
        lex_line(lines[current].text, tokens);
        tk = tokens;
        statement_list(end_label);
        emit(IR_LABEL, 0, end_label, 0);
    }
    current = nlines > 0 ? nlines - 1 : 0;
    if (setjmp(error_jump) == 0)
        emit(IR_END, 0, 0, 0);
    return errors;
}
