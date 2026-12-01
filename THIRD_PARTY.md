# External dependencies

The [NOTICE](NOTICE) has the attribution and license scope for third-party material.

## Structural VHDL

The structural V1/V2 cores, the DE1 comparison system for V2, and the three Nios II accelerators expect two locally supplied components. Use copies for which you have permission. Git ignores these paths.

| Path | SHA-256 used in the recorded comparison |
|---|---|
| `rtl/nonrestoring64/structural/primitives/reg.vhd` | `7867b3a49af301edbc345966c57cc3503e6c065dcf8d3f3581a0f52027940991` |
| `rtl/nonrestoring64/structural/primitives/add_sub.vhd` | `9d43886816585dc86ed9b53a264d69843e0eb0a90715dfd29f319dd88321e66f` |

See the [primitive interface notes](rtl/nonrestoring64/structural/primitives/README.md). The restoring and behavioral ModelSim groups run without these blocks.

## Nios II

The Qsys systems use `altera_up_avalon_sram` and `altera_up_clocks` from the Altera University Program v13.0. Install both components in the Quartus IP catalog under `$QUARTUS_ROOTDIR/../ip/University_Program/`. See [Nios II setup](nios2/README.md).
