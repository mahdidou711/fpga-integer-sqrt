# Nios II systems for Terasic DE1

Ten Quartus II projects target the Cyclone II `EP2C20F484C7`: parallel I/O with and without a data cache, a software square-root benchmark on five processor configurations, and three hardware accelerators for the same operation. The [acceleration report](../docs/nios2_acceleration.md) describes the architectures and the results.

## Configurations

| `Quartus/` directory | Processor (I / D cache) | Accelerator | Application | Logic elements | Slow-model Fmax (MHz) |
|---|---|---|---|---:|---:|
| `pio` | II/f (512 B / 512 B) | none | `Software/pio` | 4,610 | 72.90 |
| `pio_no_data_cache` | II/f (512 B / none) | none | `Software/pio_no_data_cache` | 3,804 | 76.46 |
| `nios2e` | II/e (none) | none | `Software/software_sqrt` | 2,965 | 77.45 |
| `nios2s_icache_512` | II/s (512 B / none) | none | `Software/software_sqrt` | 3,797 | 73.16 |
| `nios2s_icache_2k` | II/s (2 KiB / none) | none | `Software/software_sqrt` | 3,792 | 66.45 |
| `nios2f_caches_512` | II/f (512 B / 512 B) | none | `Software/software_sqrt` | 4,831 | 70.64 |
| `nios2f_caches_2k` | II/f (2 KiB / 2 KiB) | none | `Software/software_sqrt` | 4,845 | 67.16 |
| `coprocessor_pio` | II/f (2 KiB / 2 KiB) | core behind four PIOs | `Software/coprocessor_pio` | 5,155 | 68.70 |
| `custom_instruction` | II/f (2 KiB / 2 KiB) | multi-cycle custom instruction | `Software/custom_instruction` | 5,007 | 71.23 |
| `avalon_mm` | II/f (2 KiB / 2 KiB) | Avalon-MM slave | `Software/avalon_mm` | 5,011 | 72.13 |

Best recorded cycles per root with data in SRAM, loop without call: software 368.96 (`nios2f_caches_2k`), PIO coprocessor 58.11, Avalon-MM slave 50.10, custom instruction 32.10.

## Layout

| Directory | Purpose |
|---|---|
| `Quartus/` | Qsys systems, Quartus project files, timing constraints, board wrappers and accelerator components |
| `Software/` | PIO applications, the square-root benchmark with its native exhaustive test, and the accelerator applications |
| `scripts/` | Qsys generation, FPGA build, Nios II build, programming and measurement |
| `results/` | [Recorded tables and summaries](results/README.md); other local output there is ignored by Git |

## Requirements

Use Quartus II Web Edition 13.0 SP1, Qsys, Nios II EDS, a supported licence, the required 32-bit runtime libraries, and the [external IP](../THIRD_PARTY.md). The accelerator projects also need the two [external VHDL primitives](../THIRD_PARTY.md) in `../rtl/nonrestoring64/structural/primitives/`. Set `ALTERA_ROOT` to the installation root when auto-detection does not find it.

## Build and measure

From this directory:

```sh
./scripts/1_generate_qsys.sh benchmark
./scripts/2_compile_quartus.sh benchmark
./scripts/3_build_software.sh benchmark
```

Use `all` instead of `benchmark` for the two PIO designs, or `accelerators` for the three accelerator systems (steps 1 and 2 only), or select a single configuration by its directory name under `Quartus/`. Build the designated configuration before programming. For a connected Terasic DE1 with JTAG available (PIO and benchmark configurations):

```sh
./scripts/4_program_jtag.sh --confirm-jtag pio
./scripts/5_measure_benchmark.sh --confirm-jtag
```

The benchmark compares on-chip RAM, SRAM and SDRAM placement, with and without a function call. Its measurement script writes local TSV summaries under `results/benchmark/`. The native test under `Software/software_sqrt/host_test/` validates the C arithmetic exhaustively across the 32-bit input range and checks the 200 perfect-square inputs. Run it from the repository root with `make test`.

## Accelerator applications

The scripts do not build or download the accelerator software; the recorded measurements used the Nios II Software Build Tools for Eclipse.

1. Generate the system and compile the FPGA design (`1_generate_qsys.sh`, `2_compile_quartus.sh`), then program the `.sof` with the Quartus programmer.
2. In Eclipse, create an application and BSP from a blank template on the generated `Quartus/<configuration>/nios_system.sopcinfo`, and add `Software/<configuration>/app/main.c`.
3. In the BSP, set the system timer to `none` (the application drives `timer_0` directly), the timestamp timer to `timer_0`, enable the small C library and reduced device drivers (leave the lightweight driver API and the small JTAG UART driver disabled; disable exit, clean exit and C++), and compile BSP and application with `-O2`.
4. Map all linker sections to `sram_0` or `onchip_memory2_0`, depending on the placement to measure.
5. Download the program and read the `MEASUREMENT_BEGIN` to `MEASUREMENT_END` block from the JTAG UART terminal.

See [PIO architecture](docs/pio_architecture.md) for the peripheral and memory mapping of the first two systems. Device, licence and board dependencies apply to the embedded build. The timing reports constrain the clock; pin delays require separate analysis.
