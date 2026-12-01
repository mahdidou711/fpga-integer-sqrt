/*
 * isqrt.h: non-restoring integer square root algorithm.
 *
 * Translation for an unsigned integer A over 32 bits, i.e. n = 16:
 *   - D is not signed 32 bits; D / 2^(2n-2) = D / 2^30 = D >> 30;
 *   - R and Z are signed 32 bits; R * 4 is written as a multiplication
 *     (no offset to the left of a negative value);
 *   - D = D * 4 is an unsigned product (defined exceedance, modulo 2^32).
 * At each iteration |R| <= 2^18 and Z < 2^16, so signed arithmetic does not overflow.
 *
 * The body is a function always inlined: the uncalled version inserts it
 * directly in the loop, and call_isqrt (uninlined, in hand.c)
 * the encapsule for the version with call. The host test validates the same body.
 */
#ifndef ISQRT_H
#define ISQRT_H

#include <stdint.h>

#define ISQRT_ITERATIONS 16

static inline __attribute__((always_inline)) uint32_t isqrt_u32(uint32_t a)
{
    uint32_t d = a;
    int32_t r = 0;
    int32_t z = 0;
    int i;

    for (i = ISQRT_ITERATIONS - 1; i >= 0; i--) {
        /* The term 4Z+1 or 4Z+3 is calculated before being subtracted or
         * added: written in one expression, gcc 4.1.2 rewritten
         * " - (4 * z + 1)" produced by -4, compiled on call __mulsi3
         * on Nios II/e (without multifolder) and in instruction mul elsewhere. */
        int32_t terme;

        if (r >= 0) {
            terme = 4 * z + 1;
            r = r * 4 + (int32_t)(d >> 30) - terme;
        } else {
            terme = 4 * z + 3;
            r = r * 4 + (int32_t)(d >> 30) + terme;
        }
        if (r >= 0) {
            z = 2 * z + 1;
        } else {
            z = 2 * z;
        }
        d = d * 4U;
    }
    return (uint32_t)z;
}

#endif /* ISQRT_H */
