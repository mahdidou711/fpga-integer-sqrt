/*
 * Benchmark integer square root on five Nios II cores and three memory placements.
 * Each run times function calls, inline calls, and output clears in separate
 * windows. It validates the input and result arrays outside the timing windows.
 * Timer rollover flags, clock rates and measurement counts are logged with the
 * results. The benchmark uses a polled JTAG UART and disables timer interrupts.
 */
#include <stdint.h>

#include "system.h"
#include "sys/alt_stdio.h"
#include "sys/alt_timestamp.h"
#include "altera_avalon_timer_regs.h"

#include "isqrt.h"

#define CASE_COUNT    200
#define TRIAL_COUNT   100
#define READ_COUNT 16

/* Compilation barrier: prohibited from eliminating resets and
 * merge or move the tests through this point. */
#define COMPILER_BARRIER() __asm__ __volatile__("" : : : "memory")

uint32_t tab[CASE_COUNT];
uint32_t res[CASE_COUNT];

/* 1 : direct reading retained; 0 : alt_timestamp() retained. */
static int direct_read = 1;

/* ------------------------------------------------------------------------- */
/* Reading the timer                                                   */
/* ------------------------------------------------------------------------- */

/*
 * Reading timer_0 counter directly: a writing in SNAPL captures the
 * counter, then SNAPL (16 bits low weight) and SNAPH (16 bits weight)
 * The meter count from 0xFFFFFFFF: the complement
 * gives the number of cycles that have passed since alt_timestamp_start(), as
 * alt_timestamp().
 */
__attribute__((noinline)) uint32_t read_timer(void)
{
    uint32_t bas;
    uint32_t haut;

    IOWR_ALTERA_AVALON_TIMER_SNAPL(TIMER_0_BASE, 0);
    bas = IORD_ALTERA_AVALON_TIMER_SNAPL(TIMER_0_BASE);
    haut = IORD_ALTERA_AVALON_TIMER_SNAPH(TIMER_0_BASE);
    return ~((haut << 16) | (bas & 0xFFFFU));
}

static inline __attribute__((always_inline)) uint32_t timestamp(void)
{
    return direct_read ? read_timer() : (uint32_t)alt_timestamp();
}

/* Restart timer_0 from 0xFFFFFFFF and erase the TO flag. */
static void start_timer(void)
{
    alt_timestamp_start();
    IOWR_ALTERA_AVALON_TIMER_STATUS(TIMER_0_BASE, 0);
}

static uint32_t timeout_flag(void)
{
    return IORD_ALTERA_AVALON_TIMER_STATUS(TIMER_0_BASE) &
           ALTERA_AVALON_TIMER_STATUS_TO_MSK;
}

/* ------------------------------------------------------------------------- */
/* Square root                                                              */
/* ------------------------------------------------------------------------- */

/* Called version: uninlined function, common body with version
 * No call. */
__attribute__((noinline)) uint32_t call_isqrt(uint32_t a)
{
    return isqrt_u32(a);
}

/* ------------------------------------------------------------------------- */
/* Measurement windows (100 tests including zeroing)                    */
/* ------------------------------------------------------------------------- */

static __attribute__((noinline)) uint32_t measure_with_call(void)
{
    uint32_t start;
    uint32_t end_count;
    int trial;
    int i;

    start = timestamp();
    for (trial = 0; trial < TRIAL_COUNT; trial++) {
        for (i = 0; i < CASE_COUNT; i++) {
            res[i] = 0;
        }
        COMPILER_BARRIER();
        for (i = 0; i < CASE_COUNT; i++) {
            res[i] = call_isqrt(tab[i]);
        }
        COMPILER_BARRIER();
    }
    end_count = timestamp();
    return end_count - start;
}

static __attribute__((noinline)) uint32_t measure_without_call(void)
{
    uint32_t start;
    uint32_t end_count;
    int trial;
    int i;

    start = timestamp();
    for (trial = 0; trial < TRIAL_COUNT; trial++) {
        for (i = 0; i < CASE_COUNT; i++) {
            res[i] = 0;
        }
        COMPILER_BARRIER();
        for (i = 0; i < CASE_COUNT; i++) {
            res[i] = isqrt_u32(tab[i]);
        }
        COMPILER_BARRIER();
    }
    end_count = timestamp();
    return end_count - start;
}

static __attribute__((noinline)) uint32_t measure_clear_only(void)
{
    uint32_t start;
    uint32_t end_count;
    int trial;
    int i;

    start = timestamp();
    for (trial = 0; trial < TRIAL_COUNT; trial++) {
        for (i = 0; i < CASE_COUNT; i++) {
            res[i] = 0;
        }
        COMPILER_BARRIER();
    }
    end_count = timestamp();
    return end_count - start;
}

/* ------------------------------------------------------------------------- */
/* Key display=value without printf                                           */
/* ------------------------------------------------------------------------- */

static void print_string(const char *key, const char *value)
{
    alt_putstr(key);
    alt_putstr("=");
    alt_putstr(value);
    alt_putstr("\n");
}

static void print_u32(const char *key, uint32_t v)
{
    char tampon[11];
    int n = 10;

    tampon[10] = '\0';
    do {
        tampon[--n] = (char)('0' + (v % 10U));
        v /= 10U;
    } while (v != 0U);
    print_string(key, &tampon[n]);
}

static void print_hex(const char *key, uint32_t v)
{
    static const char chiffres[] = "0123456789ABCDEF";
    char tampon[11];
    int k;

    tampon[0] = '0';
    tampon[1] = 'x';
    for (k = 0; k < 8; k++) {
        tampon[2 + k] = chiffres[(v >> (28 - 4 * k)) & 0xFU];
    }
    tampon[10] = '\0';
    print_string(key, tampon);
}

/* ------------------------------------------------------------------------- */
/* Cost of reading: difference between two consecutive readings                */
/* ------------------------------------------------------------------------- */

typedef struct {
    uint32_t min;
    uint32_t max;
    uint32_t sum;
} stats_t;

static void stats_init(stats_t *s)
{
    s->min = 0xFFFFFFFFU;
    s->max = 0U;
    s->sum = 0U;
}

static void stats_add(stats_t *s, uint32_t d)
{
    if (d < s->min) {
        s->min = d;
    }
    if (d > s->max) {
        s->max = d;
    }
    s->sum += d;
}

static void print_stats(const char *prefix, const stats_t *s)
{
    alt_putstr(prefix);
    print_u32("_min", s->min);
    alt_putstr(prefix);
    print_u32("_max", s->max);
    alt_putstr(prefix);
    print_u32("_somme", s->sum);
    alt_putstr(prefix);
    print_u32("_n", READ_COUNT);
    alt_putstr(prefix);
    print_u32("_mean", s->sum / READ_COUNT);
}

/* ------------------------------------------------------------------------- */

static uint32_t verify_results(void)
{
    uint32_t errors = 0;
    int i;

    for (i = 0; i < CASE_COUNT; i++) {
        if (res[i] != (uint32_t)i) {
            errors++;
        }
    }
    return errors;
}

int main(void)
{
    stats_t direct_stats;
    stats_t hal_stats;
    uint32_t t0;
    uint32_t t1;
    uint32_t errors;
    uint32_t cycles;
    int k;
    int i;

    alt_putstr("MEASUREMENT_BEGIN\n");
    print_string("program", "isqrt_benchmark");
    print_string("cpu_impl", ALT_CPU_CPU_IMPLEMENTATION);
    print_u32("cpu_icache", ALT_CPU_ICACHE_SIZE);
    print_u32("cpu_dcache", ALT_CPU_DCACHE_SIZE);
    print_u32("cpu_frequency", ALT_CPU_FREQ);
    print_u32("timer_frequency", TIMER_0_FREQ);
    print_hex("kernel_address", (uint32_t)&call_isqrt);
    print_hex("table_address", (uint32_t)&tab[0]);
    print_hex("stack_address", (uint32_t)&errors);
    print_u32("case_count", CASE_COUNT);
    print_u32("trial_count", TRIAL_COUNT);
    print_u32("root_count", CASE_COUNT * TRIAL_COUNT);

    /* Input table: square of index, checked before any measurement. */
    for (i = 0; i < CASE_COUNT; i++) {
        tab[i] = (uint32_t)i * (uint32_t)i;
    }
    errors = 0;
    for (i = 0; i < CASE_COUNT; i++) {
        if (tab[i] != (uint32_t)i * (uint32_t)i) {
            errors++;
        }
    }
    print_u32("input_table_errors", errors);

    if (alt_timestamp_start() < 0) {
        print_string("error", "timestamp_unavailable");
    }
    print_u32("timestamp_frequency", alt_timestamp_freq());

    /* Cost of the two readings of the timer. */
    stats_init(&direct_stats);
    stats_init(&hal_stats);
    start_timer();
    for (k = 0; k < READ_COUNT; k++) {
        t0 = read_timer();
        t1 = read_timer();
        stats_add(&direct_stats, t1 - t0);
    }
    for (k = 0; k < READ_COUNT; k++) {
        t0 = (uint32_t)alt_timestamp();
        t1 = (uint32_t)alt_timestamp();
        stats_add(&hal_stats, t1 - t0);
    }
    print_u32("read_timeout", timeout_flag());
    print_stats("direct_read", &direct_stats);
    print_stats("hal_read", &hal_stats);
    direct_read = (direct_stats.sum <= hal_stats.sum);
    print_string("read_method", direct_read ? "direct" : "alt_timestamp");

    /* Version with function call. */
    start_timer();
    cycles = measure_with_call();
    print_u32("with_call_timeout", timeout_flag());
    print_u32("with_call_cycles", cycles);
    print_u32("with_call_errors", verify_results());

    /* Version without function call. */
    start_timer();
    cycles = measure_without_call();
    print_u32("without_call_timeout", timeout_flag());
    print_u32("without_call_cycles", cycles);
    print_u32("without_call_errors", verify_results());

    /* Share of resets, measured separately. */
    start_timer();
    cycles = measure_clear_only();
    print_u32("clear_only_timeout", timeout_flag());
    print_u32("clear_only_cycles", cycles);

    alt_putstr("MEASUREMENT_END\n");
    return 0;
}
