/*
 * basc : BASIC compiler.
 *
 *   basc [-t target] [-e bare|flex|altair|alcyane|cpm] [-w] [-s size] [-m top] [-r runtime] [-o output.asm] program.bas
 *
 * PolyForm Noncommercial 1.0.0, see LICENSE.
 */
#define _DEFAULT_SOURCE                     /* readlink, under -std=c99 */
#include <stdlib.h>
#include <string.h>
#include "basc.h"

int option_wrap = 0;
int option_flex = 0;
int option_alcyane = 0;
int option_cpm = 0;
int option_string = STRING_MAX;
long option_memtop = 0;                /* 0 : the default of the target */

static const struct backend *const backends[] = { &backend_2650, &backend_2650p, &backend_6800, &backend_6809, &backend_6502, &backend_8060, &backend_8080, &backend_c };

static void usage(void)
{
    size_t i;

    fprintf(stderr, "usage: basc [-t target] [-e bare|flex|altair|alcyane|cpm] [-w] [-s size] [-m top] [-r runtime] [-o out.asm] file.bas\n");
    fprintf(stderr, "targets:");
    for (i = 0; i < sizeof backends / sizeof backends[0]; i++)
        fprintf(stderr, " %s", backends[i]->name);
    fprintf(stderr, "\n");
    exit(2);
}

/* a number : decimal, 0x1F00 or $1F00 */
static long number_or_die(const char *text, const char *option)
{
    char *end;
    long  value = strtol(text[0] == '$' ? text + 1 : text, &end, text[0] == '$' ? 16 : 0);

    if (*end != 0 || end == text) {
        fprintf(stderr, "option %s : bad number %s\n", option, text);
        exit(2);
    }
    return value;
}

static FILE *open_or_die(const char *name, const char *mode)
{
    FILE *f = fopen(name, mode);

    if (f == NULL) {
        perror(name);
        exit(1);
    }
    return f;
}

#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>

/* under Windows the runtimes are in lib\basc, next to basc.exe */
static FILE *open_next_to_program(const char *name)
{
    char  program[MAX_PATH];
    char  path[MAX_PATH + 64];
    char *slash;
    DWORD length = GetModuleFileNameA(NULL, program, sizeof program);

    if (length == 0 || length >= sizeof program)
        return NULL;
    slash = strrchr(program, '\\');
    if (slash == NULL)
        return NULL;
    *slash = '\0';
    snprintf(path, sizeof path, "%s\\lib\\basc\\%s", program, name);
    return fopen(path, "r");
}
#else
#include <unistd.h>

/* bin and lib side by side : ../lib/basc, seen from the directory of basc */
static FILE *open_next_to_program(const char *name)
{
    char    program[1024];
    char    path[1024 + 64];
    char   *slash;
    ssize_t length = readlink("/proc/self/exe", program, sizeof program - 1);

    if (length <= 0)
        return NULL;
    program[length] = '\0';
    slash = strrchr(program, '/');
    if (slash == NULL)
        return NULL;
    *slash = '\0';
    snprintf(path, sizeof path, "%s/../lib/basc/%s", program, name);
    return fopen(path, "r");
}
#endif

/* The runtime library of the target.  With -r it is that file.  Without it :
 * $BASC_LIB/name, then lib/basc next to the program, then BASC_LIBDIR/name
 * (compiled in : where make install puts the runtimes), then name in the
 * current directory. */
static FILE *open_runtime(const char *explicit_name, const char *name)
{
    const char *directory = getenv("BASC_LIB");
    char        path[1024];
    FILE       *f;

    if (explicit_name != NULL) {
        return open_or_die(explicit_name, "r");
    }
    if (directory != NULL) {
        snprintf(path, sizeof path, "%s/%s", directory, name);
        f = fopen(path, "r");
        if (f != NULL) {
            return f;
        }
    }
    f = open_next_to_program(name);
    if (f != NULL) {
        return f;
    }
#ifdef BASC_LIBDIR
    snprintf(path, sizeof path, "%s/%s", BASC_LIBDIR, name);
    f = fopen(path, "r");
    if (f != NULL) {
        return f;
    }
#endif
    return open_or_die(name, "r");
}

int main(int argc, char **argv)
{
    static struct program program;
    const struct backend *backend = backends[0];
    const char           *source = NULL, *output = NULL, *runtime = NULL;
    FILE                 *in, *lib, *out;
    int                   i;
    size_t                b;

    for (i = 1; i < argc; i++) {
        if (strcmp(argv[i], "-o") == 0 && i + 1 < argc) {
            output = argv[++i];
        } else if (strcmp(argv[i], "-r") == 0 && i + 1 < argc) {
            runtime = argv[++i];
        } else if (strncmp(argv[i], "-s", 2) == 0 && (argv[i][2] != 0 || i + 1 < argc)) {
            option_string = (int) number_or_die(argv[i][2] != 0 ? argv[i] + 2 : argv[++i], "-s");
            if (option_string < 16 || option_string > 256 || (option_string & (option_string - 1)) != 0) {
                fprintf(stderr, "option -s : 16, 32, 64, 128 or 256\n");
                return 2;
            }
        } else if (strncmp(argv[i], "-m", 2) == 0 && (argv[i][2] != 0 || i + 1 < argc)) {
            option_memtop = number_or_die(argv[i][2] != 0 ? argv[i] + 2 : argv[++i], "-m");
            if (option_memtop < 0x2000 || option_memtop > 0xFF00 || (option_memtop & 255) != 0) {
                fprintf(stderr, "option -m : a multiple of 256, from $2000 to $FF00\n");
                return 2;
            }
        } else if (strncmp(argv[i], "-e", 2) == 0 && (argv[i][2] != 0 || i + 1 < argc)) {
            const char *env = argv[i][2] != 0 ? argv[i] + 2 : argv[++i];

            if (strcmp(env, "flex") == 0)
                option_flex = 1;
            else if (strcmp(env, "bare") == 0)
                option_flex = 0;
            else if (strcmp(env, "altair") == 0)
                option_alcyane = option_cpm = 0;
            else if (strcmp(env, "alcyane") == 0) {
                option_alcyane = 1;
                option_cpm = 0;
            } else if (strcmp(env, "cpm") == 0) {
                option_cpm = 1;
                option_alcyane = 0;
            }
            else {
                fprintf(stderr, "option -e : bare or flex (6800p, 6809p), altair, alcyane or cpm (8080p)\n");
                return 2;
            }
        } else if (strcmp(argv[i], "-w") == 0) {
            option_wrap = 1;
        } else if (strcmp(argv[i], "-t") == 0 && i + 1 < argc) {
            backend = NULL;
            i++;
            for (b = 0; b < sizeof backends / sizeof backends[0]; b++)
                if (strcmp(argv[i], backends[b]->name) == 0)
                    backend = backends[b];
            if (backend == NULL)
                usage();
        } else if (argv[i][0] != '-' && source == NULL) {
            source = argv[i];
        } else {
            usage();
        }
    }
    if (source == NULL)
        usage();

    in = open_or_die(source, "r");
    if (parse_file(in, source, &program) != 0)
        return 1;
    fclose(in);

    if (option_flex && backend != &backend_6800 && backend != &backend_6809) {
        fprintf(stderr, "option -e flex : only for the targets 6800p and 6809p\n");
        return 2;
    }
    if (option_alcyane && backend != &backend_8080) {
        fprintf(stderr, "option -e alcyane : only for the target 8080p\n");
        return 2;
    }
    if (option_cpm && backend != &backend_8080) {
        fprintf(stderr, "option -e cpm : only for the target 8080p\n");
        return 2;
    }
    if (option_memtop == 0) {
        if (backend == &backend_8080)
            option_memtop = option_alcyane ? ALCYANE_DEFAULT_TOP :
                            option_cpm ? CPM_DEFAULT_TOP : ALTAIR_DEFAULT_TOP;
        else if (backend == &backend_6809)
            option_memtop = option_flex ? FLEX9_TOP : SBUG_TOP;
        else if (backend == &backend_8060)
            option_memtop = SCMP_DEFAULT_TOP;
        else
            option_memtop = MEMORY_TOP;
    }
    lib = open_runtime(runtime, backend->runtime);
    out = output != NULL ? open_or_die(output, "w") : stdout;
    i = backend->generate(out, lib, &program);
    fclose(lib);
    if (out != stdout)
        fclose(out);
    if (i != 0 && output != NULL)
        remove(output);
    return i;
}
