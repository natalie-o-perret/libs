#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int32_t blood_barcode_encode(const uint8_t *, size_t, int32_t, int64_t, int64_t,
    uint8_t *, size_t, int32_t *, size_t);
int32_t blood_barcode_decode(const uint8_t *, size_t, int64_t, int64_t,
    uint8_t *, size_t, uint8_t *, size_t, int32_t *, size_t);
int32_t blood_barcode_decode_into(const uint8_t *, size_t, int64_t, int64_t,
    uint8_t *, size_t, uint8_t *, size_t, int32_t *, size_t);

static void check_retry(void)
{
    uint8_t input[512], text[512], bytes[512], sentinel[512];
    int32_t dims[2], meta[3];
    uint8_t tiny = 17;
    memset(input, 'x', sizeof(input));
    memset(sentinel, 42, sizeof(sentinel));
    assert(blood_barcode_encode(input, sizeof(input), 9, 1, 1, &tiny, 1, dims, 2) == 2);
    assert(tiny == 17 && dims[0] > 1 && dims[1] > 1);
    size_t count = (size_t)dims[0] * dims[1];
    uint8_t *pixels = malloc(count);
    assert(pixels);
    assert(blood_barcode_encode(input, sizeof(input), 9, 1, 1, pixels, count, dims, 2) == 0);
    memcpy(text, sentinel, sizeof(text));
    memcpy(bytes, sentinel, sizeof(bytes));
    assert(blood_barcode_decode_into(pixels, count, dims[0], dims[1], text, 256, bytes, 512, meta, 3) == 8);
    assert(meta[0] == 9 && meta[1] == 512 && meta[2] == 512);
    assert(blood_barcode_decode_into(pixels, count, dims[0], dims[1], text, 512, bytes, 256, meta, 3) == 8);
    assert(memcmp(text, sentinel, 512) == 0 && memcmp(bytes, sentinel, 512) == 0);
    assert(blood_barcode_decode(pixels, count, dims[0], dims[1], text, 512, bytes, 512, meta, 3) == 0);
    assert(memcmp(text, input, 512) == 0 && memcmp(bytes, input, 512) == 0);
    free(pixels);
}

int main(void)
{
    int32_t dims[2] = {0}, meta[3] = {0};
    uint8_t guard[4] = {11, 22, 33, 44};
    const uint8_t input[] = "hello shim";
    assert(blood_barcode_encode(input, 10, 9, INT64_MAX, INT64_MAX, NULL, 0, dims, 2) == 1);
    assert(blood_barcode_encode(input, 10, 9, INT64_MIN, 1, NULL, 0, dims, 2) == 1);
    assert(blood_barcode_encode(input, 10, 9, 16384, 16384, NULL, 0, dims, 2) == 1);
    assert(blood_barcode_encode(input, 10, 9, 160, 160, NULL, 0, NULL, 2) == 2);
    assert(blood_barcode_encode(input, 10, 9, 160, 160, NULL, 0, dims, 1) == 2);
    assert(blood_barcode_encode(input, 10, 9, 160, 160, NULL, 1, dims, 2) == 2);
    assert(blood_barcode_encode(NULL, 10, 9, 160, 160, NULL, 0, dims, 2) == 3);
    assert(blood_barcode_encode(input, SIZE_MAX, 9, 160, 160, NULL, 0, dims, 2) == 3);
    assert(blood_barcode_encode(input, 10, -1, 160, 160, NULL, 0, dims, 2) == 4);
    assert(blood_barcode_encode(input, 10, 12, 160, 160, NULL, 0, dims, 2) == 4);
    assert(blood_barcode_encode(input, 10, 0, 160, 160, NULL, 0, dims, 2) == 4);
    assert(blood_barcode_encode(input, 10, 10, 160, 160, NULL, 0, dims, 2) == 4);
    assert(blood_barcode_encode(input, 10, 9, 160, 160, guard, 1, dims, 2) == 2);
    assert(guard[0] == 11 && guard[1] == 22 && guard[2] == 33 && guard[3] == 44);
    assert(blood_barcode_decode(NULL, 1024, 32, 32, NULL, 0, NULL, 0, meta, 3) == 2);
    assert(blood_barcode_decode(guard, SIZE_MAX, 32, 32, NULL, 0, NULL, 0, meta, 3) == 2);
    assert(blood_barcode_decode(guard, 1, INT64_MAX, 2, NULL, 0, NULL, 0, meta, 3) == 1);
    assert(blood_barcode_decode(guard, 4, 2, 2, NULL, 0, NULL, 0, NULL, 3) == 2);
    assert(blood_barcode_decode(guard, 4, 2, 2, NULL, 0, NULL, 0, meta, 2) == 2);
    assert(blood_barcode_decode(guard, 4, 2, 2, NULL, 1, NULL, 0, meta, 3) == 2);
    assert(blood_barcode_decode(guard, 4, 2, 2, NULL, 0, NULL, 1, meta, 3) == 2);
    assert(blood_barcode_encode(input, 10, 9, 160, 160, NULL, 0, dims, 2) == 0);
    size_t count = (size_t)dims[0] * dims[1];
    uint8_t *pixels = malloc(count);
    assert(pixels);
    assert(blood_barcode_encode(input, 10, 9, 160, 160, pixels, count, dims, 2) == 0);
    assert(blood_barcode_decode(pixels, count, dims[0], dims[1], NULL, 0, NULL, 0, meta, 3) == 0);
    assert(meta[0] == 9 && meta[1] == 10 && meta[2] == 10);
    assert(blood_barcode_decode(pixels, count, dims[0], dims[1], guard, 1, guard + 2, 1, meta, 3) == 2);
    assert(guard[0] == 11 && guard[1] == 22 && guard[2] == 33 && guard[3] == 44);
    uint8_t text[10], bytes[10];
    assert(blood_barcode_decode(pixels, count, dims[0], dims[1], text, 10, bytes, 10, meta, 3) == 0);
    assert(memcmp(text, input, 10) == 0 && memcmp(bytes, input, 10) == 0);
    uint8_t wide_text[11] = {0}, wide_bytes[12] = {0};
    wide_text[10] = 15;
    wide_bytes[10] = 16;
    assert(blood_barcode_decode(pixels, count, dims[0], dims[1], wide_text, 11, wide_bytes, 12, meta, 3) == 2);
    assert(blood_barcode_decode_into(pixels, count, dims[0], dims[1], NULL, 11, wide_bytes, 12, meta, 3) == 2);
    assert(blood_barcode_decode_into(pixels, count, dims[0], dims[1], wide_text, 11, wide_bytes, 12, meta, 3) == 0);
    assert(meta[0] == 9 && meta[1] == 10 && meta[2] == 10);
    assert(memcmp(wide_text, input, 10) == 0 && memcmp(wide_bytes, input, 10) == 0);
    assert(wide_text[10] == 15 && wide_bytes[10] == 16);
    const uint8_t nul_input[3] = {'a', 0, 'b'};
    assert(blood_barcode_encode(nul_input, 3, 9, 160, 160, pixels, count, dims, 2) == 0);
    assert(blood_barcode_decode(pixels, count, dims[0], dims[1], NULL, 0, NULL, 0, meta, 3) == 7);
    assert(blood_barcode_decode(pixels, count, dims[0], dims[1], guard, 1, guard + 2, 1, meta, 3) == 7);
    assert(blood_barcode_decode_into(pixels, count, dims[0], dims[1], guard, 1, guard + 2, 1, meta, 3) == 7);
    assert(guard[0] == 11 && guard[1] == 22 && guard[2] == 33 && guard[3] == 44);
    free(pixels);
    check_retry();
    puts("barcode shim: all boundary and roundtrip checks passed");
    return 0;
}
