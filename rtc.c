/*
 * rtc.c : runtime of the C target of basc.  It is copied in front of the
 * compiled program, the result is one C file.
 *
 * ANSI C (C89) : gcc, MinGW, and the MS-DOS compilers.
 *
 * The behaviour is the one of the 8 bit targets : numbers of 6 significant
 * digits, integers of 16 bits, the same PRINT zones and error messages.
 *
 * Unlicense : free for all.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include <signal.h>

typedef unsigned char byte;

#define SMAX        (SSIZE - 1)     /* a string : its length, then SMAX characters */
#define GOSUB_DEPTH 32
#define LINE_MAX_IN 127

static long           b_line;       /* the line of BASIC, for the errors */
static int            b_col;
static int            b_gosub[GOSUB_DEPTH];
static int            b_gsp;
static unsigned long  b_seed;
static char           b_input[LINE_MAX_IN + 3];
static char          *b_pos;
static int            b_have;       /* another value on the input line */
static int            b_data_index;

static volatile sig_atomic_t b_break;

/* ---------------------------------------------------------------- console */

static void b_putc(int c)
{
    if (c == '\r') {
        putchar('\n');
        b_col = 0;
    } else {
        putchar(c);
        b_col = (b_col + 1) & 255;
    }
}

static void b_text(const char *text)
{
    while (*text != 0)
        b_putc(*text++);
}

static void b_newline(void)
{
    b_putc('\r');
}

/* ------------------------------------------------------------------ errors */

static void b_number(double value, char *text);

static void b_end(void)
{
    if (b_col != 0)
        b_newline();
    fflush(stdout);
    exit(0);
}

static void b_error(const char *message)
{
    char text[24];

    if (b_col != 0)
        b_newline();
    b_text(message);
    if (b_line != 0) {
        b_text(" IN ");
        b_number((double) b_line, text);
        b_text(text);
    }
    b_newline();
    fflush(stdout);
    exit(1);
}

static void b_on_interrupt(int signal_number)
{
    signal(signal_number, b_on_interrupt);
    b_break = 1;
}

static void b_check_break(void)
{
    if (b_break)
        b_error("BREAK");
}

static void b_init(void)
{
    signal(SIGINT, b_on_interrupt);
}

/* ---------------------------------------------------------------- numbers */

/* a result, rounded to 6 significant digits as the BCD numbers of the 8 bit */
static double b_round6(double value)
{
    char   text[40];
    double result;

    if (value == 0.0)
        return 0.0;
    if (value != value || value >= 1e64 || value <= -1e64)
        b_error("MATH ERROR");
    sprintf(text, "%.5e", value);
    result = atof(text);
    if (result >= 1e64 || result <= -1e64)
        b_error("MATH ERROR");
    if (result < 1e-64 && result > -1e-64)
        return 0.0;
    return result;
}

/* a number as PRINT writes it, without the blank of a positive number */
static void b_number(double value, char *text)
{
    char  e_format[40], digit[6];
    char *p = e_format;
    int   exponent, last, i;

    if (value == 0.0) {
        strcpy(text, "0");
        return;
    }
    if (value < 0) {
        *text++ = '-';
        value = -value;
    }
    sprintf(e_format, "%.5e", value);       /* d.ddddde+xx */
    digit[0] = *p;
    p += 2;
    for (i = 1; i < 6; i++)
        digit[i] = *p++;
    exponent = atoi(p + 1);
    for (last = 5; last > 0 && digit[last] == '0'; last--)
        ;

    if (exponent < -1 || exponent >= 6) {
        *text++ = digit[0];
        if (last > 0) {
            *text++ = '.';
            for (i = 1; i <= last; i++)
                *text++ = digit[i];
        }
        sprintf(text, "E%c%02d", exponent < 0 ? '-' : '+', abs(exponent));
        return;
    }
    if (exponent == -1) {
        *text++ = '0';
        *text++ = '.';
        for (i = 0; i <= last; i++)
            *text++ = digit[i];
    } else {
        for (i = 0; i <= exponent; i++)
            *text++ = digit[i];
        if (last > exponent) {
            *text++ = '.';
            for (i = exponent + 1; i <= last; i++)
                *text++ = digit[i];
        }
    }
    *text = 0;
}

static double b_add(double a, double b) { return b_round6(a + b); }
static double b_sub(double a, double b) { return b_round6(a - b); }
static double b_mul(double a, double b) { return b_round6(a * b); }

static double b_div(double a, double b)
{
    if (b == 0.0)
        b_error("MATH ERROR");
    return b_round6(a / b);
}

/* a ^ b */
static double b_power(double a, double b)
{
    double whole;

    if (b == 0.0)
        return 1.0;
    if (modf(b, &whole) == 0.0) {
        if (b >= 1000.0 || b <= -1000.0 || (a == 0.0 && b < 0.0))
            b_error("MATH ERROR");
    } else if (a <= 0.0) {
        b_error("MATH ERROR");
    }
    return b_round6(pow(a, b));
}

static double b_int(double a)               /* toward zero */
{
    double whole;

    modf(a, &whole);
    return whole;
}

static double b_nearest(double a)           /* a half goes away from zero */
{
    return a < 0 ? -floor(-a + 0.5) : floor(a + 0.5);
}

static double b_sgn(double a)
{
    return a > 0 ? 1.0 : a < 0 ? -1.0 : 0.0;
}

static double b_sqr(double a)
{
    if (a < 0.0)
        b_error("MATH ERROR");
    return b_round6(sqrt(a));
}

static double b_log(double a)
{
    if (a <= 0.0)
        b_error("MATH ERROR");
    return b_round6(log(a));
}

/* the generator of the 8 bit targets ; a negative argument sets the seed */
static double b_rnd(double x)
{
    if (x < 0.0) {                  /* the seed : the 6 digits of x, in BCD */
        char text[40];
        int  i;

        sprintf(text, "%.5e", -x);
        b_seed = text[0] - '0';
        for (i = 2; i < 7; i++)
            b_seed = b_seed * 16 + text[i] - '0';
    }
    b_seed = (b_seed * 0x010101UL + 0x276D3BUL) & 0xFFFFFFUL;
    /* 6 digits after the point, not rounded */
    return floor((double) b_seed * 1000000.0 / 16777216.0) / 1000000.0;
}

/* ---------------------------------------------------------------- integers */

static int b_fit(long value)
{
    if (value < -32768L || value > 32767L) {
#if WRAP_INTEGERS
        value &= 0xFFFFL;
        if (value > 32767L)
            value -= 65536L;
#else
        b_error("OVERFLOW ERROR");
#endif
    }
    return (int) value;
}

static int b_from_float(double value)
{
    if (value < -32768.0 || value > 32767.0)
        b_error("OVERFLOW ERROR");
    return (int) value;
}

#define b_ftoi(a)       b_from_float(b_nearest(a))
#define b_truncate(a)   b_from_float(b_int(a))
#define b_iadd(a, b)    b_fit((long) (a) + (b))
#define b_isub(a, b)    b_fit((long) (a) - (b))
#define b_imul(a, b)    b_fit((long) (a) * (b))
#define b_ineg(a)       b_fit(-(long) (a))
#define b_iabs(a)       b_fit((a) < 0 ? -(long) (a) : (long) (a))
#define b_isgn(a)       ((a) > 0 ? 1 : (a) < 0 ? -1 : 0)
#define b_truth(x)      ((x) ? -1 : 0)

static int b_index(int subscript, int count)
{
    if (subscript < 0 || subscript >= count)
        b_error("VALUE ERROR");
    return subscript;
}

/* ----------------------------------------------------------------- strings */

static void b_move(byte *d, const byte *a)
{
    if (a[0] > SMAX)
        b_error("STRING TOO LONG");
    memmove(d, a, (size_t) a[0] + 1);
}

static void b_append(byte *d, const byte *a)
{
    int length = d[0], more = a[0];

    if (length + more > SMAX)
        b_error("STRING TOO LONG");
    memmove(d + 1 + length, a + 1, (size_t) more);
    d[0] = length + more;
}

static int b_compare(const byte *a, const byte *b)
{
    int length = a[0] < b[0] ? a[0] : b[0];
    int difference = memcmp(a + 1, b + 1, (size_t) length);

    if (difference == 0)
        difference = a[0] - b[0];
    return difference < 0 ? -1 : difference > 0;
}

/* MID$(a, start, count), start from 1 */
static void b_substring(byte *d, const byte *a, int start, int count)
{
    int available;

    if (start < 1 || count < 0)
        b_error("VALUE ERROR");
    available = start <= a[0] ? a[0] - start + 1 : 0;
    if (count > available)
        count = available;
    if (count > SMAX)
        b_error("STRING TOO LONG");
    if (count > 0)
        memmove(d + 1, a + start, (size_t) count);
    d[0] = count;
}

static void b_right(byte *d, const byte *a, int count)
{
    if (count < 0)
        b_error("VALUE ERROR");
    if (count > a[0])
        count = a[0];
    b_substring(d, a, a[0] - count + 1, count);
}

static double b_asc(const byte *a)
{
    if (a[0] == 0)
        b_error("VALUE ERROR");
    return a[1];
}

static void b_chr(byte *d, int code)
{
    if (code < 0 || code > 255)
        b_error("VALUE ERROR");
    d[0] = 1;
    d[1] = code;
}

static void b_str(byte *d, double value)
{
    char text[24];
    int  length;

    b_number(value, text);
    length = strlen(text);
    if (length > SMAX)
        b_error("STRING TOO LONG");
    memcpy(d + 1, text, (size_t) length);
    d[0] = length;
}

/* [+-]123[.456][E[+-]12] ; returns what follows, NULL if it is not a number */
static const char *b_parse(const char *p, double *value)
{
    char text[LINE_MAX_IN + 1];
    int  n = 0, digits = 0;

    while (*p == ' ')
        p++;
    if (*p == '+' || *p == '-')
        text[n++] = *p++;
    while (*p >= '0' && *p <= '9' && n < LINE_MAX_IN - 8) {
        text[n++] = *p++;
        digits++;
    }
    if (*p == '.') {
        text[n++] = *p++;
        while (*p >= '0' && *p <= '9' && n < LINE_MAX_IN - 8) {
            text[n++] = *p++;
            digits++;
        }
    }
    if (digits == 0)
        return NULL;
    if ((*p == 'E' || *p == 'e') &&
        ((p[1] >= '0' && p[1] <= '9') || ((p[1] == '+' || p[1] == '-') && p[2] >= '0' && p[2] <= '9'))) {
        text[n++] = *p++;
        text[n++] = *p++;
        while (*p >= '0' && *p <= '9' && n < LINE_MAX_IN)
            text[n++] = *p++;
    }
    text[n] = 0;
    *value = atof(text);
    while (*p == ' ')
        p++;
    return p;
}

static double b_val(const byte *a)
{
    char   text[LINE_MAX_IN + 1];
    int    length = a[0] < LINE_MAX_IN ? a[0] : LINE_MAX_IN;
    double value = 0.0;

    memcpy(text, a + 1, (size_t) length);
    text[length] = 0;
    if (b_parse(text, &value) == NULL)
        return 0.0;
    return b_round6(value);
}

/* ------------------------------------------------------------------- PRINT */

static void b_print_number(double value)
{
    char text[24];

    b_number(value, text);
    if (value >= 0)
        b_putc(' ');
    b_text(text);
    b_putc(' ');
}

static void b_print_string(const byte *a)
{
    int i;

    for (i = 1; i <= a[0]; i++)
        b_putc(a[i]);
}

static void b_print_tab(void)               /* the next column multiple of 13 */
{
    do
        b_putc(' ');
    while (b_col % 13 != 0);
}

static void b_print_column(int column)      /* TAB(column) */
{
    if (column < 0)
        b_error("VALUE ERROR");
    if (column > 127)
        column = 127;
    while (b_col < column)
        b_putc(' ');
}

/* ------------------------------------------------------------------- INPUT */

static void b_input_start(const byte *prompt)
{
    b_have = 0;
    if (prompt != NULL)
        b_print_string(prompt);
}

/* read a line if needed, b_pos = the start of the next value */
static void b_input_field(void)
{
    if (!b_have) {
        b_text("? ");
        fflush(stdout);
        if (fgets(b_input, sizeof b_input, stdin) == NULL) {
            b_check_break();
            b_end();                        /* end of the input */
        }
        b_input[strcspn(b_input, "\r\n")] = 0;
        b_col = 0;                          /* the user has typed Enter */
        b_pos = b_input;
    }
    b_check_break();
    while (*b_pos == ' ')
        b_pos++;
}

static void b_input_next(void)
{
    b_have = *b_pos == ',';
    if (b_have)
        b_pos++;
}

static void b_input_string(byte *d, int more)
{
    int n = 0;

    b_input_field();
    if (*b_pos == '"') {
        for (b_pos++; *b_pos != 0 && *b_pos != '"'; b_pos++)
            if (n < SMAX)
                d[++n] = *b_pos;
        while (*b_pos != 0 && *b_pos != ',')
            b_pos++;
    } else {
        /* the last string of a statement takes the rest of the line */
        for (; *b_pos != 0 && !(more && *b_pos == ','); b_pos++)
            if (n < SMAX)
                d[++n] = *b_pos;
    }
    d[0] = n;
    b_input_next();
}

static double b_input_number(void)
{
    const char *end;
    double      value;

    for (;;) {
        b_input_field();
        end = b_parse(b_pos, &value);
        if (end != NULL && (*end == 0 || *end == ',') && value < 1e64 && value > -1e64) {
            b_pos += end - b_pos;
            b_input_next();
            return b_round6(value);
        }
        b_have = 0;
        b_text("REDO");
        b_newline();
    }
}

/* -------------------------------------------------------------------- DATA */

static void b_read(byte *d, const byte *const *data)
{
    if (data[b_data_index] == NULL)
        b_error("OUT OF DATA");
    b_move(d, data[b_data_index++]);
}

/* ---------------------------------------------------------------- program */
