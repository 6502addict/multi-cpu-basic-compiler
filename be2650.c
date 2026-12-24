/*
 * be2650.c : intermediate code -> source for as2650.
 *
 * The compiled program uses the runtime rt2650.asm, copied in front of
 * it. Floating point values are in memory, the operations are calls ;
 * integers are moved in line into IA and IB.
 *
 * Memory :
 *   0440 - 1FFF   runtime, variables, numeric constants, code
 *   2000 ...      mathematics (when used), then more code, then the texts
 *   ... - 7EFF    strings and arrays, at the top
 *
 * The 2650 has 8K pages. A branch reaches the whole memory, but a direct
 * data reference only reaches its own page, and the execution does not go
 * through a page boundary. So :
 *   - the code of each instruction of the intermediate code is built in a
 *     buffer and measured ; when it does not fit, a jump leads to the next
 *     page ;
 *   - outside the first page, the variables are reached by indirection,
 *     through a table of addresses placed at the end of each page.
 */
#include <math.h>
#include <stdarg.h>
#include <stdlib.h>
#include <string.h>
#include "basc.h"

static FILE                 *out;
static const struct program *prog;
static int                   returns;       /* labels after GOSUB */
static int                   copies;        /* labels of copy loops */

/* ----------------------------------------------------------- size of code */

/* number of bytes of a DATA list : 1,2  H'0A,0B'  A'TEXT',0 */
static int data_bytes(const char *p)
{
    int n = 0;

    while (*p != '\0' && *p != ' ') {
        if ((p[0] == 'H' || p[0] == 'A') && p[1] == '\'') {
            int hexadecimal = p[0] == 'H';

            if (hexadecimal)
                n++;
            for (p += 2; *p != '\0' && *p != '\''; p++)
                n += hexadecimal ? *p == ',' : 1;
            if (*p == '\'')
                p++;
        } else {
            n++;
            while (*p != '\0' && *p != ',' && *p != ' ')
                p++;
        }
        if (*p == ',')
            p++;
    }
    return n;
}

/* number of bytes produced by one operation of as2650 */
static int size_of_operation(const char *op, const char *operand)
{
    static const char *const no_code[] = { "", "EQU", "ORG", "END", NULL };
    static const char *const one[] = {
        "RETC", "RETE", "RRR", "RRL", "SPSU", "SPSL", "LPSU", "LPSL", "REDD",
        "REDC", "WRTD", "WRTC", "NOP", "HALT", "DAR", NULL
    };
    static const char *const two[] = {
        "CPSL", "PPSL", "CPSU", "PPSU", "TPSL", "TPSU", "TMI", "ZBRR", "ZBSR",
        "REDE", "WRTE", NULL
    };
    char name[8];
    int  i, n = (int) strcspn(op, ",");

    snprintf(name, sizeof name, "%.*s", n, op);
    for (i = 0; no_code[i] != NULL; i++)
        if (strcmp(name, no_code[i]) == 0)
            return 0;
    if (strcmp(name, "DATA") == 0)
        return data_bytes(operand);
    if (strcmp(name, "RES") == 0)
        return atoi(operand);
    if (strcmp(name, "ACON") == 0)
        return 2;
    for (i = 0; one[i] != NULL; i++)
        if (strcmp(name, one[i]) == 0)
            return 1;
    for (i = 0; two[i] != NULL; i++)
        if (strcmp(name, two[i]) == 0)
            return 2;
    switch (name[strlen(name) - 1]) {
    case 'Z':
        return 1;                       /* register */
    case 'I':
    case 'R':
        return 2;                       /* immediate, relative */
    default:
        return 3;                       /* absolute */
    }
}

/* ------------------------------------------------------------------ output */

#define CHUNK_MAX   8192

static char chunk[CHUNK_MAX];           /* lines not yet written */
static int  chunk_length;               /* characters */
static long chunk_bytes;                /* size of the machine code */
static long pc;                         /* address of the chunk */

/* one line of assembler : label, operation, operand */
static void line(const char *label, const char *op, const char *format, ...)
{
    char    operand[80] = "";
    va_list ap;

    va_start(ap, format);
    vsnprintf(operand, sizeof operand, format, ap);
    va_end(ap);
    if (chunk_length > CHUNK_MAX - 120) {
        fprintf(stderr, "internal error : chunk too large\n");
        exit(1);
    }
    chunk_length += sprintf(chunk + chunk_length, "%-8s %-7s %s\n",
                            label, op, operand);
    chunk_bytes += size_of_operation(op, operand);
}

static void chunk_clear(void)
{
    chunk_length = 0;
    chunk_bytes = 0;
}

static void chunk_write(void)
{
    fwrite(chunk, 1, (size_t) chunk_length, out);
    pc += chunk_bytes;
    chunk_clear();
}

/* ------------------------------------------------------------------- pages */

/* address tables of the pages above the first one */
#define MAX_POINTERS 600

struct pointer {
    char symbol[20];
    int  offset;
};

static struct pointer pointers[MAX_POINTERS];
static int            npointers;        /* those of the current page */

/* operand of a direct data reference to symbol + offset */
static const char *data(const char *symbol, int offset)
{
    static char text[4][48];
    static int  next;
    char       *t = text[next++ & 3];
    int         page = (int) (pc >> 13), i;

    if (page == 0) {
        snprintf(t, sizeof text[0], offset ? "%s+%d" : "%s", symbol, offset);
        return t;
    }
    for (i = 0; i < npointers; i++)
        if (pointers[i].offset == offset && strcmp(pointers[i].symbol, symbol) == 0)
            break;
    if (i == npointers) {
        if (npointers == MAX_POINTERS) {
            fprintf(stderr, "too many variables used in one page\n");
            exit(1);
        }
        snprintf(pointers[i].symbol, sizeof pointers[i].symbol, "%s", symbol);
        pointers[i].offset = offset;
        npointers++;
    }
    snprintf(t, sizeof text[0], offset ? "*Z%d_%s_%d" : "*Z%d_%s",
             page, symbol, offset);
    return t;
}

/* the table of the current page, when it is left */
static void pointer_table(void)
{
    int page = (int) (pc >> 13), i;

    for (i = 0; i < npointers; i++) {
        const struct pointer *p = &pointers[i];
        char                  label_text[48];

        snprintf(label_text, sizeof label_text, p->offset ? "Z%d_%s_%d" : "Z%d_%s",
                 page, p->symbol, p->offset);
        if (p->offset)
            line(label_text, "ACON", "%s+%d", p->symbol, p->offset);
        else
            line(label_text, "ACON", "%s", p->symbol);
        chunk_write();
    }
    npointers = 0;
}

/* the areas which can hold code and texts */
struct area {
    long start, end;
};

static struct area areas[4];
static int         nareas, area;
static int         jumps;               /* labels J0, J1 ... */

static void add_area(long start, long end, long limit)
{
    if (end > limit)
        end = limit;
    if (end - start > 256) {
        areas[nareas].start = start;
        areas[nareas].end = end;
        nareas++;
    }
}

/* bytes to keep free at the end of the current area */
static long reserve(void)
{
    return 2L * npointers + 3;
}

/* go to the next area ; jump = 1 when the execution goes on */
static void vm_jump(const char *target);

static int next_area(int jump, int compact)
{
    char target[12];

    if (area + 1 >= nareas) {
        fprintf(stderr, "program too big for the memory\n");
        return 0;
    }
    area++;
    snprintf(target, sizeof target, "J%d", jumps++);
    if (jump) {
        chunk_clear();
        if (compact)
            vm_jump(target);
        else
            line("", "BCTA,UN", "%s", target);
        chunk_write();
    }
    pointer_table();
    pc = areas[area].start;
    chunk_clear();
    line("", "ORG", "H'%04lX'", pc);
    if (jump)
        line(target, "EQU", "$");
    chunk_write();
    return 1;
}

#define CODE(op, ...)  line("", op, __VA_ARGS__)

static const char *name(int sym)
{
    return prog->syms[sym].name;
}

static const char *label(int l)
{
    return prog->label_name[l];
}

/* R2 R3 = address of a symbol */
static void address(const char *symbol)
{
    CODE("LODI,R2", "%s/256", symbol);
    CODE("LODI,R3", "%s-%s/256*256", symbol, symbol);
}

static void call(const char *routine)
{
    CODE("BSTA,UN", "%s", routine);
}

static void call_with(const char *routine, const char *symbol)
{
    address(symbol);
    call(routine);
}

/* copy n bytes from one place to another */
static void copy(const char *to, const char *from, int bytes)
{
    int i;

    if (bytes > 2) {                    /* a loop is shorter */
        char loop[12];

        snprintf(loop, sizeof loop, "CPY%d", copies++);
        CODE("LODI,R1", "%d", bytes);
        line(loop, "LODA,R0", "%s,R1,-", data(from, 0));
        CODE("STRA,R0", "%s,R1", data(to, 0));
        CODE("BRNR,R1", "%s", loop);
        return;
    }
    for (i = 0; i < bytes; i++) {
        CODE("LODA,R0", "%s", data(from, i));
        CODE("STRA,R0", "%s", data(to, i));
    }
}

static int size_of(enum type type)
{
    return type == TY_FLOAT ? 4 : 2;
}

static void set_word(const char *to, int value)
{
    CODE("LODI,R0", "H'%02X'", (value >> 8) & 255);
    CODE("STRA,R0", "%s", data(to, 0));
    CODE("LODI,R0", "H'%02X'", value & 255);
    CODE("STRA,R0", "%s", data(to, 1));
}

/* the block at a symbol : source or destination of the next copy */
static void source(const char *symbol)
{
    call_with("SRCA", symbol);
}

static void destination(const char *symbol)
{
    call_with("DSTA", symbol);
}

/* copy a value from [PSRC] to [PDST] */
static void block_copy(enum type type)
{
    if (type == TY_STRING) {
        call("SCOPY");
    } else {
        CODE("LODI,R1", "%d", size_of(type));
        call("BCOPY");
    }
}

static void move(const struct instruction *i)
{
    const struct symbol *from = &prog->syms[i->a];

    if (from->kind == S_CONSTANT && from->type == TY_INT)
        set_word(name(i->d), (int) from->value & 0xFFFF);
    else if (from->type == TY_STRING) {
        source(from->name);
        destination(name(i->d));
        block_copy(TY_STRING);
    } else
        copy(name(i->d), from->name, size_of(prog->syms[i->d].type));
}

static void arithmetic(const struct instruction *i)
{
    static const char *const fop[] = { "FADD", "FSUB", "FMUL", "FDIV" };
    static const char *const iop[] = { "IADD", "ISUB", "IMUL", "" };
    int op = i->op - IR_ADD;

    if (prog->syms[i->d].type == TY_INT) {
        copy("IA", name(i->a), 2);
        copy("IB", name(i->b), 2);
        call(iop[op]);
        copy(name(i->d), "IA", 2);
    } else {
        call_with("FLDB", name(i->b));
        call_with("FLDA", name(i->a));
        call(fop[op]);
        call_with("FSTA", name(i->d));
    }
}

static void compare(const struct instruction *i)
{
    if (prog->syms[i->a].type == TY_STRING) {
        source(name(i->a));
        destination(name(i->b));
        call("SCMP");
    } else if (prog->syms[i->a].type == TY_INT) {
        copy("IA", name(i->a), 2);
        copy("IB", name(i->b), 2);
        call("ICMP");
    } else {
        call_with("FLDB", name(i->b));
        call_with("FLDA", name(i->a));
        call("FCMP");
    }
    CODE("ANDI,R0", "%d", i->mask);
    call("BOOL");
    copy(name(i->d), "IA", 2);
}

/* integer AND, OR (values are -1 or 0) and NOT */
static void logical(const struct instruction *i)
{
    int byte;

    for (byte = 0; byte < 2; byte++) {
        CODE("LODA,R0", "%s", data(name(i->a), byte));
        if (i->op == IR_NOT)
            CODE("EORI,R0", "H'FF'");
        else
            CODE(i->op == IR_AND ? "ANDA,R0" : "IORA,R0", "%s",
                 data(name(i->b), byte));
        CODE("STRA,R0", "%s", data(name(i->d), byte));
    }
}

static void print(int sym)
{
    switch (prog->syms[sym].type) {
    case TY_FLOAT:
        call_with("FLDA", name(sym));
        call("PRFLT");
        break;
    case TY_INT:
        copy("IA", name(sym), 2);
        call("ITOF");
        call("PRFLT");
        break;
    case TY_STRING:
        call_with("PRSTR", name(sym));
        break;
    }
}

/* R2 R3 = address of an array element */
static void element(const struct instruction *i)
{
    char descriptor[20];

    copy("IA", name(i->b), 2);
    if (i->mask >= 0)
        copy("IB", name(i->mask), 2);
    snprintf(descriptor, sizeof descriptor, "D%s", name(i->a));
    call_with("ARRADR", descriptor);
}

static void load(const struct instruction *i)
{
    element(i);
    call("SRCA");
    destination(name(i->d));
    block_copy(prog->syms[i->a].type);
}

static void store(const struct instruction *i)
{
    element(i);
    call("DSTA");
    source(name(i->d));
    block_copy(prog->syms[i->a].type);
}

static void function(const struct instruction *i)
{
    static const char *const routine[] = {
        "FNABS", "FNSGN", "FNINT", "FNROUND", "FNSQR", "FNRND"
    };
    static const char *const code[] = {
        "FSIN", "FCOS", "FTAN", "FATN", "FLOG", "FEXP"
    };

    if (prog->syms[i->d].type == TY_INT) {
        copy("IA", name(i->a), 2);
        call(i->mask == F_ABS ? "IABS" : "ISGN");
        copy(name(i->d), "IA", 2);
        return;
    }
    call_with("FLDA", name(i->a));
    if (i->mask < F_SIN) {
        call(routine[i->mask]);
    } else {
        CODE("LODI,R0", "%s", code[i->mask - F_SIN]);
        CODE("STRA,R0", "%s", data("FCODE", 0));
        call("MATHFN");
    }
    call_with("FSTA", name(i->d));
}

/* the string functions : source PSRC, destination PDST */
static void string_operation(const struct instruction *i)
{
    switch (i->op) {
    case IR_APPEND:
        source(name(i->a));
        destination(name(i->d));
        call("SAPP");
        break;
    case IR_SUBSTRING:
    case IR_RIGHT:
        source(name(i->a));
        if (i->op == IR_SUBSTRING)
            copy("IA", name(i->b), 2);
        copy("IB", name(i->mask), 2);
        destination(name(i->d));
        call(i->op == IR_SUBSTRING ? "SSUB" : "SRIGHT");
        break;
    case IR_LEN:
    case IR_ASC:
        source(name(i->a));
        call(i->op == IR_LEN ? "SLENF" : "SASC");
        call("ITOF");
        call_with("FSTA", name(i->d));
        break;
    case IR_CHR:
        copy("IA", name(i->a), 2);
        destination(name(i->d));
        call("SCHR");
        break;
    case IR_STR:
        call_with("FLDA", name(i->a));
        destination(name(i->d));
        call("SSTR");
        break;
    case IR_VAL:
        source(name(i->a));
        call("SVAL");
        call_with("FSTA", name(i->d));
        break;
    default:
        break;
    }
}

static void input(const struct instruction *i)
{
    enum type type = prog->syms[i->d].type;

    if (type == TY_STRING) {
        destination(name(i->d));
        CODE("LODI,R1", "%d", i->mask);
        call("INPSTR");
        return;
    }
    CODE("LODI,R1", "%d", i->mask);
    call("INPNUM");
    if (type == TY_FLOAT) {
        call_with("FSTA", name(i->d));
    } else {
        call("FTOI");
        copy(name(i->d), "IA", 2);
    }
}

static void instruction(const struct instruction *i)
{
    char ret[12];

    switch (i->op) {
    case IR_LINE:
        set_word("LINENO", i->a);
        break;
    case IR_LABEL:
        line(label(i->a), "EQU", "$");
        break;
    case IR_JUMP:
        CODE("BCTA,UN", "%s", label(i->a));
        break;
    case IR_JZERO:
    case IR_JNZERO:
        CODE("LODA,R0", "%s", data(name(i->b), 0));
        CODE("IORA,R0", "%s", data(name(i->b), 1));
        CODE(i->op == IR_JZERO ? "BCTA,EQ" : "BCFA,EQ", "%s", label(i->a));
        break;
    case IR_BREAK:
        call("CHKBRK");
        break;
    case IR_GOSUB:
        snprintf(ret, sizeof ret, "RET%d", returns++);
        address(ret);
        call("GPUSH");
        CODE("BCTA,UN", "%s", label(i->a));
        line(ret, "EQU", "$");
        break;
    case IR_RETURN:
        CODE("BCTA,UN", "GRET");
        break;
    case IR_END:
        CODE("BCTA,UN", "RTEND");
        break;
    case IR_MOVE:
        move(i);
        break;
    case IR_ITOF:
        copy("IA", name(i->a), 2);
        call("ITOF");
        call_with("FSTA", name(i->d));
        break;
    case IR_FTOI:
        call_with("FLDA", name(i->a));
        call("FTOI");
        copy(name(i->d), "IA", 2);
        break;
    case IR_ADD:
    case IR_SUB:
    case IR_MUL:
    case IR_DIV:
        arithmetic(i);
        break;
    case IR_NEG:
        if (prog->syms[i->d].type == TY_INT) {
            copy("IA", name(i->a), 2);
            call("INEG");
            copy(name(i->d), "IA", 2);
        } else {
            call_with("FLDA", name(i->a));
            call("FNEG");
            call_with("FSTA", name(i->d));
        }
        break;
    case IR_COMPARE:
        compare(i);
        break;
    case IR_AND:
    case IR_OR:
    case IR_NOT:
        logical(i);
        break;
    case IR_POWER:
        call_with("FLDB", name(i->b));
        call_with("FLDA", name(i->a));
        call("RPOW");
        call_with("FSTA", name(i->d));
        break;
    case IR_FUNCTION:
        function(i);
        break;
    case IR_LOAD:
        load(i);
        break;
    case IR_STORE:
        store(i);
        break;
    case IR_TRUNCATE:
        call_with("FLDA", name(i->a));
        call("FTRUNC");
        copy(name(i->d), "IA", 2);
        break;
    case IR_APPEND:
    case IR_SUBSTRING:
    case IR_RIGHT:
    case IR_LEN:
    case IR_ASC:
    case IR_CHR:
    case IR_STR:
    case IR_VAL:
        string_operation(i);
        break;
    case IR_INPUT_START:
        if (i->a >= 0)
            call_with("PRSTR", name(i->a));
        call("INPBEG");
        break;
    case IR_INPUT:
        input(i);
        break;
    case IR_READ:
        destination(name(i->d));
        call("SREAD");
        break;
    case IR_RESTORE:
        call("RESTOR");
        break;
    case IR_PRINT_COLUMN:
        copy("IA", name(i->a), 2);
        call("PRCOL");
        break;
    case IR_PRINT:
        print(i->a);
        break;
    case IR_PRINT_TAB:
        call("PRTAB");
        break;
    case IR_PRINT_NL:
        call("CRLF");
        break;
    }
}

/* a float constant : sign and exponent (64 = units), 6 BCD digits */
static void float_constant(const struct symbol *s)
{
    char text[32];
    int  head = 0, d1 = 0, d2 = 0, d3 = 0;

    if (s->value != 0) {
        snprintf(text, sizeof text, "%.5e", fabs(s->value));
        head = 64 + atoi(strchr(text, 'e') + 1);
        if (head < 0 || head > 127) {
            fprintf(stderr, "constant out of range : %g\n", s->value);
            exit(1);
        }
        if (s->value < 0)
            head |= 0x80;
        d1 = (text[0] - '0') * 16 + text[2] - '0';
        d2 = (text[3] - '0') * 16 + text[4] - '0';
        d3 = (text[5] - '0') * 16 + text[6] - '0';
    }
    line(s->name, "DATA", "H'%02X,%02X,%02X,%02X'", head, d1, d2, d3);
}

/* a string constant : its length, then the character codes */
static void string_constant(const struct symbol *s)
{
    int  length = (int) strlen(s->text), i, n = 0;
    char bytes[64] = "";

    line(s->name, "DATA", "%d", length);
    for (i = 0; i < length; i++) {
        n += sprintf(bytes + n, "%s%d", n ? "," : "", (unsigned char) s->text[i]);
        if (i % 12 == 11 || i == length - 1) {
            CODE("DATA", "%s", bytes);
            n = 0;
        }
    }
}

#define CODE_START  0x0440
#define MATH_BASE   0x2000
#define DATA_END    option_memtop

/* log2 of the size of a string buffer, for the descriptors of arrays */
static int string_shift(void)
{
    int shift = 0;

    while ((1 << shift) < option_string)
        shift++;
    return shift;
}

static int element_size(enum type type)
{
    return type == TY_STRING ? option_string : size_of(type);
}

/*
 * The buffers and the arrays of one type, from address ; define = 0 only
 * measures. Returns the next address.
 */
static long place(long address, enum type type, int define)
{
    int i;

    for (i = 0; i < prog->nsyms; i++) {
        const struct symbol *s = &prog->syms[i];
        long                 bytes;

        if (s->type != type || s->kind == S_CONSTANT || s->kind == S_DATA)
            continue;
        if (s->kind == S_ARRAY)
            bytes = (long) element_size(type) * s->n1 * (s->n2 ? s->n2 : 1);
        else if (type == TY_STRING)
            bytes = element_size(type);
        else
            continue;                       /* numbers : first page */
        if (define)
            fprintf(out, "%-8s %-7s H'%04lX'\n", s->name, "EQU", address);
        address += bytes;
    }
    return address;
}

static void descriptor(const struct symbol *s)
{
    char label_text[20];
    int  shift = s->type == TY_STRING ? string_shift() : s->type == TY_FLOAT ? 2 : 1;

    snprintf(label_text, sizeof label_text, "D%s", s->name);
    line(label_text, "ACON", "%s", s->name);
    CODE("DATA", "H'%02X,%02X,%02X,%02X,%02X'", s->n1 >> 8, s->n1 & 255,
         s->n2 >> 8, s->n2 & 255, shift);
}

/*
 * Copy the lines of the runtime between *>name and *<name (out may be
 * NULL) ; returns the number of bytes they occupy.
 */
static long runtime_part(FILE *runtime, const char *part, int copy_it)
{
    char buffer[256];
    int  inside = 0;
    long bytes = 0;

    rewind(runtime);
    while (fgets(buffer, sizeof buffer, runtime) != NULL) {
        char text[256], *first, *second, *operand;

        if (buffer[0] == '*' && (buffer[1] == '>' || buffer[1] == '<')) {
            size_t n = strcspn(part, ">");

            if (strncmp(buffer + 2, part, n) == 0 &&
                (buffer[2 + n] == '\n' || buffer[2 + n] == '\r' || buffer[2 + n] == '\0'))
                inside = buffer[1] == '>';
            continue;
        }
        if (!inside)
            continue;
        if (copy_it)
            fputs(buffer, out);
        if (buffer[0] == '*')
            continue;

        /* measure the line : [label] operation operand */
        strcpy(text, buffer);
        text[strcspn(text, "\r\n")] = '\0';
        first = text;
        if (*first != ' ')
            first += strcspn(first, " ");
        first += strspn(first, " ");
        second = first + strcspn(first, " ");
        if (*second != '\0')
            *second++ = '\0';
        operand = second + strspn(second, " ");
        if (strcmp(first, "ORG") != 0)
            bytes += size_of_operation(first, operand);
    }
    return bytes;
}

/* ------------------------------------------------- compact target (2650p) */

/* the operations, in the order of VMTAB ; the handlers are H_xxx */
#define VM_OPERATIONS(X) \
    X(FADD, 0) X(FSUB, 0) X(FMUL, 0) X(FDIV, 0) X(IADD, 0) X(ISUB, 0)     \
    X(IMUL, 0) X(FCMP, 0) X(ICMP, 0) X(SCMP, 0) X(AND, 0) X(OR, 0)        \
    X(NOT, 0) X(FNEG, 0) X(INEG, 0) X(IABS, 0) X(ISGN, 0) X(ITOF, 0)      \
    X(FTOI, 0) X(MOV4, 0) X(MOV2, 0) X(MOVS, 0) X(IDX1, 0) X(IDX2, 0)     \
    X(GET4, 0) X(GET2, 0) X(GETS, 0) X(PUT4, 0) X(PUT2, 0) X(PUTS, 0)     \
    X(LINE, 0) X(JMP, 0) X(JZ, 0) X(JNZ, 0) X(BRK, 0) X(GOSUB, 0)         \
    X(RET, 0) X(END, 0) X(PRF, 0) X(PRI, 0) X(PRS, 0) X(TAB, 0)           \
    X(COL, 0) X(NL, 0) X(APP, 0) X(SUB, 0) X(RIGHT, 0) X(LEN, 0)          \
    X(ASC, 0) X(CHR, 0) X(STR, 0) X(VAL, 1) X(TRUNC, 0) X(READ, 3) X(RESTOR, 3) \
    X(INP, 1) X(INB, 1) X(INF, 1) X(INI, 1) X(INS, 1)                     \
    X(POW, 2) X(ABS, 2) X(SGN, 2) X(INT, 2) X(ROUND, 2) X(SQR, 2)         \
    X(RND, 2) X(SIN, 2) X(COS, 2) X(TAN, 2) X(ATN, 2) X(LOG, 2) X(EXP, 2)

struct vm_operation {
    const char *name;
    int         part;                   /* 0 always, 1 INPUT, 2 maths, 3 DATA */
};

#define VM_ENTRY(name, part) { #name, part },
static const struct vm_operation vm_operations[] = { VM_OPERATIONS(VM_ENTRY) };
#define VM_COUNT ((int) (sizeof vm_operations / sizeof vm_operations[0]))

static void operation(const char *op_name)
{
    CODE("DATA", "O_%s", op_name);
}

static void operand(const char *symbol)
{
    CODE("ACON", "%s", symbol);
}

static void byte_operand(int value)
{
    CODE("DATA", "%d", value);
}

/* operation with up to three addresses, NULL : none */
static void vm(const char *op_name, const char *x, const char *y, const char *z)
{
    operation(op_name);
    if (x != NULL)
        operand(x);
    if (y != NULL)
        operand(y);
    if (z != NULL)
        operand(z);
}

static const char *by_type(enum type type, const char *f, const char *i,
                           const char *t)
{
    return type == TY_FLOAT ? f : type == TY_INT ? i : t;
}

static void vm_index(const struct instruction *i)
{
    char descriptor[20];

    snprintf(descriptor, sizeof descriptor, "D%s", name(i->a));
    if (i->mask < 0)
        vm("IDX1", name(i->b), descriptor, NULL);
    else
        vm("IDX2", name(i->b), name(i->mask), descriptor);
}

static void vm_instruction(const struct instruction *i)
{
    static const char *const fop[] = { "FADD", "FSUB", "FMUL", "FDIV" };
    static const char *const iop[] = { "IADD", "ISUB", "IMUL", "" };
    static const char *const functions[] = {
        "ABS", "SGN", "INT", "ROUND", "SQR", "RND",
        "SIN", "COS", "TAN", "ATN", "LOG", "EXP"
    };
    char      number[12];
    enum type type;

    switch (i->op) {
    case IR_LINE:
        snprintf(number, sizeof number, "%d", i->a);
        vm("LINE", number, NULL, NULL);
        break;
    case IR_LABEL:
        line(label(i->a), "EQU", "$");
        break;
    case IR_JUMP:
        vm("JMP", label(i->a), NULL, NULL);
        break;
    case IR_JZERO:
        vm("JZ", name(i->b), label(i->a), NULL);
        break;
    case IR_JNZERO:
        vm("JNZ", name(i->b), label(i->a), NULL);
        break;
    case IR_BREAK:
        operation("BRK");
        break;
    case IR_GOSUB:
        vm("GOSUB", label(i->a), NULL, NULL);
        break;
    case IR_RETURN:
        operation("RET");
        break;
    case IR_END:
        operation("END");
        break;
    case IR_MOVE:
        type = prog->syms[i->d].type;
        vm(by_type(type, "MOV4", "MOV2", "MOVS"), name(i->a), name(i->d), NULL);
        break;
    case IR_ITOF:
        vm("ITOF", name(i->a), name(i->d), NULL);
        break;
    case IR_FTOI:
        vm("FTOI", name(i->a), name(i->d), NULL);
        break;
    case IR_ADD:
    case IR_SUB:
    case IR_MUL:
    case IR_DIV:
        vm(prog->syms[i->d].type == TY_INT ? iop[i->op - IR_ADD]
                                           : fop[i->op - IR_ADD],
           name(i->b), name(i->a), name(i->d));
        break;
    case IR_POWER:
        vm("POW", name(i->b), name(i->a), name(i->d));
        break;
    case IR_NEG:
        vm(prog->syms[i->d].type == TY_INT ? "INEG" : "FNEG",
           name(i->a), name(i->d), NULL);
        break;
    case IR_COMPARE:
        type = prog->syms[i->a].type;
        operation(by_type(type, "FCMP", "ICMP", "SCMP"));
        byte_operand(i->mask);
        operand(name(type == TY_STRING ? i->a : i->b));
        operand(name(type == TY_STRING ? i->b : i->a));
        operand(name(i->d));
        break;
    case IR_AND:
    case IR_OR:
        vm(i->op == IR_AND ? "AND" : "OR", name(i->b), name(i->a), name(i->d));
        break;
    case IR_NOT:
        vm("NOT", name(i->a), name(i->d), NULL);
        break;
    case IR_FUNCTION:
        if (prog->syms[i->d].type == TY_INT)
            vm(i->mask == F_ABS ? "IABS" : "ISGN", name(i->a), name(i->d), NULL);
        else
            vm(functions[i->mask], name(i->a), name(i->d), NULL);
        break;
    case IR_LOAD:
        vm_index(i);
        vm(by_type(prog->syms[i->a].type, "GET4", "GET2", "GETS"),
           name(i->d), NULL, NULL);
        break;
    case IR_STORE:
        vm_index(i);
        vm(by_type(prog->syms[i->a].type, "PUT4", "PUT2", "PUTS"),
           name(i->d), NULL, NULL);
        break;
    case IR_TRUNCATE:
        vm("TRUNC", name(i->a), name(i->d), NULL);
        break;
    case IR_APPEND:
        vm("APP", name(i->a), name(i->d), NULL);
        break;
    case IR_SUBSTRING:
        vm("SUB", name(i->a), name(i->b), name(i->mask));
        operand(name(i->d));
        break;
    case IR_RIGHT:
        vm("RIGHT", name(i->a), name(i->mask), name(i->d));
        break;
    case IR_LEN:
    case IR_ASC:
    case IR_CHR:
    case IR_STR:
    case IR_VAL:
        vm(i->op == IR_LEN ? "LEN" : i->op == IR_ASC ? "ASC" :
           i->op == IR_CHR ? "CHR" : i->op == IR_STR ? "STR" : "VAL",
           name(i->a), name(i->d), NULL);
        break;
    case IR_INPUT_START:
        if (i->a >= 0)
            vm("INP", name(i->a), NULL, NULL);
        else
            operation("INB");
        break;
    case IR_INPUT:
        type = prog->syms[i->d].type;
        operation(by_type(type, "INF", "INI", "INS"));
        byte_operand(i->mask);
        operand(name(i->d));
        break;
    case IR_READ:
        vm("READ", name(i->d), NULL, NULL);
        break;
    case IR_RESTORE:
        operation("RESTOR");
        break;
    case IR_PRINT:
        vm(by_type(prog->syms[i->a].type, "PRF", "PRI", "PRS"),
           name(i->a), NULL, NULL);
        break;
    case IR_PRINT_TAB:
        operation("TAB");
        break;
    case IR_PRINT_COLUMN:
        vm("COL", name(i->a), NULL, NULL);
        break;
    case IR_PRINT_NL:
        operation("NL");
        break;
    }
}

/* the codes of the operations and the table of the handlers */
static void vm_table(void)
{
    int i;

    for (i = 0; i < VM_COUNT; i++)
        fprintf(out, "O_%-6s EQU     %d\n", vm_operations[i].name, 2 * i);
    line("VMTAB", "EQU", "$");
    for (i = 0; i < VM_COUNT; i++) {
        int part = vm_operations[i].part;

        if ((part == 1 && !prog->uses_input) || (part == 2 && !prog->uses_math) ||
            (part == 3 && !prog->uses_data))
            CODE("ACON", "%s", "0");
        else
            CODE("ACON", "H_%s", vm_operations[i].name);
        chunk_write();
    }
}

/* a jump inside the compact code */
static void vm_jump(const char *target)
{
    vm("JMP", target, NULL, NULL);
}

/*
 * The DATA items, one string after the other. Where the next one cannot
 * follow, H'FF' and its address ; H'FE' after the last one. 3 bytes are
 * always kept free for the link.
 */
static int data_stream(int compact)
{
    int i, links = 0;

    fprintf(out, "*\n*  DATA\n*\n");
    line("DSTART", "EQU", "$");
    chunk_write();
    for (i = 0; i < prog->nsyms; i++) {
        const struct symbol *s = &prog->syms[i];
        long                 end;
        char                 link[16];

        if (s->kind != S_DATA)
            continue;
        string_constant(s);
        end = pc + chunk_bytes + 3;
        chunk_clear();
        if ((compact && (pc >> 13) != ((end - 1) >> 13)) ||
            end + reserve() > areas[area].end) {
            snprintf(link, sizeof link, "DL%d", links++);
            CODE("DATA", "%s", "H'FF'");
            CODE("ACON", "%s", link);
            chunk_write();
            if (compact && (((pc >> 13) + 1) << 13) < areas[area].end) {
                pc = ((pc >> 13) + 1) << 13;
                fprintf(out, "         ORG     H'%04lX'\n", pc);
            } else if (!next_area(0, compact)) {
                return 0;
            }
            line(link, "EQU", "$");
        }
        string_constant(s);
        chunk_write();
    }
    CODE("DATA", "%s", "H'FE'");
    chunk_write();
    return 1;
}

static int generate(FILE *output, FILE *runtime, const struct program *program,
                    int compact)
{
    long data_size, data_base, after_math;
    int  i, c;

    out = output;
    prog = program;
    npointers = nareas = area = jumps = returns = copies = 0;

    /* strings and arrays, at the top of the memory */
    data_size = prog->uses_input ? INBUF_SIZE : 0;
    for (c = TY_FLOAT; c <= TY_STRING; c++)
        data_size = place(data_size, (enum type) c, 0);
    if (data_size > DATA_END - 0x2000) {
        fprintf(stderr, "not enough memory : strings and arrays need %ld bytes, "
                "%ld are free\n", data_size, DATA_END - 0x2000);
        return 1;
    }
    data_base = data_size ? (DATA_END - data_size) & ~255L : DATA_END;

    fprintf(out, "WRAPV    EQU     %d                 option -w : integers wrap around\n", option_wrap);
    fprintf(out, "SMAX     EQU     %d                 longest string\n", option_string - 1);
    pc = CODE_START + runtime_part(runtime, "CORE", 1);
    if (prog->uses_input)
        pc += runtime_part(runtime, "INPUT", 1);
    if (prog->uses_data)
        pc += runtime_part(runtime, "READ", 1);
    if (compact) {
        pc += runtime_part(runtime, "VM>", 1);
        if (prog->uses_input)
            pc += runtime_part(runtime, "VMINPUT", 1);
        if (prog->uses_math)
            pc += runtime_part(runtime, "VMMATH", 1);
        if (prog->uses_data)
            pc += runtime_part(runtime, "VMREAD", 1);
    }
    after_math = MATH_BASE;
    if (prog->uses_math)
        after_math += runtime_part(runtime, "MATH", 0);

    if (data_size) {
        long address = data_base;

        fprintf(out, "*\n*  Strings and arrays\n*\n");
        if (prog->uses_input) {
            fprintf(out, "INBUF    EQU     H'%04lX'\n", address);
            address += INBUF_SIZE;
        }
        address = place(address, TY_STRING, 1);
        address = place(address, TY_FLOAT, 1);
        place(address, TY_INT, 1);
    }

    fprintf(out, "*\n*  Variables of the program, cleared at start\n*\n");
    chunk_clear();
    line("VARBEG", "EQU", "$");
    for (i = 0; i < prog->nsyms; i++)
        if ((prog->syms[i].kind == S_VARIABLE || prog->syms[i].kind == S_TEMPORARY) &&
            prog->syms[i].type != TY_STRING)
            line(prog->syms[i].name, "RES", "%d", size_of(prog->syms[i].type));
    line("VAREND", "EQU", "$");
    chunk_write();

    fprintf(out, "*\n*  Numeric constants and arrays\n*\n");
    for (i = 0; i < prog->nsyms; i++) {
        const struct symbol *s = &prog->syms[i];

        if (s->kind == S_ARRAY)
            descriptor(s);
        else if (s->kind == S_CONSTANT && s->type == TY_FLOAT)
            float_constant(s);
        else if (s->kind == S_CONSTANT && s->type == TY_INT) {
            c = (int) s->value & 0xFFFF;
            line(s->name, "DATA", "H'%02X,%02X'", c >> 8, c & 255);
        }
        chunk_write();
    }

    if (compact) {
        chunk_clear();
        vm_table();
        /* the compact code goes through the page boundaries */
        if (prog->uses_math) {
            add_area(pc, 0x2000, data_base);
            add_area(after_math, DATA_END, data_base);
        } else {
            add_area(pc, DATA_END, data_base);
        }
    } else {
        add_area(pc, 0x2000, data_base);
        add_area(after_math, 0x4000, data_base);
        add_area(0x4000, 0x6000, data_base);
        add_area(0x6000, DATA_END, data_base);
    }
    if (nareas == 0 || areas[0].start != pc) {
        fprintf(stderr, "no room in the first page : too many variables\n");
        return 1;
    }

    fprintf(out, "*\n*  Program\n*\n");
    line("MAIN", "EQU", "$");
    call("RTINIT");
    if (prog->uses_data)
        call("RESTOR");
    if (data_size) {
        set_word("P", (int) data_base);
        set_word("PEND", (int) (data_base + data_size));
        call("MEMCLR");
    }
    if (compact) {
        CODE("LODI,R0", "%s", "PSTART/256");
        CODE("STRA,R0", "%s", "PIP");
        CODE("LODI,R0", "%s", "PSTART-PSTART/256*256");
        CODE("STRA,R0", "%s", "PIP+1");
        CODE("BCTA,UN", "%s", "VMLOOP");
        line("PSTART", "EQU", "$");
    }
    chunk_write();

    for (i = 0; i < prog->nins; i++) {
        /* generate ; if it does not fit, do it again in the next area */
        for (;;) {
            int saved_pointers = npointers, saved_returns = returns;
            int saved_copies = copies;

            if (compact)
                vm_instruction(&prog->ins[i]);
            else
                instruction(&prog->ins[i]);
            if (pc + chunk_bytes + reserve() <= areas[area].end)
                break;
            npointers = saved_pointers;
            returns = saved_returns;
            copies = saved_copies;
            chunk_clear();
            if (!next_area(1, compact))
                return 1;
        }
        chunk_write();
    }

    /* the table of the last page of code, then the texts */
    pointer_table();
    fprintf(out, "*\n*  Texts\n*\n");
    for (i = 0; i < prog->nsyms; i++) {
        const struct symbol *s = &prog->syms[i];

        if (s->kind != S_CONSTANT || s->type != TY_STRING)
            continue;
        for (;;) {
            string_constant(s);
            /* a string is read with an index : it stays in one page */
            if (compact && (pc >> 13) != ((pc + chunk_bytes - 1) >> 13)) {
                chunk_clear();
                pc = ((pc >> 13) + 1) << 13;
                fprintf(out, "         ORG     H'%04lX'\n", pc);
                string_constant(s);
            }
            if (pc + chunk_bytes <= areas[area].end)
                break;
            chunk_clear();
            if (!next_area(0, compact))
                return 1;
        }
        chunk_write();
    }

    if (prog->uses_data && !data_stream(compact))
        return 1;

    if (prog->uses_math) {
        fprintf(out, "         ORG     H'%04X'\n", MATH_BASE);
        runtime_part(runtime, "MATH", 1);
    }
    fprintf(out, "         END     H'0440'\n");
    return 0;
}

static int generate_native(FILE *output, FILE *runtime,
                           const struct program *program)
{
    return generate(output, runtime, program, 0);
}

static int generate_compact(FILE *output, FILE *runtime,
                            const struct program *program)
{
    return generate(output, runtime, program, 1);
}

const struct backend backend_2650  = { "2650n", "rt2650.asm", generate_native };
const struct backend backend_2650p = { "2650p", "rt2650.asm", generate_compact };
