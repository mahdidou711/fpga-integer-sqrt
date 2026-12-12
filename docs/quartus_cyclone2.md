# Cyclone II measurements

The comparison used Quartus II 13.0.1 Build 232 SP1 Web Edition (64-bit), device `EP2C20F484C7`, and default seed 1. The behavioral and both structural non-restoring cores used `n = 32`, a 20 ns clock constraint, and automatic placement without pin constraints. The structural cores used the external primitives identified in [THIRD_PARTY.md](../THIRD_PARTY.md).

**Provenance of the figures.** The core-only figures below come from the Quartus campaigns of the archived project of each architecture. Their report summaries are not tracked in this repository; only the DE1 and Nios II summaries are.

| Core | Logic elements | Registers | Slow-model Fmax (MHz) | Setup slack at 20 ns (ns) | 32 / Fmax (ns) |
|---|---:|---:|---:|---:|---:|
| Behavioral | 210 | 137 | 167.03 | 14.013 | 191.6 |
| Structural V1 | 183 | 147 | 156.08 | 13.593 | 205.0 |
| Structural V2 | 152 | 147 | 178.32 | 14.392 | 179.5 |

The last column is derived from the measured Fmax and the logical latency. It is separate from device I/O latency. Input and output paths were unconstrained. Changing placement and tightening the constraint for V2 produced Fmax values between 178.32 and 182.12 MHz across the recorded configurations. Compare the cores using the common 20 ns configuration in the table.

The 23–24 October 2026 replay reproduced these values. The 22 October campaign used different implementations of the external primitives, so its structural resource and timing results describe a different netlist.

## Why V2 is smaller than V1

The Quartus reports list 33 inverted registers in V1 (the 32 remainder bits and one state bit) against a single one in V2 (that state bit). Combinational functions packed without a register fall from 36 to 5, which matches the difference of 31 logic elements. Both variants use 31 logic elements in arithmetic mode, consistent with a single 32-bit carry chain. The asynchronous set of the V1 remainder is emulated with inversions around the flip-flops (NOT-gate push-back); initialising to zero in V2 removes that emulation and probably explains most of the gain, since the negations of `L` and of the sign can be absorbed into LUTs.

V1 is smaller than the behavioral core but slower. V2 saves 31 logic elements (17 %) and gains 22.24 MHz (14 %) over V1. Against the behavioral core it saves 58 logic elements (28 %) and 12.13 ns of computation (6 %), at the cost of 10 registers, mainly the Johnson counter (16 flip-flops against a 5-bit binary counter), partly offset by the shorter remainder.

## Behavioral core revisions

The published behavioral core is the fourth revision. All were compiled with a 20 ns clock constraint.

| Revision | Change | Cycles | Logic elements | Registers | Fmax (MHz) | 32 or 34 cycles / Fmax (ns) |
|---|---|---:|---:|---:|---:|---:|
| 1 | four states, with `INIT` | 34 | 213 | 138 | 152.51 | 222.94 |
| 2 | `INIT` state removed | 32 | 214 | 138 | 149.66 | 213.82 |
| 3 | arithmetic reduced to `n + 2` bits | 32 | 209 | 137 | 163.35 | 195.90 |
| 4 (published) | lighter asynchronous reset | 32 | 210 | 137 | 167.03 | 191.58 |

The full reports of revisions 1 to 3 were not kept. Revision 4 was recompiled identically on 26 November 2026. It keeps register `D`, whose shift avoids a 32-way variable multiplexer in front of the remainder arithmetic, and applies the asynchronous reset only to the state and `done` registers, since the datapath is initialised on every accepted `start`.

## DE1 paired comparison

Both cores were then placed on the Terasic DE1 with all 41 pins assigned, behind the [same harness](architecture.md#5-de1-comparison-harness), at `n = 32` and 50 MHz (projects in [`fpga/cyclone2/de1_comparison`](../fpga/cyclone2/de1_comparison), compiled on 26 November 2026 with the same clock constraint and optimisation settings). A is the behavioral core (`de1_sqrt_a_v4`), B the structural V2 core (`de1_sqrt_b_v2`).

| Measure | Core only, A | Core only, B | DE1 system, A | DE1 system, B |
|---|---:|---:|---:|---:|
| Cycles per root | 32 | 32 | 32 | 32 |
| Logic elements | 210 | 152 | 299 | 238 |
| Combinational functions | 209 | 136 | 297 | 220 |
| Registers | 137 | 147 | 173 | 183 |
| Assigned pins | 0 | 0 | 41 | 41 |
| Slow-model Fmax (MHz) | 167.03 | 178.32 | 163.80 | 172.38 |
| Setup slack, slow model (ns) | 14.013 | 14.392 | 13.895 | 14.199 |
| Hold slack, slow model (ns) | 0.445 | 0.445 | 0.445 | 0.445 |
| Hold slack, fast model (ns) | 0.215 | 0.215 | 0.215 | 0.215 |
| Worst recovery slack (ns) | n/a | 17.671 | n/a | 17.912 |
| Worst removal slack (ns) | n/a | 0.663 | n/a | 0.589 |
| 32 / Fmax (ns) | 191.58 | 179.45 | 195.36 | 185.64 |
| Board vectors passed | n/a | n/a | 8 / 8 | 8 / 8 |

Recovery and removal are the worst values over both timing models; the behavioral builds report none. The DE1 [summaries and validation table](../results/quartus_cyclone2/de1_comparison) are tracked.

- **Area.** On the board, B saves 61 logic elements (20.4 %), against 58 (27.6 %) for the bare cores. The harness adds a similar amount to both systems (89 and 86 logic elements): the absolute gain remains and the relative gain is diluted.
- **Registers.** B keeps a net cost of 10 registers in both cases. The harness adds exactly 36 registers to each system.
- **Computation time.** At Fmax, B gains 9.72 ns (5.0 %) on the board against 12.13 ns (6.3 %) for the bare cores; its Fmax is higher by 8.58 MHz (5.2 %). At the 50 MHz board clock both compute in 640 ns.
- **Critical paths.** In both systems the five most critical setup paths connect registers inside the core. The lower Fmax compared with the bare core (1.9 % for A, 3.3 % for B) therefore probably comes from placement and routing within the complete system.

Limits: the SDC file constrains only the clock, so the 6 input and 34 output ports are unconstrained. Fmax and minimum times come from static timing analysis of one compilation per architecture and were not measured on the board. The board validation covers eight operands, read manually from the displays and LEDs without a log or photograph.

## Replay

Use the three core-only project directories under [fpga/cyclone2](../fpga/cyclone2/), and `de1_comparison/a_v4` and `de1_comparison/b_v2` for the board systems. Supply the external primitives for the structural projects. Run `quartus_sh --flow compile <revision>` from the project directory using the project name shown by its `.qpf`, then use TimeQuest for the slow-model Fmax and slack.
