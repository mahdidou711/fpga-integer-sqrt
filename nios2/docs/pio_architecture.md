# DE1 parallel I/O system

The two PIO designs use a Nios II/f CPU, a 50 MHz system clock, and a phase-shifted SDRAM clock. Both use a 512-byte instruction cache. The data cache is 512 bytes in `pio` and disabled in `pio_no_data_cache`.

| Address | Peripheral or memory |
|---|---|
| `0x00000000` | 512 KiB external SRAM, reset vector at `0x00000000` and exception vector at `0x00000020` |
| `0x00080000` | JTAG UART, IRQ 16 |
| `0x00080008` | System ID |
| `0x00080010` | Ten switch inputs |
| `0x00080020` | Ten red LED outputs |
| `0x00080030` | Active-low data-ready button, KEY(1) |
| `0x00808000` | 16 KiB on-chip RAM |
| `0x01800000` | 8 MiB SDRAM |

KEY(0) drives the active-low system reset. The application polls KEY(1) and copies the switches to the red LEDs on a falling edge. Inspect `nios_system.qsys` and the top-level VHDL for the implementation. The Qsys parser and TimeQuest checks reside in [scripts](../scripts/).
