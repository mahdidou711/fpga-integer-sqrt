/*
 * test_isqrt_exhaustive.c: isqrt_u32 host validation (isqrt.h).
 *
 * 1. Compare isqrt_u32(a) to the integer square root reference floor(sqrt(a))
 *    over all 2^32 unsigned inputs from 0 through 0xFFFFFFFF.
 *    The reference is incrementally maintained in whole arithmetic:
 *    floor(sqrt(a)) changes from r to r + 1 exactly when a = (r + 1)^2.
 * 2. Check the benchmark measurement set: tab[i] = i * i, root = i,
 *    for i = 0 ... 199.
 *
 * Compilation : gcc -O2 -Wall -Wextra -o test_isqrt_exhaustive test_isqrt_exhaustive.c
 * Performance: ./test_isqrt_exhaustive (return code 0 if no error)
 */
#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>

#include "../app/isqrt.h"

#define CASE_COUNT 200

int main(void)
{
    uint64_t a;
    uint64_t errors = 0;
    uint32_t ref = 0;
    uint32_t tab[CASE_COUNT];
    uint32_t i;
    unsigned table_errors = 0;

    /* 1. Comprehensive scan of the 2^32 entries. */
    for (a = 0; a <= UINT32_MAX; a++) {
        uint32_t res;

        if ((uint64_t)(ref + 1U) * (uint64_t)(ref + 1U) == a) {
            ref++;
        }
        res = isqrt_u32((uint32_t)a);
        if (res != ref) {
            if (errors < 10U) {
                printf("ERROR a=%" PRIu64 " actual=%" PRIu32 " expected=%" PRIu32 "\n",
                       a, res, ref);
            }
            errors++;
        }
    }
    printf("inputs_tested=%" PRIu64 "\n", a);
    printf("max_root=%" PRIu32 "\n", ref);
    printf("exhaustive_errors=%" PRIu64 "\n", errors);

    /* 2. Benchmark measurement set: tab[i] = i * i. */
    for (i = 0; i < CASE_COUNT; i++) {
        tab[i] = i * i;
    }
    for (i = 0; i < CASE_COUNT; i++) {
        if (tab[i] != i * i || isqrt_u32(tab[i]) != i) {
            table_errors++;
        }
    }
    printf("table_cases=%u\n", (unsigned)CASE_COUNT);
    printf("table_errors=%u\n", table_errors);

    return (errors == 0U && table_errors == 0U) ? 0 : 1;
}
