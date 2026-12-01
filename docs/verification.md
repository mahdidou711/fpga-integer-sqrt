# Verification

Run the [batch script](../scripts/modelsim/run_all.do) from the repository root with ModelSim-Altera 10.1d on PATH:

```sh
vsim -c -do scripts/modelsim/run_all.do
```

The structural suites use the [ModelSim projects](../modelsim/) and require the [external VHDL primitives](../THIRD_PARTY.md). To run only the restoring and behavioral groups without the primitives:

```sh
vsim -c -do 'set groups {restoring16 behavioral}; do scripts/modelsim/run_all.do'
```

| Group | Coverage |
|---|---|
| Restoring | All 65,536 unsigned 16-bit values, directed boundaries, timing, start/done behavior and reset |
| Behavioral | 20 complete computations, 32-cycle latency and reset during computation |
| Structural V1/V2 | Component and primitive checks, directed and extended numeric campaigns, protocol checks, equivalence and exhaustive V2 coverage at n = 8 |

The V1/V2 equivalence bench compares the result and completion signals under shared inputs. The numeric benches compare results against expected values. Check the batch exit status and the final `RUN_ALL_PASS` summary. The batch flow compiles the DE1 restoring wrapper but board-level measurements come from the separate [Quartus campaign](quartus_cyclone2.md).

`make test` builds and runs the exhaustive host test for the [Nios II C software reference](../nios2/Software/software_sqrt/host_test/test_isqrt_exhaustive.c). It does not invoke ModelSim.
