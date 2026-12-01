# Primitives: `reg` and `add_sub`

The two blocks instantiated by every structural variant (`reg` in `johnson_control` and in the datapaths, `add_sub` in the datapaths).

| Entity | Generic | Ports | Behaviour |
|---|---|---|---|
| `reg` | `nb_bits` | `Init`, `init_value`, `ld`, `clk`, `E`, `S` | `Init = '1'`: `S` takes `init_value` at once and has priority; otherwise on a rising edge of `clk`, `S` takes `E` if `ld = '1'`; otherwise `S` is held |
| `add_sub` | `nb_bits` (default 16) | `A`, `B`, `Op`, `S`, `Cout` | computed on `nb_bits + 1` bits; `Op = '0'`: `{Cout, S} = A + B`; `Op /= '0'`: `{Cout, S} = A - B`, `Cout = '1'` when `A < B` |

- **Availability.** Supply authorized copies of `reg.vhd` and `add_sub.vhd` in this directory before building or simulating the structural cores. Git ignores both paths. See [external dependencies](../../../../THIRD_PARTY.md) for the checksums used in the recorded measurements.
- **Architecture.** Both external blocks use the architecture name `proced`.
- **Quartus warnings.** In `reg` the signals `init_value` and `ld` are read inside the process but are not in its sensitivity list (`clk`, `Init`). Quartus reports warning 10492 for each: six warnings for V2. They have no effect on the instances of this repository, where `init_value` is constant, and the resource counts are those of `docs/quartus_cyclone2.md`.
- **Edge detection.** `reg` detects the clock edge with `clk'event and clk = '1'`. Every testbench of this repository starts `clk` at `'0'`, so this is equivalent to `rising_edge(clk)` there.
- **Earlier rewrite.** Between 22 October 2026 and the harmonisation of 23 October 2026 these files were a rewrite (`rising_edge`, `init_value` in the sensitivity list, `resize`, architecture `rtl`). That rewrite is no longer in the tree; its Quartus figures are the historical section 7 of `docs/quartus_cyclone2.md`.
- Unit testbenches: `verification/nonrestoring64/structural/v1/unit/tb_reg.vhd` and `tb_add_sub.vhd`.
- Quartus figures: the behavioral, V1 and V2 rows of `docs/quartus_cyclone2.md` (sections 1 to 4 and 8) were reproduced with these files.
