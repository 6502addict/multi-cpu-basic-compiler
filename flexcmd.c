/*
 * flexcmd : S19 file -> FLEX binary file (.CMD), and FLEX disk images.
 *
 *   flexcmd -o NAME.CMD  program.s19              write the binary file
 *   flexcmd -d disk.dsk  program.s19              add the file to a disk image
 *   flexcmd -d disk.dsk  -f -l LABEL program.s19  format a new disk first
 *   flexcmd -d disk.dsk  -f -l LABEL              format an empty disk
 *
 *   -n NAME.EXT   name of the file on the disk (default : the name of the
 *                 input in capitals, with the extension CMD)
 *   -o and -d can be given together.
 *
 * The input is an S19 file (S1 and S9 records) or a file that is already a
 * FLEX binary file (then it is copied as it is).
 *
 * The disk images are the plain ones : 256 bytes per sector, the sectors
 * numbered from 1 in every track, the tracks one after the other, track 0
 * first. A new disk has 35 tracks of 10 sectors, it is not bootable : the
 * system files are not copied.
 *
 * FLEX disk, in short :
 *   track 0 sector 3     the system information record (SIR)
 *   track 0 sector 5     the first sector of the directory
 *   every sector         2 bytes : the next track and sector (0, 0 : the last)
 *   a file sector        then 2 bytes : its number from 1, then 252 bytes
 *   a directory sector   then 14 unused bytes, then 10 entries of 24 bytes
 *
 * PolyForm Noncommercial 1.0.0, see LICENSE.
 */
#include <ctype.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#define SECTOR_SIZE   256
#define DATA_SIZE     252               /* bytes of a file in a sector       */
#define SIR_TRACK     0
#define SIR_SECTOR    3
#define DIR_TRACK     0
#define DIR_SECTOR    5
#define ENTRY_SIZE    24
#define ENTRIES       10
#define NEW_TRACKS    35
#define NEW_SECTORS   10

/* offsets in the system information record */
#define SIR_LABEL       0x10            /* 11 bytes                          */
#define SIR_VOLUME      0x1B            /* 2 bytes                           */
#define SIR_FIRST_FREE  0x1D            /* track, sector                     */
#define SIR_LAST_FREE   0x1F            /* track, sector                     */
#define SIR_FREE_COUNT  0x21            /* 2 bytes                           */
#define SIR_DATE        0x23            /* month, day, year                  */
#define SIR_MAX_TRACK   0x26
#define SIR_MAX_SECTOR  0x27

static unsigned char *disk;             /* the image                         */
static long           disk_size;
static int            tracks, sectors;  /* the geometry of the image         */
static int            sectors0;         /* sectors of the track 0 : fewer on a double density disk */

static void die(const char *message, const char *detail)
{
    fprintf(stderr, "flexcmd : %s%s%s\n", message, detail[0] ? " : " : "", detail);
    exit(1);
}

/* ------------------------------------------------------------- the file */

static unsigned char *file_data;        /* the FLEX binary file              */
static long           file_size;

static void put_byte(int value)
{
    file_data[file_size++] = (unsigned char) value;
}

static int hex_digit(int c)
{
    if (c >= '0' && c <= '9')
        return c - '0';
    c = toupper(c);
    if (c >= 'A' && c <= 'F')
        return c - 'A' + 10;
    return -1;
}

static int hex_byte(const char *p)
{
    int high = hex_digit(p[0]), low = hex_digit(p[1]);

    if (high < 0 || low < 0)
        return -1;
    return high * 16 + low;
}

/* the S19 file, then the records of the binary file */
static void convert_s19(FILE *in, const char *name)
{
    static unsigned char memory[65536];
    static unsigned char used[65536];
    char                 line[600];
    int                  start = -1;
    long                 address;

    while (fgets(line, sizeof line, in) != NULL) {
        int count, length, i, sum;

        if (line[0] != 'S' || (line[1] != '1' && line[1] != '9'))
            continue;
        count = hex_byte(line + 2);
        if (count < 3)
            die("bad S19 record", name);
        sum = count;
        address = hex_byte(line + 4) * 256 + hex_byte(line + 6);
        sum += hex_byte(line + 4) + hex_byte(line + 6);
        length = count - 3;
        for (i = 0; i < length; i++) {
            int value = hex_byte(line + 8 + 2 * i);

            if (value < 0)
                die("bad S19 record", name);
            sum += value;
            if (line[1] == '1') {
                memory[(address + i) & 0xFFFF] = (unsigned char) value;
                used[(address + i) & 0xFFFF] = 1;
            }
        }
        sum += hex_byte(line + 8 + 2 * length);
        if ((sum & 255) != 255)
            die("checksum error in the S19 file", name);
        if (line[1] == '9')
            start = (int) address;
    }

    file_data = malloc(5L * 65536);
    if (file_data == NULL)
        die("out of memory", "");
    file_size = 0;
    address = 0;
    while (address < 65536) {
        long end;

        if (!used[address]) {
            address++;
            continue;
        }
        end = address;
        while (end < 65536 && used[end] && end - address < 255)
            end++;
        put_byte(0x02);                 /* a record of data                  */
        put_byte((int) (address >> 8));
        put_byte((int) (address & 255));
        put_byte((int) (end - address));
        while (address < end)
            put_byte(memory[address++]);
    }
    if (start >= 0) {
        put_byte(0x16);                 /* the transfer address              */
        put_byte(start >> 8);
        put_byte(start & 255);
    }
}

static void read_input(const char *name)
{
    FILE *in = fopen(name, "rb");
    int   first;

    if (in == NULL) {
        perror(name);
        exit(1);
    }
    first = fgetc(in);
    rewind(in);
    if (first == 'S') {
        convert_s19(in, name);
    } else {
        /* already a FLEX binary file */
        file_data = malloc(1 << 20);
        if (file_data == NULL)
            die("out of memory", "");
        file_size = (long) fread(file_data, 1, 1 << 20, in);
    }
    fclose(in);
}

static void write_cmd(const char *name)
{
    FILE *out = fopen(name, "wb");

    if (out == NULL) {
        perror(name);
        exit(1);
    }
    fwrite(file_data, 1, (size_t) file_size, out);
    fclose(out);
}

/* ------------------------------------------------------------- the disk */

static unsigned char *sector_at(int track, int sector)
{
    long offset;

    if (track >= tracks || sector < 1 || sector > sectors)
        die("bad track or sector in the image", "");
    if (track == 0)
        offset = (long) (sector - 1) * SECTOR_SIZE;
    else
        offset = ((long) sectors0 + (long) (track - 1) * sectors + sector - 1) * SECTOR_SIZE;
    if (offset + SECTOR_SIZE > disk_size)
        die("the image is too small", "");
    return disk + offset;
}

static void today(unsigned char *date)
{
    time_t     now = time(NULL);
    struct tm *t = localtime(&now);

    date[0] = (unsigned char) (t->tm_mon + 1);
    date[1] = (unsigned char) t->tm_mday;
    date[2] = (unsigned char) (t->tm_year % 100);
}

static void format_disk(const char *label)
{
    int            track, sector, i;
    unsigned char *sir;

    tracks = NEW_TRACKS;
    sectors = NEW_SECTORS;
    sectors0 = NEW_SECTORS;
    disk_size = (long) tracks * sectors * SECTOR_SIZE;
    free(disk);
    disk = calloc(1, (size_t) disk_size);
    if (disk == NULL)
        die("out of memory", "");

    /* the directory : the sectors 5 to the last one of the track 0 */
    for (sector = DIR_SECTOR; sector < sectors; sector++) {
        unsigned char *p = sector_at(DIR_TRACK, sector);

        p[0] = DIR_TRACK;
        p[1] = (unsigned char) (sector + 1);
    }

    /* the free sectors : all the other tracks, in the order */
    for (track = 1; track < tracks; track++)
        for (sector = 1; sector <= sectors; sector++) {
            unsigned char *p = sector_at(track, sector);

            if (sector < sectors) {
                p[0] = (unsigned char) track;
                p[1] = (unsigned char) (sector + 1);
            } else if (track < tracks - 1) {
                p[0] = (unsigned char) (track + 1);
                p[1] = 1;
            }
        }

    sir = sector_at(SIR_TRACK, SIR_SECTOR);
    for (i = 0; i < 11 && label[i] != 0; i++)
        sir[SIR_LABEL + i] = (unsigned char) toupper((unsigned char) label[i]);
    sir[SIR_VOLUME + 1] = 1;
    sir[SIR_FIRST_FREE] = 1;
    sir[SIR_FIRST_FREE + 1] = 1;
    sir[SIR_LAST_FREE] = (unsigned char) (tracks - 1);
    sir[SIR_LAST_FREE + 1] = (unsigned char) sectors;
    sir[SIR_FREE_COUNT] = (unsigned char) (((tracks - 1) * sectors) >> 8);
    sir[SIR_FREE_COUNT + 1] = (unsigned char) (((tracks - 1) * sectors) & 255);
    today(sir + SIR_DATE);
    sir[SIR_MAX_TRACK] = (unsigned char) (tracks - 1);
    sir[SIR_MAX_SECTOR] = (unsigned char) sectors;
}

static void read_disk(const char *name)
{
    FILE          *in = fopen(name, "rb");
    unsigned char *sir;

    if (in == NULL) {
        perror(name);
        exit(1);
    }
    fseek(in, 0, SEEK_END);
    disk_size = ftell(in);
    rewind(in);
    disk = malloc((size_t) disk_size);
    if (disk == NULL || fread(disk, 1, (size_t) disk_size, in) != (size_t) disk_size)
        die("cannot read", name);
    fclose(in);

    /* the geometry is in the SIR, which is in the track 0 whatever it is */
    sectors = disk[(SIR_SECTOR - 1) * SECTOR_SIZE + SIR_MAX_SECTOR];
    tracks = disk[(SIR_SECTOR - 1) * SECTOR_SIZE + SIR_MAX_TRACK] + 1;
    /* a double density disk has a single density track 0 : the image has fewer sectors than
       tracks * sectors, the missing ones are in the track 0 (20 sectors instead of 36) */
    sectors0 = sectors;
    if (tracks > 1 && disk_size < (long) tracks * sectors * SECTOR_SIZE) {
        long first = disk_size / SECTOR_SIZE - (long) (tracks - 1) * sectors;

        if (first >= 10 && first < sectors)
            sectors0 = (int) first;
    }
    /* an image may be shorter than its geometry : sector_at() checks every access */
    if (sectors < 5 || tracks < 2 || disk_size < (long) sectors * 2 * SECTOR_SIZE)
        die("this is not a FLEX disk image", name);
    sir = sector_at(SIR_TRACK, SIR_SECTOR);
    (void) sir;
}

static void write_disk(const char *name)
{
    FILE *out = fopen(name, "wb");

    if (out == NULL) {
        perror(name);
        exit(1);
    }
    fwrite(disk, 1, (size_t) disk_size, out);
    fclose(out);
}

/* the name NAME.EXT in the 8 + 3 characters of an entry */
static void split_name(const char *text, unsigned char *name, unsigned char *ext)
{
    int i = 0, j = 0;

    memset(name, 0, 8);
    memset(ext, 0, 3);
    while (*text != 0 && *text != '.') {
        if (i == 8)
            die("the name has more than 8 characters", text);
        name[i++] = (unsigned char) toupper((unsigned char) *text++);
    }
    if (*text == '.')
        text++;
    while (*text != 0) {
        if (j == 3)
            die("the extension has more than 3 characters", text);
        ext[j++] = (unsigned char) toupper((unsigned char) *text++);
    }
    if (i == 0)
        die("empty name", "");
}

/* put the file in the disk */
static void add_file(const char *text_name)
{
    unsigned char  name[8], ext[3], date[3];
    unsigned char *sir = sector_at(SIR_TRACK, SIR_SECTOR);
    unsigned char *entry = NULL;
    int            needed = (int) ((file_size + DATA_SIZE - 1) / DATA_SIZE);
    int            free_count = sir[SIR_FREE_COUNT] * 256 + sir[SIR_FREE_COUNT + 1];
    int            track, sector, dir_track, dir_sector, i;
    int            first_track, first_sector, last_track = 0, last_sector = 0;

    split_name(text_name, name, ext);
    if (needed == 0)
        needed = 1;
    if (needed > free_count)
        die("the disk is full", text_name);

    /* the directory : the name must be new, and there must be a free entry */
    dir_track = DIR_TRACK;
    dir_sector = DIR_SECTOR;
    while (dir_track != 0 || dir_sector != 0) {
        unsigned char *p = sector_at(dir_track, dir_sector);

        for (i = 0; i < ENTRIES; i++) {
            unsigned char *e = p + 16 + i * ENTRY_SIZE;

            if (e[0] == 0 || (e[0] & 0x80)) {
                if (entry == NULL)
                    entry = e;
                continue;
            }
            if (memcmp(e, name, 8) == 0 && memcmp(e + 8, ext, 3) == 0)
                die("the file is already on the disk", text_name);
        }
        dir_track = p[0];
        dir_sector = p[1];
    }
    if (entry == NULL)
        die("the directory is full", text_name);

    /* the sectors, taken from the start of the chain of the free sectors */
    first_track = track = sir[SIR_FIRST_FREE];
    first_sector = sector = sir[SIR_FIRST_FREE + 1];
    for (i = 0; i < needed; i++) {
        unsigned char *p = sector_at(track, sector);
        int            next_track = p[0], next_sector = p[1];
        long           from = (long) i * DATA_SIZE;
        long           count = file_size - from;

        if (count > DATA_SIZE)
            count = DATA_SIZE;
        if (count < 0)
            count = 0;
        memset(p, 0, SECTOR_SIZE);
        p[2] = (unsigned char) ((i + 1) >> 8);
        p[3] = (unsigned char) ((i + 1) & 255);
        memcpy(p + 4, file_data + from, (size_t) count);
        last_track = track;
        last_sector = sector;
        if (i < needed - 1) {
            p[0] = (unsigned char) next_track;      /* the next one is the next free one */
            p[1] = (unsigned char) next_sector;
        }
        track = next_track;
        sector = next_sector;
    }
    /* the free chain starts after the last sector taken */
    sir[SIR_FIRST_FREE] = (unsigned char) track;
    sir[SIR_FIRST_FREE + 1] = (unsigned char) sector;
    free_count -= needed;
    sir[SIR_FREE_COUNT] = (unsigned char) (free_count >> 8);
    sir[SIR_FREE_COUNT + 1] = (unsigned char) (free_count & 255);
    if (free_count == 0) {
        sir[SIR_FIRST_FREE] = sir[SIR_FIRST_FREE + 1] = 0;
        sir[SIR_LAST_FREE] = sir[SIR_LAST_FREE + 1] = 0;
    }

    today(date);
    memset(entry, 0, ENTRY_SIZE);
    memcpy(entry, name, 8);
    memcpy(entry + 8, ext, 3);
    entry[13] = (unsigned char) first_track;
    entry[14] = (unsigned char) first_sector;
    entry[15] = (unsigned char) last_track;
    entry[16] = (unsigned char) last_sector;
    entry[17] = (unsigned char) (needed >> 8);
    entry[18] = (unsigned char) (needed & 255);
    memcpy(entry + 21, date, 3);
}

/* ----------------------------------------------------------------- main */

static void usage(void)
{
    fprintf(stderr, "usage: flexcmd [-o file.cmd] [-d disk.dsk [-f] [-l label]] [-n NAME.EXT] [input.s19]\n");
    exit(2);
}

static int has_dsk_suffix(const char *name)
{
    size_t len = strlen(name);

    if (len < 4)
        return 0;
    return strcmp(name + len - 4, ".DSK") == 0 || strcmp(name + len - 4, ".dsk") == 0;
}

int main(int argc, char **argv)
{
    const char *input = NULL, *cmd_name = NULL, *disk_name = NULL;
    const char *label = "", *file_name = NULL;
    char        default_name[40];
    int         format = 0, i;
    FILE       *probe;

    for (i = 1; i < argc; i++) {
        if (strcmp(argv[i], "-o") == 0 && i + 1 < argc)
            cmd_name = argv[++i];
        else if (strcmp(argv[i], "-d") == 0 && i + 1 < argc)
            disk_name = argv[++i];
        else if (strcmp(argv[i], "-n") == 0 && i + 1 < argc)
            file_name = argv[++i];
        else if (strcmp(argv[i], "-l") == 0 && i + 1 < argc)
            label = argv[++i];
        else if (strcmp(argv[i], "-f") == 0)
            format = 1;
        else if (argv[i][0] != '-' && input == NULL)
            input = argv[i];
        else
            usage();
    }
    if (input == NULL && (disk_name == NULL || !format))
        usage();
    if (cmd_name == NULL && disk_name == NULL)
        usage();

    if (cmd_name != NULL && has_dsk_suffix(cmd_name)) {
        fprintf(stderr, "flexcmd: -o writes a .CMD file, refusing to write \"%s\" (use -d for a disk image)\n", cmd_name);
        return 1;
    }
    if ((format || *label) && disk_name == NULL) {
        fprintf(stderr, "flexcmd: -f and -l need -d disk.dsk\n");
        return 1;
    }

    if (input != NULL)
        read_input(input);

    if (cmd_name != NULL && input != NULL)
        write_cmd(cmd_name);

    if (disk_name != NULL) {
        probe = fopen(disk_name, "rb");
        if (probe == NULL || format) {
            format_disk(label);
        } else {
            fclose(probe);
            read_disk(disk_name);
        }
        if (input != NULL) {
            if (file_name == NULL) {
                const char *base = strrchr(input, '/');
                char       *dot;

                base = base != NULL ? base + 1 : input;
                snprintf(default_name, sizeof default_name, "%s", base);
                dot = strrchr(default_name, '.');
                if (dot != NULL)
                    *dot = 0;
                strncat(default_name, ".CMD", sizeof default_name - strlen(default_name) - 1);
                file_name = default_name;
            }
            add_file(file_name);
        }
        write_disk(disk_name);
    }
    return 0;
}
