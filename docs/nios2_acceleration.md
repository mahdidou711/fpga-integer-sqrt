# Nios II integer square root: software baseline and hardware acceleration

This report follows one workload, `floor(sqrt(x))` on 32-bit operands, from a software loop on a Nios II soft processor to three hardware accelerators built around the same VHDL core. All systems target the Terasic DE1 (Cyclone II `EP2C20F484C7`) at 50 MHz and were built with Quartus II 13.0 SP1, Qsys and Nios II EDS 13.0 SP1.

| Stage | Topic | Quartus project(s) under [`nios2/Quartus/`](../nios2/Quartus/) | Recorded results under [`nios2/results/`](../nios2/results/) |
|---|---|---|---|
| 1 | Parallel I/O, with and without data cache | `pio`, `pio_no_data_cache` | `pio/` |
| 2 | Software square root, 5 processors × 3 memories | `nios2e`, `nios2s_icache_512`, `nios2s_icache_2k`, `nios2f_caches_512`, `nios2f_caches_2k` | `software_sqrt/` |
| 3 | Coprocessor behind four PIO ports | `coprocessor_pio` | `coprocessor_pio/` |
| 4 | Multi-cycle custom instruction | `custom_instruction` | `custom_instruction/` |
| 5 | Avalon-MM slave peripheral | `avalon_mm` | `avalon_mm/` |

## Summary

Nios II/f with 2 KiB instruction and data caches, data in external SRAM, 20,000 roots, loop without function call:

| Implementation | Logic elements | Fmax (MHz) | Cycles per root | µs per root | Speed-up |
|---|---:|---:|---:|---:|---:|
| Software | 4,845 | 67.16 | 368.96 | 7.38 | ×1 |
| PIO coprocessor | 5,155 | 68.70 | 58.11 | 1.16 | ×6.35 |
| Avalon-MM slave | 5,011 | 72.13 | 50.10 | 1.00 | ×7.36 |
| Custom instruction | 5,007 | 71.23 | 32.10 | 0.64 | ×11.49 |

The three accelerators instantiate the same structural V2 core, [`sqrt_struct_c1_v2`](architecture.md#3-non-restoring-structural-cores) with `n = 16`. The differences come from the connection to the processor and the software protocol it imposes. Fmax is the slow-model static timing figure of the whole system; every system ran at 50 MHz.

## Common platform

```text
                          Terasic DE1, Cyclone II EP2C20F484C7
  CLOCK_50 ──> PLL (altera_up_clocks) ──> sys_clk 50 MHz ──> processor, interconnect, peripherals
                                    └───> phase-shifted SDRAM clock

  +-----------+   instruction_master / data_master      +--> on-chip RAM, 16 KiB
  | Nios II   |<==== Avalon-MM interconnect ===========>+--> external SRAM, 512 KiB (reset, exceptions)
  | CPU       |                                         +--> SDRAM, 8 MiB
  +-----------+                                         +--> JTAG UART, System ID
                                                        +--> PIO: switches, red LEDs, KEY(1)
                                                        +--> timer_0 (stages 2 to 5)
```

The SRAM and clock components come from the Altera University Program IP, which is installed separately (see [third-party dependencies](../THIRD_PARTY.md)). Base addresses are assigned per system; read them from each `nios_system.qsys`.

## 1. Parallel I/O and the data cache

The first system copies the ten switches `SW` to the red LEDs `LEDR` through three PIO peripherals: a 10-bit input, a 10-bit output and a 1-bit "new data" input wired to `KEY(1)` (active low). Both variants use a Nios II/f with a 512-byte instruction cache; the data cache is 512 bytes in `pio` and absent in `pio_no_data_cache`.

The application writes the pattern `0x155` to the LEDs, then polls `KEY(1)` and copies the switches on each falling edge, without interrupt or debounce:

```c
while (1) {
    uint32_t button = IORD_ALTERA_AVALON_PIO_DATA(PIO_NEW_DATA_BASE) & 1U;
    if (previous_button == 1U && button == 0U) {
        uint32_t value = IORD_ALTERA_AVALON_PIO_DATA(PIO_SW_BASE) & 0x3FFU;
        IOWR_ALTERA_AVALON_PIO_DATA(PIO_LEDR_BASE, value);
    }
    previous_button = button;
}
```

### Cache bypass

Peripheral registers must be accessed without the data cache. The `IORD` and `IOWR` macros emit `ldwio` and `stwio`, which bypass it. A plain pointer access (`ldw`, `stw`), even through a `volatile` pointer, goes through the cache: with a cache present, a read can return an old switch value and a write may not reach the LEDs immediately. This is a property of the architecture; it was not provoked in a test.

With the macros, the board tests of 2 November 2026 showed the same behaviour on both systems: pattern `0x155` at start, switches copied to the LEDs on `KEY(1)`, and the initial pattern again after a `KEY(0)` reset. The difference is in the hardware:

| Fitter and TimeQuest result | With data cache | Without data cache | Difference |
|---|---:|---:|---:|
| Instruction / data cache (bytes) | 512 / 512 | 512 / 0 | |
| Logic elements | 4,610 | 3,804 | −806 (−17.48 %) |
| Combinational functions | 4,112 | 3,403 | −709 |
| Registers | 3,082 | 2,570 | −512 |
| Memory bits | 151,712 | 147,328 | −4,384 |
| 9-bit multipliers | 4 | 4 | 0 |
| Slow-model Fmax (MHz) | 72.90 | 76.46 | +3.56 |
| Slow-model setup / hold slack (ns) | 5.729 / 0.445 | 5.620 / 0.445 | |

These are the figures of the original build; [`pio/resources.tsv`](../nios2/results/pio/resources.tsv) also lists a rebuild (4,614 and 3,802 logic elements, 72.89 and 79.48 MHz). The "no cache" variant keeps 512 bytes of instruction cache: on the Nios II/f core, removing it also removes the `instruction_master` port, which the SRAM reset vectors and the debug module need. No execution time was measured at this stage.

## 2. Software square root benchmark

### Algorithm

[`isqrt.h`](../nios2/Software/software_sqrt/app/isqrt.h) implements the non-restoring iteration for a 32-bit operand: 16 iterations, signed 32-bit remainder and root. The term `4z + 1` or `4z + 3` is computed in its own statement, because gcc 4.1.2 otherwise rewrites the expression into a multiplication by −4 (a `__mulsi3` call on Nios II/e, a `mul` instruction elsewhere). The same function body is either called through a non-inlined `call_isqrt` or inlined in the measurement loop.

### Method

- `tab[i] = i * i` for 200 entries; 100 trials per window, so 20,000 roots; `res[]` is cleared before every trial and checked afterwards (`res[i] == i`).
- One source file, compiled with `-O2` for 15 configurations. Code, data and stack are placed in the memory under test.
- `timer_0`, 32 bits at 50 MHz, without interrupt. One cycle is 20 ns.
- BSP: no system timer, `timer_0` as timestamp timer, small C library, reduced and lightweight device drivers ([`3_build_software.sh`](../nios2/scripts/3_build_software.sh)).
- Each value is the mean of two passes on the board; the passes differ by less than 0.011 %. The 30 logs report no result error and no timer overflow.

### Timer read cost

Reading the snapshot registers directly was compared with the HAL `alt_timestamp()`:

```c
uint32_t read_timer(void)
{
    uint32_t low, high;
    IOWR_ALTERA_AVALON_TIMER_SNAPL(TIMER_0_BASE, 0);   /* latch the counter */
    low  = IORD_ALTERA_AVALON_TIMER_SNAPL(TIMER_0_BASE);
    high = IORD_ALTERA_AVALON_TIMER_SNAPH(TIMER_0_BASE);
    return ~((high << 16) | (low & 0xFFFFU));          /* down-counter */
}
```

Mean cycles between two consecutive reads (16 pairs), direct read / `alt_timestamp()`; a range means the two passes differ:

| Memory | II/e | II/s, I 512 B | II/s, I 2 KiB | II/f, 512 B | II/f, 2 KiB |
|---|---:|---:|---:|---:|---:|
| On-chip | 123 / 171 | 31 / 45 | 31 / 45 | 30 / 38 | 30 / 38 |
| SRAM | 151 / 215 | 31 / 49 | 31 / 49 | 30 / 38 | 30 / 38 |
| SDRAM | 275 / 428–430 | 32 / 66–67 | 32 / 65–66 | 31 / 40 | 31 / 40 |

The direct read is faster in all 15 configurations and is used for every later measurement.

### Time per root

Cycles per root:

| Memory | Call | II/e | II/s, I 512 B | II/s, I 2 KiB | II/f, 512 B | II/f, 2 KiB |
|---|---|---:|---:|---:|---:|---:|
| On-chip | yes | 2,756.31 | 478.71 | 478.71 | 382.33 | 377.72 |
| On-chip | no | 2,721.34 | 467.72 | 467.72 | 374.49 | 369.87 |
| SRAM | yes | 3,404.11 | 482.71 | 482.71 | 385.10 | **377.05** |
| SRAM | no | 3,359.16 | 471.72 | 471.72 | 377.04 | **368.96** |
| SDRAM | yes | 6,060.52 | 498.54 | 498.54 | 391.52 | 377.76 |
| SDRAM | no | 5,974.50 | 487.79 | 487.78 | 383.69 | 369.88 |

Nanoseconds per root at 50 MHz:

| Memory | Call | II/e | II/s, I 512 B | II/s, I 2 KiB | II/f, 512 B | II/f, 2 KiB |
|---|---|---:|---:|---:|---:|---:|
| On-chip | yes | 55,126.18 | 9,574.22 | 9,574.21 | 7,646.67 | 7,554.43 |
| On-chip | no | 54,426.88 | 9,354.33 | 9,354.32 | 7,489.73 | 7,397.35 |
| SRAM | yes | 68,082.22 | 9,654.26 | 9,654.25 | 7,702.03 | **7,540.90** |
| SRAM | no | 67,183.12 | 9,434.40 | 9,434.37 | 7,540.77 | **7,379.14** |
| SDRAM | yes | 121,210.47 | 9,970.79 | 9,970.78 | 7,830.41 | 7,555.28 |
| SDRAM | no | 119,489.98 | 9,755.71 | 9,755.68 | 7,673.87 | 7,397.58 |

The times include clearing the result array, which was also measured alone and is not subtracted (4.05 cycles per root in the best configuration; see `clear_only_cycles_per_root` in [`summary.tsv`](../nios2/results/software_sqrt/summary.tsv)).

### Resources

One FPGA image serves the three memories of a processor, so resources depend only on the processor. The Nios II IP cannot place the whole data cache in registers: on the II/f systems only the data cache victim buffer is register-based, and the cache itself stays in M4K blocks.

| Fitter and TimeQuest result | II/e | II/s, I 512 B | II/s, I 2 KiB | II/f, 512 B | II/f, 2 KiB |
|---|---:|---:|---:|---:|---:|
| Logic elements | 2,965 | 3,797 | 3,792 | 4,831 | 4,845 |
| Registers | 1,875 | 2,502 | 2,504 | 3,232 | 3,232 |
| Memory bits | 142,336 | 146,816 | 160,128 | 151,712 | 178,048 |
| M4K blocks (of 52) | 38 | 40 | 43 | 43 | 49 |
| Slow-model Fmax (MHz) | 77.45 | 73.16 | 66.45 | 70.64 | 67.16 |
| Slow-model setup slack (ns) | 7.088 | 6.200 | 4.952 | 5.843 | 5.110 |

### Analysis

- **Nios II/e** has no cache and follows the memory: relative to on-chip RAM (with call), SRAM costs ×1.23 and SDRAM ×2.20.
- **Nios II/s** is 5.8 times faster than II/e on-chip. Growing its instruction cache from 512 bytes to 2 KiB changes almost nothing, which is consistent with a small measured loop.
- **Nios II/f** takes about 20 % less time than II/s on-chip. With 512-byte caches, SDRAM costs 2.4 % more than on-chip RAM; with 2 KiB caches the three memories are within 0.2 % of each other. The two arrays occupy 1,600 bytes and fit in the data cache.
- **Function call:** the call version costs 35 to 86 more cycles per root on II/e, about 11 on II/s and about 8 on II/f. The difference includes how the compiler builds each loop; it is not the cost of the call instruction alone.

No cache-miss counter was read, so the cache explanations are consistent with the figures rather than demonstrated. The II/f gain over II/s cannot be attributed to the data cache alone, because the two cores also differ internally. The small advantage of SRAM over on-chip RAM with 2 KiB caches is not explained.

The best configuration is **Nios II/f with 2 KiB caches and data in SRAM**: 368.96 cycles per root (7.38 µs) without call. On-chip RAM is within one cycle. This system is also the largest, and it is the base of the three accelerators. A separate manual build of the on-chip variant in Eclipse on 27 November 2026 matched the campaign (377.72 and 369.87 cycles per root); its console was read by hand and not archived.

## Accelerator protocol and validation

Stages 3 to 5 start from the `nios2f_caches_2k` system and use the same measurement protocol: seven 32-bit edge cases first, then 20,000 roots of `tab[i] = i * i` with the result array cleared at each trial, direct `timer_0` reads, and `-O2`. The BSP of these builds had no system timer, `timer_0` as timestamp timer, the small C library and reduced device drivers; unlike the stage 2 benchmark, it did not enable the lightweight driver API or the small JTAG UART driver.

| Operand | 0 | 1 | 15 | 512 | 2³² − 1 | 65535² | 65535² − 1 |
|---|---:|---:|---:|---:|---:|---:|---:|
| Expected root | 0 | 1 | 3 | 22 | 65535 | 65535 | 65534 |

All three systems reported zero edge-case errors and zero errors in the 200 results of the last trial, with and without function call.

The core has the interface `clk`, `reset`, `start`, `A[31:0]`, `result[15:0]`, `done`. `start` is sampled in `WAIT`; 16 iterations follow; `done` rises 16 edges after the accepting edge and lasts while `start` stays high, for at least one cycle. `result` returns to zero when the core leaves `DONE`. Counting the accepting edge, the core needs **17 clock edges** per root. Each accelerator is shaped by this protocol.

## 3. PIO coprocessor

### Architecture

```text
  +-----------+  Avalon-MM   +---------------------+          +-------------------------+
  | Nios II/f |============> | pio_sqrt_a     (32) |-- A ---->|                         |
  | data      |============> | pio_sqrt_start  (1) |-- start->|   sqrt_struct_c1_v2     |
  | master    |<============ | pio_sqrt_result(16) |<- result-|       (n = 16)          |
  |           |<============ | pio_sqrt_done   (1) |<- done --|                         |
  +-----------+              +----------+----------+          +------------+------------+
                                        |  clocks.sys_clk                  |
                                        +----- sys_clk_bridge ---> sys_clk_clk (top level)
```

| PIO | Width | Direction (seen by the CPU) | Address | Role |
|---|---:|---|---|---|
| `pio_sqrt_a` | 32 | output | `0x89020` | operand |
| `pio_sqrt_start` | 1 | output | `0x89030` | start |
| `pio_sqrt_result` | 16 | input | `0x89040` | root |
| `pio_sqrt_done` | 1 | input | `0x89050` | completion; rising-edge capture, IRQ 1 |

The core is instantiated in [`top_nios_system.vhd`](../nios2/Quartus/coprocessor_pio/top_nios_system.vhd), outside the Qsys system; `KEY(0)` resets the processor and, inverted, the coprocessor.

### Clock domain: the hold violation and its fix

An intermediate build clocked the core directly from `CLOCK_50` while the PIOs ran on the PLL output `clocks.sys_clk`. TimeQuest reported a **hold violation of −2.130 ns**. The two clocks have the same frequency but reach their registers through different clock paths; a hold violation means that this skew exceeds the shortest data delay between a launching and a capturing register, and lowering the frequency cannot remove it.

The fix adds an `altera_clock_bridge`, `sys_clk_bridge`, which exports `clocks.sys_clk` from Qsys to the top level as `sys_clk_clk`. Processor, PIOs and core then form one synchronous domain, and the final timing analysis shows no violation. The report of the intermediate build was not kept; the slack is recorded in [`measurements.tsv`](../nios2/results/coprocessor_pio/measurements.tsv).

### Software protocol

```c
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
```

The order of the last two accesses is mandatory: the core clears `result` as soon as it leaves `DONE`, so the result is read before `start` is written back to 0. Every root costs at least five uncached bus accesses.

## 4. Multi-cycle custom instruction

### Architecture

```text
  +------------------------------ Nios II/f ------------------------------+
  | register file ──dataa──┐                          ┌──result──> regs   |
  |        ALU             |   custom instruction     |                   |
  |  start, clk_en ────────┼──>  sqrt_ci_wrapper  ────┼──> done           |
  |                        └──>  sqrt_struct_c1_v2 ───┘                   |
  +-----------------------------------------------------------------------+
```

| Setting | Value |
|---|---|
| Interface | Custom instruction slave (`nios_custom_instruction`) on `custom_instruction_master` |
| Operands | 1 (`dataa`) |
| Clock cycles | 0: variable multi-cycle, terminated by `done` |
| Opcode | 0 |
| Clock and reset | supplied by the interface; single `clocks.sys_clk` domain |

The component is declared by [`sqrt_ci_hw.tcl`](../nios2/Quartus/custom_instruction/sqrt_ci_hw.tcl). The [wrapper](../nios2/Quartus/custom_instruction/sqrt_ci_wrapper.vhd) has no register: it qualifies `start` with `clk_en` and zero-extends the root.

```vhdl
start_i <= start and clk_en;
-- u_sqrt : sqrt_struct_c1_v2, n => 16, A => dataa, start => start_i, done => done
result  <= (31 downto 16 => '0') & res16_s;
```

The instruction stays inside the Qsys system, so the top level is that of the software system.

### Hardware protocol

```text
  edge             E0                                    E16        E17
  start     ___/‾‾‾‾‾\______________________________________________________
  state     WAIT   | COMPUTE: iterations on E1 to E16    |  DONE    | WAIT
  done      _____________________________________________/‾‾‾‾‾‾‾‾‾‾\_______
  result                                                 |  valid   |
```

1. In `WAIT` the `D` register follows the operand, so the edge that accepts `start` loads `dataa`.
2. The 16 iterations run without looking at `start`; the Johnson counter then moves the controller to `DONE`.
3. `done` is a Moore output of that state, and `result` is valid in the same cycle, when the processor takes it.
4. `start` is already low, so the next edge returns to `WAIT`: `done` lasts exactly one cycle.

The core accepts this protocol unchanged. The read-before-release constraint of the PIO version disappears from the software.

```c
res[i] = (uint32_t)ALT_CI_SQRT_CI_0(tab[i]);   /* macro generated in system.h */
```

The macro expands to `__builtin_custom_ini` with opcode 0. In the measured `-O2` binary, it is the single instruction `custom 0,r2,r2,zero` in the loop without call.

## 5. Avalon-MM slave peripheral

### Architecture

```text
  +-----------+              +------------------ sqrt_avalon_wrapper ------------------+
  | Nios II/f |  write @0    | reg_a (32) ─────────────> A      sqrt_struct_c1_v2      |
  | data      |============> | start_pulse (1 cycle) ──> start        (n = 16)         |
  | master    |  read  @0    | res_reg (16) <─────────── result                        |
  |           |<============ | done_reg (1) <─────────── done                          |
  |           |  read  @1    +----------------------------------------------------------+
  +-----------+
```

| Setting | Value |
|---|---|
| Interface | Avalon-MM slave (`avalon_slave_0`) on `nios2_qsys_0.data_master` |
| Clock | `clocks.sys_clk`, single domain |
| Reset | `clocks.sys_clk_reset` and `jtag_debug_module_reset` |
| Address span | two 32-bit words, base `0x89050` |
| Timing | `readLatency = 0`, no declared read or write wait state |

| Word | Access | Register | Effect or content |
|---:|---|---|---|
| 0 | write | `reg_a` | loads the operand, clears `done_reg`, emits a one-cycle `start` |
| 0 | read | `res_reg` | root in bits 15 to 0, zero-extended |
| 1 | read | `done_reg` | bit 0: computation finished |
| 1 | write | | ignored |

The component is declared by [`sqrt_avalon_hw.tcl`](../nios2/Quartus/avalon_mm/sqrt_avalon_hw.tcl). Readback is combinational and has no side effect, so the `read` signal of the [wrapper](../nios2/Quartus/avalon_mm/sqrt_avalon_wrapper.vhd) is unused.

### Hardware protocol

Derived from the VHDL, counting the edge that accepts the write:

| Edge | Wrapper and core |
|---:|---|
| 1 | `reg_a` takes the operand; `start_pulse` = 1; `done_reg` = 0 |
| 2 | the controller loads `D` from `reg_a` and enters `COMPUTE`; `start_pulse` falls |
| 3 to 18 | 16 iterations; the controller reaches `DONE` |
| 19 | `res_reg` takes the root and `done_reg` = 1; the core returns to `WAIT` |

The root stays readable after the core is idle again, so neither the read-before-release order nor the `start = 0` write remains. Registering the start pulse and capturing the result add two edges to the 17 of the bare core.

```c
IOWR(SQRT_AVALON_0_BASE, 0, a);                      /* operand: starts the core */
while ((IORD(SQRT_AVALON_0_BASE, 1) & 1U) == 0U) {   /* poll done_reg */
}
r = IORD(SQRT_AVALON_0_BASE, 0) & 0xFFFFU;           /* read the root */
```

Every root costs at least three uncached bus accesses.

## Measured results

Windows of 20,000 roots, in cycles, clearing included. The ratio compares the same memory and call variant.

| Implementation | Memory | Call | Window (cycles) | Cycles per root | µs per root | vs software |
|---|---|---|---:|---:|---:|---:|
| PIO coprocessor | SRAM | yes | 1,382,005 | 69.10 | 1.38 | ×5.46 |
| PIO coprocessor | SRAM | no | 1,162,219 | 58.11 | 1.16 | ×6.35 |
| PIO coprocessor | On-chip | yes | 1,381,979 | 69.10 | 1.38 | ×5.47 |
| PIO coprocessor | On-chip | no | 1,162,397 | 58.12 | 1.16 | ×6.36 |
| Avalon-MM slave | SRAM | yes | 1,181,987 | 59.10 | 1.18 | ×6.38 |
| Avalon-MM slave | SRAM | no | 1,002,080 | 50.10 | 1.00 | ×7.36 |
| Avalon-MM slave | On-chip | yes | 1,181,960 | 59.10 | 1.18 | ×6.39 |
| Avalon-MM slave | On-chip | no | 1,002,070 | 50.10 | 1.00 | ×7.38 |
| Custom instruction | SRAM | yes | 681,973 | 34.10 | 0.68 | ×11.06 |
| Custom instruction | SRAM | no | 641,961 | 32.10 | 0.64 | ×11.49 |
| Custom instruction | On-chip | yes | 681,967 | 34.10 | 0.68 | ×11.08 |
| Custom instruction | On-chip | no | 641,958 | 32.10 | 0.64 | ×11.52 |

Clearing the array alone took 81,925 cycles in SRAM and 81,661 on-chip with the PIO and Avalon systems (4.10 and 4.08 per root), and 81,918 and 81,659 with the custom instruction. SRAM and on-chip windows differ by less than 0.02 %. This is consistent with 2 KiB caches holding the loop and the 1,600 bytes of data, while peripheral accesses do not depend on the tested memory; no cache-miss counter was read. SDRAM was not measured with the accelerators.

### Cycle breakdown

Data in SRAM, loop without call:

| Per root | PIO | Avalon-MM | Custom instruction |
|---|---:|---:|---:|
| Total measured | 58.11 | 50.10 | 32.10 |
| Clearing the result entry (measured alone) | 4.10 | 4.10 | 4.10 |
| Net of clearing | 54.01 | 46.01 | 28.00 |
| Hardware edges of the protocol (from the VHDL) | 17 | 19 | 17 |
| Remainder, not decomposed | ≈ 37 | ≈ 27 | ≈ 11 |
| Minimum uncached bus accesses | 5 | 3 | 0 |
| Cost of the function call | 10.99 | 9.00 | 2.00 |

The remainder covers operand loading, result storing, loop control, cache effects and, for the two bus-attached versions, the peripheral accesses and polling. Polling overlaps the computation, so "hardware edges + remainder" gives orders of magnitude, not two independent durations. The number of polling turns was not measured.

The gap of about 8 net cycles between the PIO and Avalon-MM versions is consistent with the removal of two bus accesses, but the measurement cannot attribute it to them alone.

The disassembly of the measured binaries explains part of the call cost. For the custom instruction, the call version has two more instructions (`call`, `ret`). For the Avalon peripheral, at equal polling turns, it has eight more: `call`, `ret` and three address constructions (`movhi`, `addi`) that the inline loop keeps in registers.

### Area and timing

| Fitter and TimeQuest result | Software | PIO | Avalon-MM | Custom instr. |
|---|---:|---:|---:|---:|
| Logic elements | 4,845 | 5,155 | 5,011 | 5,007 |
| against software | | +310 (+6.4 %) | +166 (+3.4 %) | +162 (+3.3 %) |
| Combinational functions | 4,332 | 4,590 | 4,450 | 4,442 |
| Dedicated logic registers | 3,164 | 3,392 | 3,315 | 3,290 |
| Total registers | 3,232 | 3,460 | 3,383 | 3,358 |
| Memory bits | 178,048 | 178,048 | 178,048 | 178,048 |
| 9-bit multipliers | 4 | 4 | 4 | 4 |
| Slow-model Fmax (MHz) | 67.16 | 68.70 | 72.13 | 71.23 |
| Setup slack, slow / fast (ns) | 5.110 / 8.524 | 5.445 / 8.453 | 5.987 / 8.440 | 4.547 / 7.851 |
| Hold slack, slow / fast (ns) | 0.445 / 0.215 | 0.445 / 0.215 | 0.445 / 0.215 | 0.445 / 0.215 |

All three accelerator builds have zero total negative slack. In the custom instruction and Avalon systems, the smallest setup slack (4.547 and 5.987 ns) belongs to a half-cycle path (10 ns relationship) in the Nios II shifter; the worst full-period paths keep 5.961 and 6.136 ns, which give the reported 71.23 and 72.13 MHz. Timing differences between these separate compilations are not attributed to the accelerators.

## Trade-offs

| Criterion | PIO coprocessor | Avalon-MM slave | Custom instruction |
|---|---|---|---|
| Added logic elements | 310 | 166 | 162 |
| Cycles per root (SRAM, no call) | 58.11 | 50.10 | 32.10 |
| Where the core sits | outside Qsys, top level | Qsys component on the data bus | inside the processor datapath |
| Operand and result path | four peripherals | two words | processor registers, one instruction |
| Software sequence | 5 accesses, ordered release | 3 accesses | 1 instruction |
| Processor during computation | free to do other work between accesses | free between write and read | stalled until `done` |
| Reuse | any Qsys system, plus top-level wiring | any Avalon-MM master in principle | tied to the Nios II custom instruction interface |
| Pitfall handled | clock domain of the top-level logic | registers outlive the core's result | `start` is a one-cycle pulse |

- **The connection makes the difference.** With one identical core, the time without call goes from 58.11 to 50.10 and then 32.10 cycles.
- **Custom instruction for latency.** It is the fastest, for four logic elements less than the Avalon peripheral, which is 1.56 times slower.
- **Avalon-MM over PIO.** A dedicated two-word interface that starts on the operand write saves 144 logic elements and runs 1.16 times faster than four PIOs. It is the choice when the accelerator must remain a bus peripheral.
- Using the processor between write and read, or driving the peripheral from another master, was not tried.

## Limitations

- Board timings of stages 3 to 5 come from one reading per configuration; the console was not logged. Software references are means of two passes.
- The seven edge cases and the squares of 0 to 199 are not exhaustive, and neither wrapper has a committed simulation testbench.
- Avalon peripheral: a write during a computation is not protected. The core ignores the new pulse, and the end of the old computation sets `done_reg` with the old root. The application always waits before writing the next operand.
- Custom instruction: `clk_en` gates `start` only; the core is not frozen when `clk_en` falls. The generated processor code is encrypted, so the behaviour of `clk_en` during the instruction was not checked by reading it. The executed tests showed no hang and no error.
- PIO coprocessor: the interrupt configured on `pio_sqrt_done` is unused (polling only), and the `KEY(0)` reset is not resynchronised to the system clock.
- Timing constraints cover the clocks only. External ports are unconstrained (43 or 44 inputs and 86 outputs), so the pin interfaces are not validated by timing analysis.
- The core validation campaigns cover `n = 32` and `n = 8`. The `n = 16` configuration used by the three accelerators is covered here only by the board checks described above.
- Qsys generation reports `rst_controller` (`reset_req`) warnings, and compilation of the software systems reported 75 warnings in generated files; no effect on the results was observed.

## Reproduce

See the [Nios II setup](../nios2/README.md) for tools, licence, external IP and the two external VHDL primitives needed by the accelerators. Table provenance is described in [`nios2/results`](../nios2/results/README.md).

A rebuild of the three accelerator systems from this repository on 28 November 2026, with scripts 1 and 2 and the 32-bit Quartus II tools, compiled without error and met timing. Registers and memory bits matched the recorded builds; placement-dependent figures differ. The tables above keep the values of the measured builds.

| Rebuild (recorded value) | PIO | Avalon-MM | Custom instr. |
|---|---:|---:|---:|
| Logic elements | 5,157 (5,155) | 5,024 (5,011) | 5,000 (5,007) |
| Slow-model Fmax (MHz) | 69.15 (68.70) | 70.61 (72.13) | 66.76 (71.23) |

This rebuild was not programmed on a board.
