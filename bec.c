/*
 * bec.c : intermediate code -> C source (ANSI C), for Linux, the Windows
 * console and MS-DOS.
 *
 * The runtime rtc.c is copied in front, then the variables, then main() :
 * one C label for each line of BASIC which is a target of a jump.  GOSUB
 * pushes a number, RETURN goes back with a switch.
 *
 * PolyForm Noncommercial 1.0.0, see LICENSE.
 */
#include <stdlib.h>
#include <string.h>
#include "basc.h"

static FILE                 *out;
static const struct program *prog;

static const char *name_of(int sym)
{
    return prog->syms[sym].name;
}

static enum type type_of(int sym)
{
    return prog->syms[sym].type;
}

static const char *label_of(int label)
{
    return prog->label_name[label];
}

/* a string constant : its length, then the characters */
static void string_constant(const struct symbol *s)
{
    size_t i, n = strlen(s->text);

    fprintf(out, "static const byte %s[] = { %u", s->name, (unsigned) n);
    for (i = 0; i < n; i++)
        fprintf(out, ",%s%u", i % 16 == 15 ? "\n    " : " ", (unsigned) (unsigned char) s->text[i]);
    fprintf(out, " };\n");
}

static void declarations(void)
{
    int i, n;

    for (i = 0; i < prog->nsyms; i++) {
        const struct symbol *s = &prog->syms[i];

        switch (s->kind) {
        case S_CONSTANT:
        case S_DATA:
            if (s->type == TY_STRING)
                string_constant(s);
            else if (s->type == TY_FLOAT)
                fprintf(out, "static const double %s = %.5e;\n", s->name, s->value);
            else if ((int) s->value == -32768)
                fprintf(out, "static const int %s = -32767 - 1;\n", s->name);
            else
                fprintf(out, "static const int %s = %d;\n", s->name, (int) s->value);
            break;
        case S_VARIABLE:
        case S_TEMPORARY:
            if (s->type == TY_STRING)
                fprintf(out, "static byte %s[SSIZE];\n", s->name);
            else
                fprintf(out, "static %s %s;\n", s->type == TY_INT ? "int" : "double", s->name);
            break;
        case S_ARRAY:
            n = s->n1 * (s->n2 != 0 ? s->n2 : 1);
            if (s->type == TY_STRING)
                fprintf(out, "static byte %s[%d][SSIZE];\n", s->name, n);
            else
                fprintf(out, "static %s %s[%d];\n", s->type == TY_INT ? "int" : "double", s->name, n);
            break;
        }
    }
    if (prog->uses_data) {
        fprintf(out, "\nstatic const byte *const data_items[] = {\n");
        for (i = 0; i < prog->nsyms; i++)
            if (prog->syms[i].kind == S_DATA)
                fprintf(out, "    %s,\n", prog->syms[i].name);
        fprintf(out, "    NULL\n};\n");
    }
}

/* the element of an array : name[index] */
static void element(const struct instruction *i)
{
    const struct symbol *a = &prog->syms[i->a];

    fprintf(out, "%s[", a->name);
    if (i->mask < 0)
        fprintf(out, "b_index(%s, %d)", name_of(i->b), a->n1);
    else
        fprintf(out, "b_index(%s, %d) * %d + b_index(%s, %d)",
                name_of(i->b), a->n1, a->n2, name_of(i->mask), a->n2);
    fprintf(out, "]");
}

static void arithmetic(const struct instruction *i)
{
    const char *operation = i->op == IR_ADD ? "add" : i->op == IR_SUB ? "sub" :
                            i->op == IR_MUL ? "mul" : "div";

    fprintf(out, "    %s = b_%s%s(%s, %s);\n", name_of(i->d),
            type_of(i->d) == TY_INT ? "i" : "", operation, name_of(i->a), name_of(i->b));
}

static void comparison(const struct instruction *i)
{
    static const char *const operators[] = { "", "<", "==", "<=", ">", "!=", ">=" };
    const char *op = operators[i->mask];

    if (type_of(i->a) == TY_STRING)
        fprintf(out, "    %s = b_truth(b_compare(%s, %s) %s 0);\n",
                name_of(i->d), name_of(i->a), name_of(i->b), op);
    else
        fprintf(out, "    %s = b_truth(%s %s %s);\n",
                name_of(i->d), name_of(i->a), op, name_of(i->b));
}

static void function(const struct instruction *i)
{
    const char *d = name_of(i->d), *a = name_of(i->a);

    if (type_of(i->d) == TY_INT) {      /* only ABS and SGN */
        fprintf(out, "    %s = %s(%s);\n", d, i->mask == F_ABS ? "b_iabs" : "b_isgn", a);
        return;
    }
    switch (i->mask) {
    case F_ABS:   fprintf(out, "    %s = fabs(%s);\n", d, a);           break;
    case F_SGN:   fprintf(out, "    %s = b_sgn(%s);\n", d, a);          break;
    case F_INT:   fprintf(out, "    %s = b_int(%s);\n", d, a);          break;
    case F_ROUND: fprintf(out, "    %s = b_nearest(%s);\n", d, a);      break;
    case F_SQR:   fprintf(out, "    %s = b_sqr(%s);\n", d, a);          break;
    case F_RND:   fprintf(out, "    %s = b_rnd(%s);\n", d, a);          break;
    case F_SIN:   fprintf(out, "    %s = b_round6(sin(%s));\n", d, a);  break;
    case F_COS:   fprintf(out, "    %s = b_round6(cos(%s));\n", d, a);  break;
    case F_TAN:   fprintf(out, "    %s = b_round6(tan(%s));\n", d, a);  break;
    case F_ATN:   fprintf(out, "    %s = b_round6(atan(%s));\n", d, a); break;
    case F_LOG:   fprintf(out, "    %s = b_log(%s);\n", d, a);          break;
    case F_EXP:   fprintf(out, "    %s = b_round6(exp(%s));\n", d, a);  break;
    }
}

static void move(int d, const char *source, int source_is_string)
{
    if (source_is_string)
        fprintf(out, "    b_move(%s, %s);\n", name_of(d), source);
    else
        fprintf(out, "    %s = %s;\n", name_of(d), source);
}

/* returns 1 after a GOSUB : *returns counts the places to come back to */
static void instruction(const struct instruction *i, int *returns)
{
    switch (i->op) {
    case IR_LINE:
        fprintf(out, "    b_line = %dL;\n", i->a);
        break;
    case IR_LABEL:
        break;                                  /* done by the caller */
    case IR_JUMP:
        fprintf(out, "    goto %s;\n", label_of(i->a));
        break;
    case IR_JZERO:
        fprintf(out, "    if (%s == 0) goto %s;\n", name_of(i->b), label_of(i->a));
        break;
    case IR_JNZERO:
        fprintf(out, "    if (%s != 0) goto %s;\n", name_of(i->b), label_of(i->a));
        break;
    case IR_BREAK:
        fprintf(out, "    b_check_break();\n");
        break;
    case IR_GOSUB:
        (*returns)++;
        fprintf(out, "    if (b_gsp == GOSUB_DEPTH) b_error(\"MEMORY ERROR\");\n");
        fprintf(out, "    b_gosub[b_gsp++] = %d; goto %s;\n", *returns, label_of(i->a));
        fprintf(out, "R%d:\n", *returns);
        break;
    case IR_RETURN:
        fprintf(out, "    goto b_return;\n");
        break;
    case IR_END:
        fprintf(out, "    b_end();\n");
        break;
    case IR_MOVE:
        move(i->d, name_of(i->a), type_of(i->d) == TY_STRING);
        break;
    case IR_ITOF:
        move(i->d, name_of(i->a), 0);
        break;
    case IR_FTOI:
        fprintf(out, "    %s = b_ftoi(%s);\n", name_of(i->d), name_of(i->a));
        break;
    case IR_TRUNCATE:
        fprintf(out, "    %s = b_truncate(%s);\n", name_of(i->d), name_of(i->a));
        break;
    case IR_ADD:
    case IR_SUB:
    case IR_MUL:
    case IR_DIV:
        arithmetic(i);
        break;
    case IR_NEG:
        if (type_of(i->d) == TY_INT)
            fprintf(out, "    %s = b_ineg(%s);\n", name_of(i->d), name_of(i->a));
        else
            fprintf(out, "    %s = -%s;\n", name_of(i->d), name_of(i->a));
        break;
    case IR_COMPARE:
        comparison(i);
        break;
    case IR_AND:
        fprintf(out, "    %s = %s & %s;\n", name_of(i->d), name_of(i->a), name_of(i->b));
        break;
    case IR_OR:
        fprintf(out, "    %s = %s | %s;\n", name_of(i->d), name_of(i->a), name_of(i->b));
        break;
    case IR_NOT:
        fprintf(out, "    %s = ~%s;\n", name_of(i->d), name_of(i->a));
        break;
    case IR_POWER:
        fprintf(out, "    %s = b_power(%s, %s);\n", name_of(i->d), name_of(i->a), name_of(i->b));
        break;
    case IR_FUNCTION:
        function(i);
        break;
    case IR_LOAD:
        fprintf(out, "    ");
        if (type_of(i->d) == TY_STRING) {
            fprintf(out, "b_move(%s, ", name_of(i->d));
            element(i);
            fprintf(out, ");\n");
        } else {
            fprintf(out, "%s = ", name_of(i->d));
            element(i);
            fprintf(out, ";\n");
        }
        break;
    case IR_STORE:
        fprintf(out, "    ");
        if (type_of(i->d) == TY_STRING) {
            fprintf(out, "b_move(");
            element(i);
            fprintf(out, ", %s);\n", name_of(i->d));
        } else {
            element(i);
            fprintf(out, " = %s;\n", name_of(i->d));
        }
        break;
    case IR_INPUT_START:
        fprintf(out, "    b_input_start(%s);\n", i->a < 0 ? "NULL" : name_of(i->a));
        break;
    case IR_INPUT:
        if (type_of(i->d) == TY_STRING)
            fprintf(out, "    b_input_string(%s, %d);\n", name_of(i->d), i->mask);
        else if (type_of(i->d) == TY_INT)
            fprintf(out, "    %s = b_ftoi(b_input_number());\n", name_of(i->d));
        else
            fprintf(out, "    %s = b_input_number();\n", name_of(i->d));
        break;
    case IR_PRINT_COLUMN:
        fprintf(out, "    b_print_column(%s);\n", name_of(i->a));
        break;
    case IR_APPEND:
        fprintf(out, "    b_append(%s, %s);\n", name_of(i->d), name_of(i->a));
        break;
    case IR_SUBSTRING:
        fprintf(out, "    b_substring(%s, %s, %s, %s);\n",
                name_of(i->d), name_of(i->a), name_of(i->b), name_of(i->mask));
        break;
    case IR_RIGHT:
        fprintf(out, "    b_right(%s, %s, %s);\n", name_of(i->d), name_of(i->a), name_of(i->mask));
        break;
    case IR_LEN:
        fprintf(out, "    %s = %s[0];\n", name_of(i->d), name_of(i->a));
        break;
    case IR_ASC:
        fprintf(out, "    %s = b_asc(%s);\n", name_of(i->d), name_of(i->a));
        break;
    case IR_CHR:
        fprintf(out, "    b_chr(%s, %s);\n", name_of(i->d), name_of(i->a));
        break;
    case IR_STR:
        fprintf(out, "    b_str(%s, %s);\n", name_of(i->d), name_of(i->a));
        break;
    case IR_VAL:
        fprintf(out, "    %s = b_val(%s);\n", name_of(i->d), name_of(i->a));
        break;
    case IR_READ:
        fprintf(out, "    b_read(%s, data_items);\n", name_of(i->d));
        break;
    case IR_RESTORE:
        fprintf(out, "    b_data_index = 0;\n");
        break;
    case IR_PRINT:
        if (type_of(i->a) == TY_STRING)
            fprintf(out, "    b_print_string(%s);\n", name_of(i->a));
        else
            fprintf(out, "    b_print_number(%s);\n", name_of(i->a));
        break;
    case IR_PRINT_TAB:
        fprintf(out, "    b_print_tab();\n");
        break;
    case IR_PRINT_NL:
        fprintf(out, "    b_newline();\n");
        break;
    }
}

static int generate(FILE *output, FILE *runtime, const struct program *program)
{
    static char target[MAX_INS];
    int         i, c, returns = 0;

    out = output;
    prog = program;

    /* only the labels of the jumps are written */
    memset(target, 0, sizeof target);
    for (i = 0; i < prog->nins; i++) {
        enum opcode op = prog->ins[i].op;

        if (op == IR_JUMP || op == IR_JZERO || op == IR_JNZERO || op == IR_GOSUB)
            target[prog->ins[i].a] = 1;
    }

    fprintf(out, "/*\n"
                 " *  basc -t c : ANSI C\n"
                 " *  gcc -O2 -o prog prog.c -lm\n"
                 " */\n");
    fprintf(out, "#define SSIZE         %d\n", option_string);
    fprintf(out, "#define WRAP_INTEGERS %d\n", option_wrap);
    while ((c = fgetc(runtime)) != EOF)
        fputc(c, out);
    fprintf(out, "\n");
    declarations();

    fprintf(out, "\nint main(void)\n{\n    b_init();\n");
    for (i = 0; i < prog->nins; i++) {
        const struct instruction *ins = &prog->ins[i];

        if (ins->op == IR_LABEL && target[ins->a])
            fprintf(out, "%s:\n", label_of(ins->a));
        instruction(ins, &returns);
    }
    fprintf(out, "    b_end();\n");

    /* RETURN */
    for (i = 0; i < prog->nins; i++)
        if (prog->ins[i].op == IR_RETURN)
            break;
    if (i < prog->nins) {
        fprintf(out, "b_return:\n");
        fprintf(out, "    if (b_gsp == 0) b_error(\"RETURN ERROR\");\n");
        fprintf(out, "    switch (b_gosub[--b_gsp]) {\n");
        for (i = 1; i <= returns; i++)
            fprintf(out, "    case %d: goto R%d;\n", i, i);
        fprintf(out, "    }\n");
    }
    fprintf(out, "    return 0;\n}\n");
    return 0;
}

const struct backend backend_c = { "c", "rtc.c", generate };
