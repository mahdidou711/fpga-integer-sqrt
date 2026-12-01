# Recorded Nios II results

Measurements and compilation summaries from Terasic DE1 campaigns of November 2026 (Quartus II 13.0 SP1, 50 MHz). The [acceleration report](../../docs/nios2_acceleration.md) explains the method, the figures and their limits.

| Directory | Content |
|---|---|
| `pio/` | Resources and timing of the two parallel I/O systems, original build and rebuild |
| `software_sqrt/` | Software benchmark: `summary.tsv` (means per configuration), `runs.tsv` (each pass), `quartus.tsv` (resources and timing), and the summaries of the Nios II/f 2 KiB reference system |
| `coprocessor_pio/` | `measurements.tsv`, Quartus summaries and TimeQuest extracts of the PIO coprocessor |
| `custom_instruction/` | The same for the custom instruction |
| `avalon_mm/` | The same for the Avalon-MM peripheral |

Provenance:

- The accelerator tables carry a `source` column. `de1_console_reading_<date>_not_archived` marks a value read from the board console, for which no log was kept. `computed` marks a derived value.
- Table headers and keys are translated into English; numeric values are unchanged. `.fit.summary` and `.sta.summary` files are unmodified tool outputs; the `.txt` extracts have translated headers and updated paths, and name the SHA-256 of the full report, which is not tracked.
- The accelerator measurements were taken with applications whose identifiers, comments and printed keys have since been translated. The timed loops are unchanged. Recorded table addresses refer to the original binaries.
- `source_file_and_lines` in `pio/resources.tsv` points to lines of Quartus reports that are not tracked.

Running `scripts/5_measure_benchmark.sh` writes to `results/benchmark/`, which Git ignores.
