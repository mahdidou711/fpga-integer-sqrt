# DE1 paired comparison: recorded results

Terasic DE1, Cyclone II `EP2C20F484C7`, 50 MHz clock, Quartus II 13.0.1 Build 232 SP1 Web Edition (64-bit). Compilations and board tests of 26 November 2026.

| Directory or file | Content |
|---|---|
| `a_v4/` | Analysis & Synthesis, Fitter and TimeQuest summaries of the behavioral system |
| `b_v2/` | The same summaries for the structural V2 system |
| `hardware_validation.tsv` | Manual reading of the displays and LEDs for the eight test vectors, both systems |

The summaries are unmodified tool outputs. They carry the revision and entity names used on the day of the campaign:

| Name in the summaries (revision / top-level entity) | Project in this repository |
|---|---|
| `de1_sqrt_a` / `de1_sqrt_top_a` | [`de1_sqrt_a_v4`](../../../fpga/cyclone2/de1_comparison/a_v4/de1_sqrt_a_v4.qpf) |
| `de1_sqrt_b_v2` / `de1_sqrt_top_b_v2` | [`de1_sqrt_b_v2`](../../../fpga/cyclone2/de1_comparison/b_v2/de1_sqrt_b_v2.qpf) |

The published sources differ from the compiled ones by these names (the decoder `hex7seg` is now `hex_to_7seg`), by file paths and by comments. The logic, pin assignments and optimisation settings are the same.

The synthesis summary of B V2 reports 269 logic elements before placement; the Fitter summary reports 238 after packing. Comparisons use the Fitter figures.

## Hardware validation

Each row was read on the board: select the operand with `SW[2:0]`, press `KEY[1]`, check `LEDG[0]`, then read `HEX3..HEX0` with `SW[3] = 1` (result bits 31 to 16) and `SW[3] = 0` (bits 15 to 0). Both systems passed 8 of 8 vectors. No photograph or console log accompanies the reading, and the state of `LEDG[1]` was not recorded. The maximum frequencies come from static timing analysis and were not measured on the board.

See [Cyclone II measurements](../../../docs/quartus_cyclone2.md) for the comparison.
