/*
 * Integer square root on a PIO coprocessor: sqrt_struct_c1_v2 (n = 16) wired to
 * the Nios II/f through four parallel I/O ports.
 *
 * Measurement protocol, shared with the software benchmark:
 *   - tab[200] holds i * i (0..199),
 *   - 100 trials over the 200 entries = 20,000 roots,
 *   - res[] is cleared before every trial,
 *   - timer_0 (50 MHz) is read directly through its snapshot registers,
 *   - res[i] == i is checked after each window, plus 7 32-bit edge cases.
 *
 * The program polls the done bit. The core clears result when it returns to
 * WAIT, so result must be read before start is written back to 0.
 */

#include <stdint.h>
#include "system.h"
#include "sys/alt_stdio.h"
#include "altera_avalon_pio_regs.h"
#include "altera_avalon_timer_regs.h"

#define CASE_COUNT  200U
#define TRIAL_COUNT 100U
#define ROOT_COUNT  (CASE_COUNT * TRIAL_COUNT)

static uint32_t tab[CASE_COUNT];
static uint32_t res[CASE_COUNT];

static void start_timer(void)
{
    IOWR_ALTERA_AVALON_TIMER_CONTROL(TIMER_0_BASE,
        ALTERA_AVALON_TIMER_CONTROL_STOP_MSK);
    IOWR_ALTERA_AVALON_TIMER_PERIODL(TIMER_0_BASE, 0xFFFFU);
    IOWR_ALTERA_AVALON_TIMER_PERIODH(TIMER_0_BASE, 0xFFFFU);
    IOWR_ALTERA_AVALON_TIMER_STATUS(TIMER_0_BASE, 0U);
    IOWR_ALTERA_AVALON_TIMER_CONTROL(TIMER_0_BASE,
        ALTERA_AVALON_TIMER_CONTROL_CONT_MSK |
        ALTERA_AVALON_TIMER_CONTROL_START_MSK);
}

static inline uint32_t read_timer(void)
{
    uint32_t low, high;
    IOWR_ALTERA_AVALON_TIMER_SNAPL(TIMER_0_BASE, 0U);
    low  = IORD_ALTERA_AVALON_TIMER_SNAPL(TIMER_0_BASE);
    high = IORD_ALTERA_AVALON_TIMER_SNAPH(TIMER_0_BASE);
    return ~((high << 16) | (low & 0xFFFFU));
}

static uint32_t __attribute__((noinline)) sqrt_pio_call(uint32_t a)
{
    uint32_t r;
    IOWR_ALTERA_AVALON_PIO_DATA(PIO_SQRT_A_BASE, a);
    IOWR_ALTERA_AVALON_PIO_DATA(PIO_SQRT_START_BASE, 1U);
    while ((IORD_ALTERA_AVALON_PIO_DATA(PIO_SQRT_DONE_BASE) & 1U) == 0U) {
    }
    r = IORD_ALTERA_AVALON_PIO_DATA(PIO_SQRT_RESULT_BASE) & 0xFFFFU;
    IOWR_ALTERA_AVALON_PIO_DATA(PIO_SQRT_START_BASE, 0U);
    return r;
}

static void clear_results(void)
{
    uint32_t i;
    for (i = 0U; i < CASE_COUNT; i++) {
        res[i] = 0U;
    }
}

static uint32_t verify_results(void)
{
    uint32_t i, errors = 0U;
    for (i = 0U; i < CASE_COUNT; i++) {
        if (res[i] != i) {
            errors++;
        }
    }
    return errors;
}

static void print_hex(const char *key, uint32_t value)
{
    alt_printf("%s=%x\n", key, value);
}

static void print_u32(const char *key, uint32_t value)
{
    char buf[12];
    int pos = 11;
    buf[pos] = '\0';
    if (value == 0U) {
        buf[--pos] = '0';
    } else {
        while (value > 0U) {
            buf[--pos] = (char)('0' + (value % 10U));
            value /= 10U;
        }
    }
    alt_putstr(key);
    alt_putstr("=");
    alt_putstr(&buf[pos]);
    alt_putstr("\n");
}

int main(void)
{
    uint32_t i, trial, t0, t1;
    uint32_t with_call_cycles, without_call_cycles, clear_only_cycles;
    uint32_t with_call_errors, without_call_errors, edge_case_errors = 0U;

    /* Put the coprocessor in its idle state. */
    IOWR_ALTERA_AVALON_PIO_DATA(PIO_SQRT_START_BASE, 0U);

    for (i = 0U; i < CASE_COUNT; i++) {
        tab[i] = i * i;
    }

    /* 32-bit to 16-bit edge cases. */
    if (sqrt_pio_call(0U) != 0U) edge_case_errors++;
    if (sqrt_pio_call(1U) != 1U) edge_case_errors++;
    if (sqrt_pio_call(15U) != 3U) edge_case_errors++;
    if (sqrt_pio_call(512U) != 22U) edge_case_errors++;
    if (sqrt_pio_call(0xFFFFFFFFU) != 65535U) edge_case_errors++;
    if (sqrt_pio_call(4294836225U) != 65535U) edge_case_errors++; /* 65535^2 */
    if (sqrt_pio_call(4294836224U) != 65534U) edge_case_errors++; /* 65535^2 - 1 */

    start_timer();

    /* 1) Clearing the result array alone (100 times). */
    t0 = read_timer();
    for (trial = 0U; trial < TRIAL_COUNT; trial++) {
        clear_results();
    }
    t1 = read_timer();
    clear_only_cycles = t1 - t0;

    /* 2) Polling, with a function call per root. */
    t0 = read_timer();
    for (trial = 0U; trial < TRIAL_COUNT; trial++) {
        clear_results();
        for (i = 0U; i < CASE_COUNT; i++) {
            res[i] = sqrt_pio_call(tab[i]);
        }
    }
    t1 = read_timer();
    with_call_cycles = t1 - t0;
    with_call_errors = verify_results();

    /* 3) Polling inlined in the loop, without a function call. */
    t0 = read_timer();
    for (trial = 0U; trial < TRIAL_COUNT; trial++) {
        clear_results();
        for (i = 0U; i < CASE_COUNT; i++) {
            IOWR_ALTERA_AVALON_PIO_DATA(PIO_SQRT_A_BASE, tab[i]);
            IOWR_ALTERA_AVALON_PIO_DATA(PIO_SQRT_START_BASE, 1U);
            while ((IORD_ALTERA_AVALON_PIO_DATA(PIO_SQRT_DONE_BASE) & 1U) == 0U) {
            }
            res[i] = IORD_ALTERA_AVALON_PIO_DATA(PIO_SQRT_RESULT_BASE) & 0xFFFFU;
            IOWR_ALTERA_AVALON_PIO_DATA(PIO_SQRT_START_BASE, 0U);
        }
    }
    t1 = read_timer();
    without_call_cycles = t1 - t0;
    without_call_errors = verify_results();

    alt_putstr("MEASUREMENT_BEGIN\n");
    print_hex("table_address", (uint32_t)(uintptr_t)tab);
    print_u32("root_count", ROOT_COUNT);
    print_u32("edge_case_errors", edge_case_errors);
    print_u32("clear_only_cycles", clear_only_cycles);
    print_u32("with_call_cycles", with_call_cycles);
    print_u32("with_call_errors", with_call_errors);
    print_u32("without_call_cycles", without_call_cycles);
    print_u32("without_call_errors", without_call_errors);
    alt_putstr("MEASUREMENT_END\n");

    return 0;
}
