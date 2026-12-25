/*
 * cpmdisk : put files on a CP/M 2.2 disk image of the Altair 8800
 * (88-DCDD, 8 inch, 77 tracks of 32 sectors of 137 bytes).
 *
 *   cpmdisk -n disk.dsk                 create an empty disk
 *   cpmdisk -l disk.dsk                 list the files
 *   cpmdisk disk.dsk file ...           copy files to the disk
 *   cpmdisk -g disk.dsk NAME.COM out    copy a file from the disk
 *
 * The files go to the user 0.  A file of the same name is replaced.
 * Exit code : 0 ok, 1 error, 3 the disk is full (the file is not copied).
 *
 * PolyForm Noncommercial 1.0.0, see LICENSE.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>

#define TRACKS          77
#define SECTORS         32
#define SECTOR_SIZE     137
#define IMAGE_SIZE      (TRACKS * SECTORS * SECTOR_SIZE)
#define SYSTEM_TRACKS   6           /* these tracks have another format */

/* the disk parameter block of this CP/M */
#define RECORD_SIZE     128
#define RESERVED_TRACKS 2           /* OFF */
#define BLOCK_RECORDS   16          /* blocks of 2K */
#define BLOCKS          150         /* DSM + 1 */
#define DIR_ENTRIES     64          /* DRM + 1 */
#define DIR_BLOCKS      2           /* AL0 = C0H */
#define ENTRY_SIZE      32
#define ENTRY_BLOCKS    8           /* EXM = 0 : 16K in an entry */
#define ENTRY_RECORDS   128
#define DELETED         0xE5

/* the sector translation table of the BIOS */
static const int skew[SECTORS] = {
     1,  9, 17, 25,  3, 11, 19, 27,  5, 13, 21, 29,  7, 15, 23, 31,
     2, 10, 18, 26,  4, 12, 20, 28,  6, 14, 22, 30,  8, 16, 24, 32
};

static unsigned char image[IMAGE_SIZE + SECTOR_SIZE];
static size_t        image_size;    /* some images have a few bytes more */

/* ---------------------------------------------------------------- sectors */

/* the sector of the image which holds a record (128 bytes) of the CP/M area */
static unsigned char *sector_of(int record)
{
    int track    = RESERVED_TRACKS + record / SECTORS;
    int sector   = skew[record % SECTORS] - 1;

    /* on the data tracks the BIOS skews the sectors a second time */
    if (track >= SYSTEM_TRACKS)
        sector = (sector * 17) % SECTORS;
    return image + (long) (track * SECTORS + sector) * SECTOR_SIZE;
}

static unsigned char *data_of(int record)
{
    int track = RESERVED_TRACKS + record / SECTORS;

    return sector_of(record) + (track < SYSTEM_TRACKS ? 3 : 7);
}

static void set_checksum(unsigned char *s)
{
    int      track = s[0] & 0x7F;
    unsigned sum = 0;
    int      i;

    if (track < SYSTEM_TRACKS) {
        for (i = 0; i < RECORD_SIZE; i++)
            sum += s[3 + i];
        s[132] = sum & 0xFF;
    } else {
        for (i = 0; i < RECORD_SIZE; i++)
            sum += s[7 + i];
        sum += s[2] + s[3] + s[5] + s[6];
        s[4] = sum & 0xFF;
    }
}

static void write_record(int record, const unsigned char *data)
{
    memcpy(data_of(record), data, RECORD_SIZE);
    set_checksum(sector_of(record));
}

static void format_disk(void)
{
    int track, sector;

    memset(image, 0, IMAGE_SIZE);
    for (track = 0; track < TRACKS; track++) {
        for (sector = 0; sector < SECTORS; sector++) {
            unsigned char *s = image + (long) (track * SECTORS + sector) * SECTOR_SIZE;

            s[0] = 0x80 | track;
            s[2] = 0x01;
            if (track < SYSTEM_TRACKS) {
                memset(s + 3, DELETED, RECORD_SIZE);
                s[131] = 0xFF;
            } else {
                s[1] = (sector * 17) % SECTORS;
                memset(s + 3, DELETED, RECORD_SIZE + 4);
                s[135] = 0xFF;
            }
            set_checksum(s);
        }
    }
    image_size = IMAGE_SIZE;
}

/* ---------------------------------------------------------------- directory */

static unsigned char *entry(int n)
{
    return data_of(n / 4) + (n % 4) * ENTRY_SIZE;
}

/* the sector of an entry has changed */
static void entry_changed(int n)
{
    set_checksum(sector_of(n / 4));
}

/* "name.ext" -> 11 characters, upper case, padded with blanks */
static void cpm_name(const char *path, char *name)
{
    const char *p = strrchr(path, '/');
    int         i = 0;

    p = p != NULL ? p + 1 : path;
    memset(name, ' ', 11);
    while (*p != 0 && *p != '.') {
        if (i < 8)
            name[i++] = toupper((unsigned char) *p);
        p++;
    }
    if (*p == '.') {
        p++;
        for (i = 8; *p != 0 && i < 11; p++)
            name[i++] = toupper((unsigned char) *p);
    }
}

static int same_name(const unsigned char *e, const char *name)
{
    int i;

    if (e[0] != 0)                  /* user 0, not deleted */
        return 0;
    for (i = 0; i < 11; i++)
        if ((e[1 + i] & 0x7F) != name[i])
            return 0;
    return 1;
}

static void used_blocks(char *used)
{
    int n, i;

    memset(used, 0, BLOCKS);
    for (i = 0; i < DIR_BLOCKS; i++)
        used[i] = 1;
    for (n = 0; n < DIR_ENTRIES; n++) {
        const unsigned char *e = entry(n);

        if (e[0] == DELETED)
            continue;
        for (i = 0; i < 16; i++)
            if (e[16 + i] != 0 && e[16 + i] < BLOCKS)
                used[e[16 + i]] = 1;
    }
}

static int add_file(const char *path)
{
    static unsigned char content[BLOCKS * BLOCK_RECORDS * RECORD_SIZE + 1];
    char   name[11], used[BLOCKS];
    FILE  *f = fopen(path, "rb");
    size_t size;
    int    records, blocks, entries, free_blocks = 0, free_entries = 0;
    int    n, i, record = 0, block = 0, extent = 0;

    if (f == NULL) {
        perror(path);
        return 1;
    }
    size = fread(content, 1, sizeof content, f);
    fclose(f);
    records = (size + RECORD_SIZE - 1) / RECORD_SIZE;
    blocks  = (records + BLOCK_RECORDS - 1) / BLOCK_RECORDS;
    entries = records == 0 ? 1 : (records + ENTRY_RECORDS - 1) / ENTRY_RECORDS;
    if (size < (size_t) records * RECORD_SIZE)
        memset(content + size, 0x1A, records * RECORD_SIZE - size);

    /* remove the old file, then see if the new one fits */
    cpm_name(path, name);
    for (n = 0; n < DIR_ENTRIES; n++) {
        if (same_name(entry(n), name)) {
            entry(n)[0] = DELETED;
            entry_changed(n);
        }
    }
    used_blocks(used);
    for (i = 0; i < BLOCKS; i++)
        free_blocks += !used[i];
    for (n = 0; n < DIR_ENTRIES; n++)
        free_entries += entry(n)[0] == DELETED;
    if (blocks > free_blocks || entries > free_entries) {
        fprintf(stderr, "%s : the disk is full\n", path);
        return 3;
    }

    for (n = 0; n < DIR_ENTRIES && extent < entries; n++) {
        unsigned char *e = entry(n);
        int            in_entry, r;

        if (e[0] != DELETED)
            continue;
        in_entry = records - record;
        if (in_entry > ENTRY_RECORDS)
            in_entry = ENTRY_RECORDS;
        memset(e, 0, ENTRY_SIZE);
        memcpy(e + 1, name, 11);
        e[12] = extent;
        e[15] = in_entry;
        for (i = 0; i < ENTRY_BLOCKS && i * BLOCK_RECORDS < in_entry; i++) {
            while (used[block])
                block++;
            used[block] = 1;
            e[16 + i] = block;
            for (r = 0; r < BLOCK_RECORDS && i * BLOCK_RECORDS + r < in_entry; r++)
                write_record(block * BLOCK_RECORDS + r,
                             content + (size_t) (record + i * BLOCK_RECORDS + r) * RECORD_SIZE);
        }
        entry_changed(n);
        record += in_entry;
        extent++;
    }
    return 0;
}

static int get_file(const char *wanted, const char *output)
{
    char  name[11];
    FILE *f;
    int   extent, n, i, found = 0;

    cpm_name(wanted, name);
    f = fopen(output, "wb");
    if (f == NULL) {
        perror(output);
        return 1;
    }
    for (extent = 0; extent < 32; extent++) {
        for (n = 0; n < DIR_ENTRIES; n++) {
            const unsigned char *e = entry(n);

            if (!same_name(e, name) || e[12] != extent)
                continue;
            found = 1;
            for (i = 0; i < e[15]; i++) {
                int block = e[16 + i / BLOCK_RECORDS];

                fwrite(data_of(block * BLOCK_RECORDS + i % BLOCK_RECORDS), 1, RECORD_SIZE, f);
            }
        }
    }
    fclose(f);
    if (!found) {
        fprintf(stderr, "%s : not on the disk\n", wanted);
        remove(output);
        return 1;
    }
    return 0;
}

static void list_files(void)
{
    char used[BLOCKS];
    int  n, i, m, free_blocks = 0;

    for (n = 0; n < DIR_ENTRIES; n++) {
        const unsigned char *e = entry(n);
        char                 name[11];
        int                  records = 0;

        if (e[0] != 0 || e[12] != 0)        /* one line for a file */
            continue;
        for (i = 0; i < 11; i++)
            name[i] = e[1 + i] & 0x7F;
        for (m = 0; m < DIR_ENTRIES; m++)
            if (same_name(entry(m), name))
                records += entry(m)[15];
        printf("%.8s.%.3s %4dK\n", name, name + 8, (records + 7) / 8);
    }
    used_blocks(used);
    for (i = 0; i < BLOCKS; i++)
        free_blocks += !used[i];
    printf("%dK free\n", free_blocks * 2);
}

/* ---------------------------------------------------------------- image */

static int load_image(const char *path)
{
    FILE *f = fopen(path, "rb");

    if (f == NULL) {
        perror(path);
        return 1;
    }
    image_size = fread(image, 1, sizeof image, f);
    fclose(f);
    if (image_size < IMAGE_SIZE || image_size >= sizeof image) {
        fprintf(stderr, "%s : not an 8 inch Altair disk image\n", path);
        return 1;
    }
    return 0;
}

static int save_image(const char *path)
{
    FILE *f = fopen(path, "wb");

    if (f == NULL || fwrite(image, 1, image_size, f) != image_size || fclose(f) != 0) {
        perror(path);
        return 1;
    }
    return 0;
}

static void usage(void)
{
    fprintf(stderr, "usage: cpmdisk -n disk.dsk\n"
                    "       cpmdisk -l disk.dsk\n"
                    "       cpmdisk disk.dsk file ...\n"
                    "       cpmdisk -g disk.dsk NAME.EXT output\n");
    exit(2);
}

int main(int argc, char **argv)
{
    int i, status = 0;

    if (argc == 3 && strcmp(argv[1], "-n") == 0) {
        format_disk();
        return save_image(argv[2]);
    }
    if (argc == 3 && strcmp(argv[1], "-l") == 0) {
        if (load_image(argv[2]))
            return 1;
        list_files();
        return 0;
    }
    if (argc == 5 && strcmp(argv[1], "-g") == 0) {
        if (load_image(argv[2]))
            return 1;
        return get_file(argv[3], argv[4]);
    }
    if (argc < 3 || argv[1][0] == '-')
        usage();
    if (load_image(argv[1]))
        return 1;
    /* a file which does not fit leaves the image as it was before it */
    for (i = 2; i < argc && status == 0; i++) {
        status = add_file(argv[i]);
        if (status == 0 && save_image(argv[1]))
            return 1;
    }
    return status;
}
