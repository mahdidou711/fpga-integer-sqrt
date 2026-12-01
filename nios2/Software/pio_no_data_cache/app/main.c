#include <stdint.h>
#include "system.h"
#include "altera_avalon_pio_regs.h"

int main(void)
{
    uint32_t previous_button;

    // Display a startup pattern to confirm the CPU is running.
    IOWR_ALTERA_AVALON_PIO_DATA(PIO_LEDR_BASE, 0x155U);

    // KEY(1) is active low.
    previous_button = IORD_ALTERA_AVALON_PIO_DATA(PIO_NEW_DATA_BASE) & 1U;

    while (1) {
        uint32_t button =
            IORD_ALTERA_AVALON_PIO_DATA(PIO_NEW_DATA_BASE) & 1U;

        // Detect a falling edge on KEY(1).
        if (previous_button == 1U && button == 0U) {
            uint32_t value =
                IORD_ALTERA_AVALON_PIO_DATA(PIO_SW_BASE) & 0x3FFU;

            IOWR_ALTERA_AVALON_PIO_DATA(PIO_LEDR_BASE, value);
        }

        previous_button = button;
    }
}
