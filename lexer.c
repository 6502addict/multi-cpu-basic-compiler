/*
 * lexer.c : split a BASIC line into tokens.
 * As in the interpreter, keywords are recognised anywhere : FORI=1TO10
 */
#include <ctype.h>
#include <string.h>
#include "basc.h"

struct key_name {
    const char   *name;
    enum keyword  key;
    int           function;
};

/* a name must come before its prefixes */
static const struct key_name keywords[] = {
    { "PRINT", K_PRINT, 0 }, { "?",    K_PRINT, 0 }, { "PR",     K_PRINT, 0 },
    { "LET",   K_LET, 0 },   { "IF",   K_IF, 0 },    { "THEN",   K_THEN, 0 },
    { "GOTO",  K_GOTO, 0 },  { "GOSUB", K_GOSUB, 0 }, { "RETURN", K_RETURN, 0 },
    { "FOR",   K_FOR, 0 },   { "TO",   K_TO, 0 },    { "STEP",   K_STEP, 0 },
    { "NEXT",  K_NEXT, 0 },  { "REM",  K_REM, 0 },   { "END",    K_END, 0 },
    { "STOP",  K_STOP, 0 },  { "AND",  K_AND, 0 },   { "OR",     K_OR, 0 },
    { "NOT",   K_NOT, 0 },
    { "ON",  K_ON, 0 },    { "DEF",  K_DEF, 0 },  { "FN",     K_FN, 0 },
    { "LEN",    K_STRING_FUNCTION, SF_LEN },
    { "LEFT$",  K_STRING_FUNCTION, SF_LEFT },
    { "RIGHT$", K_STRING_FUNCTION, SF_RIGHT },
    { "MID$",   K_STRING_FUNCTION, SF_MID },
    { "STR$",   K_STRING_FUNCTION, SF_STR },
    { "CHR$",   K_STRING_FUNCTION, SF_CHR },
    { "ASC",    K_STRING_FUNCTION, SF_ASC },
    { "VAL",    K_STRING_FUNCTION, SF_VAL },
    { "INPUT", K_INPUT, 0 }, { "DIM",  K_DIM, 0 },   { "TAB",    K_TAB, 0 },
    { "ABS", K_FUNCTION, F_ABS }, { "SGN",   K_FUNCTION, F_SGN },
    { "INT", K_FUNCTION, F_INT }, { "ROUND", K_FUNCTION, F_ROUND },
    { "SQR", K_FUNCTION, F_SQR }, { "RND",   K_FUNCTION, F_RND },
    { "SIN", K_FUNCTION, F_SIN }, { "COS",   K_FUNCTION, F_COS },
    { "TAN", K_FUNCTION, F_TAN }, { "ATN",   K_FUNCTION, F_ATN },
    { "LOG", K_FUNCTION, F_LOG }, { "EXP",   K_FUNCTION, F_EXP },
    /* reserved words of the interpreter which are not compiled yet */
    { "READ",    K_READ, 0 }, { "DATA", K_DATA, 0 },
    { "RESTORE", K_RESTORE, 0 }, { "FRE",  K_UNSUPPORTED, 0 },
    { NULL,    K_LET, 0 }
};

/* the keyword which starts at p, or NULL */
static const struct key_name *find_keyword(const char *p)
{
    const struct key_name *k;

    for (k = keywords; k->name != NULL; k++) {
        size_t i = 0;

        while (k->name[i] != '\0' && toupper((unsigned char) p[i]) == k->name[i])
            i++;
        if (k->name[i] == '\0')
            return k;
    }
    return NULL;
}

/*
 * The items of a DATA statement are not BASIC : each one is kept as written,
 * without quotes. Returns the end of the statement.
 */
static const char *lex_data(const char *p, struct token *tokens, int *n)
{
    for (;;) {
        struct token *t = &tokens[*n];
        int           len = 0;

        while (*p == ' ' || *p == '\t')
            p++;
        t->kind = T_STRING;
        if (*p == '"') {
            for (p++; *p != '\0' && *p != '"'; p++)
                t->text[len++] = *p;
            if (*p == '"')
                p++;
            while (*p != '\0' && *p != ',' && *p != ':')
                p++;
        } else {
            while (*p != '\0' && *p != ',' && *p != ':')
                t->text[len++] = *p++;
            while (len > 0 && (t->text[len - 1] == ' ' || t->text[len - 1] == '\t'))
                len--;
        }
        t->text[len] = '\0';
        (*n)++;
        if (*p != ',' || *n >= MAX_TOKENS - 1)
            return p;
        p++;
    }
}

int lex_line(const char *p, struct token *tokens)
{
    int n = 0;

    while (n < MAX_TOKENS - 1) {
        struct token          *t = &tokens[n];
        const struct key_name *k;
        int                    len = 0;

        while (*p == ' ' || *p == '\t')
            p++;
        if (*p == '\0')
            break;

        if ((k = find_keyword(p)) != NULL) {
            t->kind = T_KEYWORD;
            t->key = k->key;
            t->function = k->function;
            strcpy(t->text, k->name);
            p += strlen(k->name);
            if (k->key == K_REM) {
                n++;
                break;                      /* the rest is a comment */
            }
            if (k->key == K_DATA) {
                n++;
                p = lex_data(p, tokens, &n);
                continue;
            }
        } else if (*p == '"') {
            t->kind = T_STRING;
            for (p++; *p != '\0' && *p != '"'; p++)
                t->text[len++] = *p;
            if (*p == '"')
                p++;
            t->text[len] = '\0';
        } else if (isdigit((unsigned char) *p) || *p == '.') {
            t->kind = T_NUMBER;
            while (isdigit((unsigned char) *p) || *p == '.')
                t->text[len++] = *p++;
            if (toupper((unsigned char) *p) == 'E' &&
                (isdigit((unsigned char) p[1]) ||
                 ((p[1] == '+' || p[1] == '-') && isdigit((unsigned char) p[2])))) {
                t->text[len++] = *p++;
                t->text[len++] = *p++;
                while (isdigit((unsigned char) *p))
                    t->text[len++] = *p++;
            }
            t->text[len] = '\0';
        } else if (isalpha((unsigned char) *p)) {
            t->kind = T_NAME;
            while (isalnum((unsigned char) *p) && (len == 0 || find_keyword(p) == NULL))
                t->text[len++] = (char) toupper((unsigned char) *p++);
            if (*p == '$' || *p == '%')
                t->text[len++] = *p++;
            t->text[len] = '\0';
        } else {
            t->kind = T_PUNCT;
            t->text[len++] = *p++;
            if ((t->text[0] == '<' && (*p == '=' || *p == '>')) ||
                (t->text[0] == '>' && *p == '='))
                t->text[len++] = *p++;
            t->text[len] = '\0';
        }
        n++;
    }
    tokens[n].kind = T_END;
    tokens[n].text[0] = '\0';
    return n;
}
