/* Read-only libarchive adapter shared by the five language packages. */
#define _POSIX_C_SOURCE 200809L
#include <archive.h>
#include <archive_entry.h>
#include <errno.h>
#include <fcntl.h>
#include <inttypes.h>
#include <locale.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#define MIB (1024U * 1024U)
#define MAX_MEMBER (64U * MIB)
#define MAX_TOTAL (256U * MIB)
#define MAX_HEADERS 10000U

struct output {
    unsigned char *data;
    size_t size, capacity, limit;
};

static bool reserve(struct output *out, size_t n) {
    if (n > out->limit - out->size) return false;
    size_t needed = out->size + n;
    if (needed > out->capacity) {
        size_t cap = needed * 2;
        if (cap > out->limit) cap = out->limit;
        void *next = realloc(out->data, cap);
        if (!next) return false;
        out->data = next;
        out->capacity = cap;
    }
    return true;
}

static bool append(struct output *out, const void *data, size_t n) {
    if (!reserve(out, n)) return false;
    memcpy(out->data + out->size, data, n);
    out->size += n;
    return true;
}

static bool safe_name(const char *s) {
    if (!s || !*s || *s == '/' || strlen(s) > 4096) return false;
    for (const char *p = s; *p; ++p) {
        if ((unsigned char)*p < 32 || *p == 127 || *p == '\\' || *p == ':') return false;
        if ((p == s || p[-1] == '/') && p[0] == '.' && p[1] == '.' &&
            (!p[2] || p[2] == '/')) return false;
    }
    return true;
}

/* Some libarchive versions skip the seekable reader for an empty ZIP.
 * Its entire directory is the end record plus an optional comment. */
static bool empty_zip(int fd, off_t size) {
    static const unsigned char empty_directory[20] = {'P', 'K', 5, 6};
    unsigned char record[22];
    return size >= 22 && size <= 22 + 65535 &&
           pread(fd, record, sizeof(record), 0) == (ssize_t)sizeof(record) &&
           !memcmp(record, empty_directory, sizeof(empty_directory)) &&
           size == 22 + record[20] + 256 * record[21];
}

static bool configure(struct archive *a, bool raw_only) {
    /* Require native filters and the ZIP central directory. The streaming
     * ZIP reader can mistake symlinks for regular files. */
    return archive_read_support_filter_gzip(a) == ARCHIVE_OK &&
           archive_read_support_filter_bzip2(a) == ARCHIVE_OK &&
           archive_read_support_filter_xz(a) == ARCHIVE_OK &&
           archive_read_support_filter_zstd(a) == ARCHIVE_OK &&
           (raw_only || (archive_read_support_format_zip_seekable(a) == ARCHIVE_OK &&
                         archive_read_support_format_7zip(a) == ARCHIVE_OK &&
                         archive_read_support_format_tar(a) == ARCHIVE_OK)) &&
           archive_read_support_format_empty(a) == ARCHIVE_OK &&
           archive_read_support_format_raw(a) == ARCHIVE_OK;
}

/* Withhold the output if any later read fails or exceeds a limit. */
static bool scan(struct archive *a, long requested, struct output *out, bool *retry_raw) {
    size_t total = 0;
    long index = 0;
    struct archive_entry *entry;
    for (unsigned headers = 0; ; ++headers) {
        int status = archive_read_next_header(a, &entry);
        if (status == ARCHIVE_EOF) {
            /* A 512-byte run of zeros can be mistaken for an empty TAR.
             * With no actual TAR headers, preserve the compressed payload. */
            if (headers == 0 && archive_filter_code(a, 0) != ARCHIVE_FILTER_NONE &&
                (archive_format(a) & ARCHIVE_FORMAT_BASE_MASK) == ARCHIVE_FORMAT_TAR) {
                *retry_raw = true;
                return false;
            }
            if (archive_format(a) == ARCHIVE_FORMAT_EMPTY) {
                /* Empty compressed streams have no raw header. */
                return archive_filter_code(a, 0) != ARCHIVE_FILTER_NONE &&
                       (requested == 0 || (requested < 0 && append(out, "0\tdata\n", 7)));
            }
            return requested < index && archive_format(a) != 0 &&
                   archive_read_has_encrypted_entries(a) <= 0;
        }
        if (status != ARCHIVE_OK || headers >= MAX_HEADERS) return false;
        bool raw = archive_format(a) == ARCHIVE_FORMAT_RAW;
        if (raw && archive_filter_code(a, 0) == ARCHIVE_FILTER_NONE) return false;
        const char *name = raw ? "data" : archive_entry_pathname_utf8(entry);
        if (!safe_name(name) || archive_entry_is_encrypted(entry) ||
            archive_entry_symlink(entry) || archive_entry_hardlink(entry)) return false;
        bool directory = archive_entry_filetype(entry) == AE_IFDIR;
        if (!directory && archive_entry_filetype(entry) != AE_IFREG) return false;
        size_t bound = MAX_MEMBER;
        if (archive_entry_size_is_set(entry)) {
            la_int64_t declared = archive_entry_size(entry);
            if (declared < 0 || declared > (directory ? 0 : MAX_MEMBER) ||
                declared > (la_int64_t)(MAX_TOTAL - total)) return false;
            bound = (size_t)declared;
        }
        unsigned char buffer[65536];
        size_t size = 0;
        for (;;) {
            /* Read the selected payload straight into its private staging
             * buffer. Keep scanning all other entries and probe for excess
             * bytes even when we reach the exact limit. */
            unsigned char *dst = buffer;
            size_t chunk = sizeof(buffer);
            if (requested == index && !directory && size < bound) {
                size_t room = bound - size;
                if (room < chunk) chunk = room;
                if (!reserve(out, chunk)) return false;
                dst = out->data + out->size;
            }
            la_ssize_t n = archive_read_data(a, dst, chunk);
            if (n < 0) return false;
            if (n == 0) break;
            if (directory) return false;
            size += (size_t)n;
            total += (size_t)n;
            if (size > bound || total > MAX_TOTAL) return false;
            if (requested == index) out->size += (size_t)n;
        }
        if (archive_entry_size_is_set(entry) && (la_int64_t)size != archive_entry_size(entry))
            return false;
        if (directory) continue;
        if (requested < 0) {
            char line[4160];
            int len = snprintf(line, sizeof(line), "%zu\t%s\n", size, name);
            if (len <= 0 || (size_t)len >= sizeof(line) || !append(out, line, (size_t)len))
                return false;
        }
        ++index;
    }
}

int main(int argc, char **argv) {
    long requested = -1;
    if (argc == 4 && !strcmp(argv[1], "read")) {
        char *end;
        errno = 0;
        requested = strtol(argv[3], &end, 10);
        if (errno || *end || !*argv[3] || strspn(argv[3], "0123456789") != strlen(argv[3]) ||
            requested < 0 || requested >= MAX_HEADERS) return 2;
    } else if (argc != 3 || strcmp(argv[1], "entries")) {
        fputs("usage: libs-archive entries FILE | read FILE INDEX\n", stderr);
        return 2;
    }

    if (!setlocale(LC_CTYPE, "C.UTF-8")) setlocale(LC_CTYPE, "");
    struct output out = {.limit = requested < 0 ? MIB : MAX_MEMBER};
    struct stat st;
    int fd = open(argv[2], O_RDONLY | O_NONBLOCK | O_CLOEXEC);
    bool ok = fd >= 0 && !fstat(fd, &st) && S_ISREG(st.st_mode);
    if (ok && empty_zip(fd, st.st_size)) {
        ok = requested < 0;
    } else if (ok) {
        for (int attempt = 0; attempt < 2; ++attempt) {
            struct archive *a = archive_read_new();
            bool retry_raw = false;
            ok = a && configure(a, attempt != 0) &&
                 archive_read_open_fd(a, fd, 65536) == ARCHIVE_OK &&
                 scan(a, requested, &out, &retry_raw);
            if (a && archive_read_free(a) != ARCHIVE_OK) {
                ok = false;
                break;
            }
            if (!retry_raw || lseek(fd, 0, SEEK_SET) != 0) break;
        }
    }
    if (fd >= 0) close(fd);
    if (ok && out.size) ok = fwrite(out.data, 1, out.size, stdout) == out.size && !fflush(stdout);
    free(out.data);
    if (!ok) fputs("Cannot read archive or entry within safety limits\n", stderr);
    return ok ? 0 : 1;
}
