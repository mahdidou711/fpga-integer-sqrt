# FPGA Integer Square Root

Synthesizable VHDL cores compute `floor(sqrt(x))` for unsigned operands. The repository includes a 16-bit restoring core, a 64-bit non-restoring behavioral core, two non-restoring structural variants, board integrations, and [Nios II systems](nios2/README.md) for the Terasic DE1.

## Interfaces and protocols

| Core | Operand → result | Latency from accepted start | Reset |
|---|---|---|---|
| `sqrt16` | 16 → 8 bits | 9 cycles, including 8 iterations | Asynchronous, active low |
| `sqrt_behav` | 2n → n bits, 1 ≤ n ≤ 32 | n cycles | Asynchronous, active high |
| `sqrt_struct_c1`, `sqrt_struct_c1_v2` | 2n → n bits, even n ≥ 4 | n cycles | Asynchronous, active high |

`sqrt16` pulses `done` for one cycle. The non-restoring cores return from `DONE` to `WAIT` on the first clock edge with `start` low. The structural cores clear `done` on that edge. The behavioral core clears it on the next edge in `WAIT`. Read the result as soon as `done` rises. See [architecture](docs/architecture.md) for the data paths and the board interfaces.

## Test and reproduce

Run the VHDL testbenches from the repository root with ModelSim-Altera 10.1d:

```sh
vsim -c -do scripts/modelsim/run_all.do
```

The [batch script](scripts/modelsim/run_all.do) runs the restoring and behavioral benches plus the two structural suites, whose file lists are in the script. The [testbenches](verification/) cover all 65,536 inputs to the 16-bit core, directed 64-bit cases, and protocol and reset behavior. The structural cores require externally supplied `reg.vhd` and `add_sub.vhd`. See [external dependencies](THIRD_PARTY.md) and [verification instructions](docs/verification.md).

Run the exhaustive host C test for the Nios II software reference with `make test`. Remove its build output with `make clean`.

| Integer reference | RTL waveform (simulation) |
|---|---|
| ![16-bit transfer curve](assets/restoring16-transfer.png) | ![16-bit handshake](assets/restoring16-handshake.png) |
| ![16-bit remainder near a square](assets/restoring16-remainder.png) | ![64-bit handshake](assets/nonrestoring64-handshake.png) |
| ![64-bit maximum-root square boundary](assets/nonrestoring64-square-boundary.png) | |

## Recorded hardware results

A Quartus II 13.0 SP1 comparison on Cyclone II `EP2C20F484C7` used a 20 ns clock constraint and 64-bit operands.

| Core | Logic elements | Registers | Fmax (MHz) | Setup slack (ns) |
|---|---:|---:|---:|---:|
| Behavioral | 210 | 137 | 167.03 | 14.013 |
| Structural V1 | 183 | 147 | 156.08 | 13.593 |
| Structural V2 | 152 | 147 | 178.32 | 14.392 |

Fmax covers register-to-register paths. See [Cyclone II measurements](docs/quartus_cyclone2.md) for the tool, constraints and interpretation.

**Origin of these figures.** They come from Quartus II 13.0.1 compilations of the project of each core, kept outside this repository; their report summaries are not tracked here. The tracked Quartus evidence covers the DE1 systems and the Nios II systems.

The Quartus timing, DE1 board and Nios II results are from recorded campaigns. ModelSim, Quartus and the DE1 board were not run for this repository update.

### Terasic DE1 paired board validation

The behavioral core (A) and the structural V2 core (B) run on the DE1 behind the same [harness](docs/architecture.md#5-de1-comparison-harness), at 50 MHz with 64-bit operands.

| DE1 system | Logic elements | Registers | Fmax (MHz) | Setup slack (ns) | Board vectors |
|---|---:|---:|---:|---:|---:|
| A, behavioral | 299 | 173 | 163.80 | 13.895 | 8/8 PASS |
| B, structural V2 | 238 | 183 | 172.38 | 14.199 | 8/8 PASS |

Fmax is a static timing figure. The [recorded results](results/quartus_cyclone2/de1_comparison) include the Quartus summaries and the board reading. The board result is a manual reading of the displays and LEDs for eight operands; no log or photograph was kept, and `LEDG[1]` was not recorded.

### Nios II hardware acceleration

32-bit square root on a Nios II/f (2 KiB caches, 50 MHz, data in SRAM), 20,000 roots, loop without function call. The accelerators wrap the structural V2 core with `n = 16`. Cycle counts come from the hardware timer on the DE1 and were read on the JTAG console. For the accelerator systems the raw console readings were not archived (rows marked `not_archived` in the result tables); the software baseline is archived in full.

| Implementation | Cycles per root | Speed-up | System logic elements |
|---|---:|---:|---:|
| Software | 368.96 | ×1 | 4,845 |
| PIO coprocessor | 58.11 | ×6.35 | 5,155 |
| Avalon-MM slave | 50.10 | ×7.36 | 5,011 |
| Multi-cycle custom instruction | 32.10 | ×11.49 | 5,007 |

Figure provenance: the waveform plots are titled as simulation output and drawn with Matplotlib. Their trace files and plotting script are not kept here, the simulator that produced the traces is not recorded, and they were not regenerated with the ModelSim batch flow above. The other three plots show the integer reference function, not RTL output.

The [Nios II acceleration report](docs/nios2_acceleration.md) covers the five stages, from parallel I/O to the three hardware accelerators, with the method, tables and limits.

## Limits

- The structural cores, the DE1 system B and the three Nios II accelerators cannot be built from this repository alone: `reg.vhd` and `add_sub.vhd` are not redistributed (see [external dependencies](THIRD_PARTY.md)).
- The ModelSim batch flow, Quartus compilations and board runs were not repeated for this update. Only `make test` was run.
- Fmax values are slow-model static timing results; none was measured on the board, and input and output paths are unconstrained.
- The board validation covers eight operands, read manually.
- The Nios II build needs Quartus II 13.0 SP1, Nios II EDS, a licence and the external Altera University Program IP.

[License](LICENSE) · [Third-party notices](NOTICE) · [External dependencies](THIRD_PARTY.md)
