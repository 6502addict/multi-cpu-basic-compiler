/*
 * be8080.c : intermediate code -> source for z80asm -8 (Intel 8080, so the
 * programs run on the 8085 too).
 *
 * The compiled program is a list of operations of a small virtual machine
 * (the same compact code as the other targets), run by the runtime
 * rt8080.asm which is copied in front of it.  Two machines :
 *
 *   Altair 8800 (default, option -e altair) : 88-2SIO at ports 10H and 11H,
 *      ALTMON at F800.  The program is at 0100, it is loaded with the L
 *      command L0 of ALTMON (Intel HEX) and started with G0100.
 *   Alcyane A6E (option -e alcyane) : 8251 at ports 90H and D0H, RAM from
 *      2000.  The program is at 2000.
 *
 *   CP/M (option -e cpm) : a .COM file, the console through the BDOS, the
 *      end is a warm boot.  The program is at 0100.
 *
 *   start - ...   runtime (variables first), constants, code, texts, then
 *                 the variables of the program
 *   ... - top     the stack grows down from DBASE, above it : the input
 *                 buffer, the strings and the arrays
 */
#include <math.h>
#include <stdarg.h>
#include <stdlib.h>
#include <string.h>
#include "basc.h"

#define CODE_START  (option_alcyane ? 0x2000 : 0x0100)
#define CODE_MIN    (CODE_START + 0x2000)    /* room kept for the runtime and the program */
#define STACK_SIZE  256
#define DATA_END    option_memtop

static FILE                 *out;
static const struct program *prog;

/* one line of assembler : label, operation, operand */
static void line(const char *label, const char *op, const char *format, ...)
{
    char    operand[160] = "", text[64] = "";
    va_list ap;

    va_start(ap, format);
    vsnprintf(operand, sizeof operand, format, ap);
    va_end(ap);
    if (label[0] != 0)
        snprintf(text, sizeof text, "%s:", label);
    fprintf(out, "%-10s %-7s %s\n", text, op, operand);
}

/* name = value, an absolute symbol */
static void equate(const char *symbol, const char *format, ...)
{
    char    value[96] = "";
    va_list ap;

    va_start(ap, format);
    vsnprintf(value, sizeof value, format, ap);
    va_end(ap);
    fprintf(out, "%-10s EQU    %s\n", symbol, value);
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

static int size_of(enum type type)
{
    return type == TY_FLOAT ? 4 : 2;
}

/* the floating point constants are packed BCD : sign and exponent, 6 digits */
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
    line(s->name, "DB", "0%02XH,0%02XH,0%02XH,0%02XH", head, d1, d2, d3);
}

/* a string constant : its length, then the character codes */
static void string_constant(const struct symbol *s)
{
    int  length = (int) strlen(s->text), i, n = 0;
    char bytes[96] = "";

    line(s->name, "DB", "%d", length);
    for (i = 0; i < length; i++) {
        n += sprintf(bytes + n, "%s%d", n ? "," : "", (unsigned char) s->text[i]);
        if (i % 12 == 11 || i == length - 1) {
            CODE("DB", "%s", bytes);
            n = 0;
        }
    }
}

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
            continue;                       /* numbers : with the runtime */
        if (define)
            equate(s->name, "0%04lXH", address);
        address += bytes;
    }
    return address;
}

static void descriptor(const struct symbol *s)
{
    char label_text[20];
    int  shift = s->type == TY_STRING ? string_shift() : s->type == TY_FLOAT ? 2 : 1;

    snprintf(label_text, sizeof label_text, "D%s", s->name);
    line(label_text, "DW", "%s", s->name);
    CODE("DW", "%d, %d", s->n1, s->n2);
    CODE("DB", "%d", shift);
}

/*
 * Copy the lines of the runtime between *>name and *<name.
 */
static void runtime_part(FILE *runtime, const char *part)
{
    char buffer[256];
    int  inside = 0;

    rewind(runtime);
    while (fgets(buffer, sizeof buffer, runtime) != NULL) {
        if (buffer[0] == ';' && (buffer[1] == '>' || buffer[1] == '<')) {
            size_t n = strlen(part);

            if (strncmp(buffer + 2, part, n) == 0 &&
                (buffer[2 + n] == '\n' || buffer[2 + n] == '\r' || buffer[2 + n] == '\0'))
                inside = buffer[1] == '>';
            continue;
        }
        if (inside)
            fputs(buffer, out);
    }
}

/* ---------------------------------------------------- the compact code */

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
    CODE("DB", "O%s", op_name);
}

static void operand(const char *symbol)
{
    CODE("DW", "%s", symbol);
}

static void byte_operand(int value)
{
    CODE("DB", "%d", value);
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
        fprintf(out, "%s:\n", label(i->a));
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

    for (i = 0; i < VM_COUNT; i++) {
        char symbol[16];

        snprintf(symbol, sizeof symbol, "O%s", vm_operations[i].name);
        equate(symbol, "%d", 2 * i);
    }
    fprintf(out, "VMTAB:\n");
    for (i = 0; i < VM_COUNT; i++) {
        int part = vm_operations[i].part;

        if ((part == 1 && !prog->uses_input) || (part == 2 && !prog->uses_math) ||
            (part == 3 && !prog->uses_data))
            CODE("DW", "%s", "0");
        else
            CODE("DW", "H%s", vm_operations[i].name);
    }
}

/*
 * The DATA items, one string after the other, $FE after the last one.
 * There is no page : the items are all together, no link is needed.
 */
static void data_stream(void)
{
    int i;

    fprintf(out, ";\n;  DATA\n;\n");
    fprintf(out, "DSTART:\n");
    for (i = 0; i < prog->nsyms; i++)
        if (prog->syms[i].kind == S_DATA)
            string_constant(&prog->syms[i]);
    CODE("DB", "%s", "0FEH");
}

static int generate(FILE *output, FILE *runtime, const struct program *program)
{
    long data_size, data_base;
    int  i, c;

    out = output;
    prog = program;

    /* strings and arrays, at the top of the memory */
    data_size = prog->uses_input ? INBUF_SIZE : 0;
    for (c = TY_FLOAT; c <= TY_STRING; c++)
        data_size = place(data_size, (enum type) c, 0);
    if (data_size > DATA_END - CODE_MIN) {
        fprintf(stderr, "not enough memory : strings and arrays need %ld bytes, "
                "%ld are free\n", data_size, DATA_END - CODE_MIN);
        return 1;
    }
    data_base = data_size ? (DATA_END - data_size) & ~255L : DATA_END;

    fprintf(out, ";  basc -t 8080p : program for the %s\n"
                 ";  z80asm -8 -fh -o prog.hex prog.s   (Intel hex)\n"
                 ";  loaded at %04XH, started with G %X\n;\n",
            option_alcyane ? "Alcyane A6E (8251)" :
            option_cpm ? "CP/M 2.2" : "Altair 8800 (88-2SIO, ALTMON)",
            CODE_START, CODE_START);
    fprintf(out, "         .8080\n");
    equate("ALCYANE", "%d", option_alcyane);
    equate("CPM", "%d", option_cpm);
    equate("MEMTOP", "0%04lXH", (long) DATA_END);
    equate("DBASE", "0%04lXH", data_base);
    equate("WRAPV", "%d", option_wrap);
    equate("SMAX", "%d", option_string - 1);
    if (data_size) {
        long address = data_base;

        fprintf(out, ";\n;  Strings and arrays\n;\n");
        if (prog->uses_input) {
            equate("INBUF", "0%04lXH", address);
            address += INBUF_SIZE;
        }
        address = place(address, TY_STRING, 1);
        address = place(address, TY_FLOAT, 1);
        place(address, TY_INT, 1);
    }
    fprintf(out, "         ORG    0%04XH\n", CODE_START);
    CODE("JMP", "MAIN");
    runtime_part(runtime, "ZP");
    if (prog->uses_math)
        runtime_part(runtime, "ZPMATH");
    runtime_part(runtime, "BARE");
    runtime_part(runtime, "CORE");
    if (prog->uses_input)
        runtime_part(runtime, "INPUT");
    if (prog->uses_data)
        runtime_part(runtime, "READ");
    runtime_part(runtime, "VM");
    if (prog->uses_input)
        runtime_part(runtime, "VMINPUT");
    if (prog->uses_math)
        runtime_part(runtime, "VMMATH");
    if (prog->uses_data)
        runtime_part(runtime, "VMREAD");
    if (prog->uses_math)
        runtime_part(runtime, "MATH");

    fprintf(out, ";\n;  Numeric constants and arrays\n;\n");
    for (i = 0; i < prog->nsyms; i++) {
        const struct symbol *s = &prog->syms[i];

        if (s->kind == S_ARRAY)
            descriptor(s);
        else if (s->kind == S_CONSTANT && s->type == TY_FLOAT)
            float_constant(s);
        else if (s->kind == S_CONSTANT && s->type == TY_INT) {
            c = (int) s->value & 0xFFFF;
            line(s->name, "DW", "0%04XH", c);
        }
    }
    vm_table();

    fprintf(out, ";\n;  Program\n;\n");
    fprintf(out, "MAIN:\n");
    if (option_cpm)
        CODE("CALL", "%s", "CPMMEM");   /* before the stack is moved */
    CODE("LXI", "SP,DBASE");
    CODE("CALL", "RTINIT");
    if (prog->uses_data)
        CODE("CALL", "RESTOR");
    if (data_size) {
        CODE("LXI", "H,DBASE");
        CODE("SHLD", "P");
        CODE("LXI", "H,DBASE+%ld", data_size);
        CODE("SHLD", "PEND");
        CODE("CALL", "MEMCLR");
    }
    CODE("LXI", "H,PSTART");
    CODE("SHLD", "PIP");
    CODE("JMP", "VMLOOP");
    fprintf(out, "PSTART:\n");
    for (i = 0; i < prog->nins; i++)
        vm_instruction(&prog->ins[i]);

    fprintf(out, ";\n;  Texts\n;\n");
    for (i = 0; i < prog->nsyms; i++) {
        const struct symbol *s = &prog->syms[i];

        if (s->kind == S_CONSTANT && s->type == TY_STRING)
            string_constant(s);
    }
    if (prog->uses_data)
        data_stream();

    /* the variables of the program follow the code ; they are cleared at start */
    fprintf(out, ";\n;  Variables of the program, cleared at start\n;\n");
    fprintf(out, "VARBEG:\n");
    for (i = 0; i < prog->nsyms; i++)
        if ((prog->syms[i].kind == S_VARIABLE || prog->syms[i].kind == S_TEMPORARY) &&
            prog->syms[i].type != TY_STRING)
            line(prog->syms[i].name, "DS", "%d", size_of(prog->syms[i].type));
    fprintf(out, "VAREND:\n");
    /* the program and the stack must stop below the strings and the arrays :
       an undefined symbol is the error (the comparison is unsigned, 16 bits) */
    fprintf(out, "         IF     VAREND+%d > DBASE\n", STACK_SIZE);
    fprintf(out, "         DW     PROGRAM_TOO_BIG_IT_REACHES_THE_STACK_OR_THE_STRINGS_AND_ARRAYS\n");
    fprintf(out, "         ENDIF\n");
    fprintf(out, "         END\n");
    return 0;
}

const struct backend backend_8080 = { "8080p", "rt8080.asm", generate };
