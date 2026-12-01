# Architecture

Four core implementations compute `floor(sqrt(X))` for an unsigned operand. This document describes what each core contains. Interfaces and protocols are summarised in the [README](../README.md#interfaces-and-protocols).

## 1. Restoring 16-bit core: `sqrt16`

File: `rtl/restoring16/sqrt16.vhd`. Operand `X_in[15:0]`, result `R_out[7:0]`.

- State machine with three states: `IDLE`, `COMPUTE`, `FINISH`.
- Registers: `X_reg`, `Z_reg`, `V_reg` (17 bits each, one bit wider than the operand to avoid overflow) and a counter from 0 to 7.
- Accepted `start` at edge `t0` (state `IDLE`): `X_reg` takes the operand, `V_reg` takes `2^14`, `Z_reg` and the counter are cleared.
- Eight `COMPUTE` edges (`t0 + 1` to `t0 + 8`): form `Z + V`; if `X >= Z + V` then `X := X - (Z + V)` and `Z := (Z + 2V) / 2`, otherwise `Z := Z / 2`; then `V := V / 4`.
- `FINISH` edge (`t0 + 9`): `R_out` takes the low 8 bits of `Z`, `done` is set. The next edge returns to `IDLE` and clears `done`, so `done` lasts one clock period.
- The reset is asynchronous and active low.

Board wrapper, `fpga/cyclone2/restoring16_de1/sqrt16_de1_top.vhd` (Terasic DE1, 50 MHz `CLOCK_50`):

| Board control | Function |
|---|---|
| `SW7:0` | byte value |
| `SW8` | selects the low or high operand byte |
| `SW9` | launch: a low-to-high transition becomes one start pulse |
| `KEY0` | active-low reset |
| `LEDR0` | latched completion indicator |
| `HEX2:HEX0` | decimal result (`HEX3` blank) |

`SW9` goes through a two-flip-flop synchroniser and an edge detector; there is no mechanical debounce. The completion LED is latched because `done` lasts one clock period.

## 2. Non-restoring behavioral core: `sqrt_behav`

File: `rtl/nonrestoring64/behavioral/sqrt_behav.vhd`. Generic `n` (1 to 32). Operand `A[2n-1:0]`, result `result[n-1:0]`.

- One clocked process holds the state machine and the datapath. States: `WAIT` (`00`), `COMPUTE` (`10`), `DONE` (`11`).
- Registers: `d_reg` (`2n` bits, the remaining operand), `r_reg` (`n + 2` bits, signed remainder), `z_reg` (`n` bits, root), a 5-bit iteration counter.
- `WAIT` with `start = '1'`: `d_reg := A`, `r_reg`, `z_reg` and the counter are cleared, next state `COMPUTE`.
- `COMPUTE`, one iteration per clock edge, on `n + 2` bits: with `q` the two most significant bits of `d_reg`, `r := 4r + q - (4z + 1)` if `r >= 0`, else `r := 4r + q + (4z + 3)`; `z := 2z + 1` if the new `r` is non-negative, else `z := 2z`; `d := 4d`. When the counter reaches `n - 1` the state becomes `DONE` and `done` is set.
- `DONE`: `done` stays high; the state returns to `WAIT` at the first edge with `start = '0'`.
- `result` is `z_reg` at all times; it is valid when `done = '1'`. The reset is asynchronous and active high.

Latency, counted from the edge that accepts `start` to the edge that raises `done`, is `n` clock periods: 640 ns for `n = 32` at 50 MHz.

### Algorithm

With `D = A`, `R = 0` and `Z = 0` at the start, iteration `j` (from 0 to `n - 1`) computes:

```math
\begin{aligned}
q_j     &= \lfloor D / 2^{2n-2} \rfloor \\
R_{j+1} &= \begin{cases} 4R_j + q_j - (4Z_j + 1) & \text{if } R_j \ge 0 \\ 4R_j + q_j + (4Z_j + 3) & \text{if } R_j < 0 \end{cases} \\
Z_{j+1} &= \begin{cases} 2Z_j + 1 & \text{if } R_{j+1} \ge 0 \\ 2Z_j & \text{if } R_{j+1} < 0 \end{cases} \\
D       &\leftarrow 4D
\end{aligned}
```

The two sign tests read different values: the old remainder selects the operation, the new one selects the appended root bit. In VHDL a signal assigned in a process keeps its old value until the process suspends, so the new remainder is computed in the variable `r_next`, tested on the same clock edge, then copied to `r_reg`.

Example for `n = 4`, `A = 100`; the result is `Z = 10`:

| Iteration | `q` | `R` before | Operation | `R` after | `Z` after |
|---:|---:|---:|---|---:|---:|
| 1 | 1 | 0 | subtract | 0 | 1 |
| 2 | 2 | 0 | subtract | −3 | 2 |
| 3 | 1 | −3 | add | 0 | 5 |
| 4 | 0 | 0 | subtract | −21 | 10 |

### Remainder width: the `n + 2` bit bound

**Invariant.** Before and after every iteration:

```math
\begin{cases} 0 \le R \le 2Z & \text{if } R \ge 0 \\ -(2Z + 1) \le R \le -1 & \text{if } R < 0 \end{cases}
```

**Initialisation.** `R = Z = 0` satisfies it.

**Step.** Assume it holds and let `R'` be the new remainder, with `q` in `{0, 1, 2, 3}`.

- If `R >= 0`, then `R' = 4R + q - (4Z + 1)`. The extreme cases `(R = 0, q = 0)` and `(R = 2Z, q = 3)` give `-(4Z + 1) <= R' <= 4Z + 2`.
- If `R < 0`, then `R' = 4R + q + (4Z + 3)`. The extreme cases `(R = -(2Z + 1), q = 0)` and `(R = -1, q = 3)` give the same bounds.

If `R' >= 0`, then `Z' = 2Z + 1` and `R' <= 4Z + 2 = 2Z'`. If `R' < 0`, then `Z' = 2Z` and `R' >= -(4Z + 1) = -(2Z' + 1)`. The invariant is preserved.

**Bound.** After at most `n` iterations `Z <= 2^n - 1`, therefore:

```math
-(2^{n+1} - 1) \;\le\; R \;\le\; 2^{n+1} - 2
```

A signed word of `n + 2` bits covers `[-2^{n+1}, 2^{n+1} - 1]`, which contains that interval. `R` therefore fits in `n + 2` signed bits (34 bits for `n = 32`). Intermediate sums are evaluated modulo `2^{n+2}`; since the final `R'` is representable, its value and sign are exact.

## 3. Non-restoring structural cores

Directory: `rtl/nonrestoring64/structural`. The datapath is built from separate entities and contains one adder/subtractor instance. Same ports as `sqrt_behav`: `clk`, `reset` (asynchronous, active high), `start`, `A[2n-1:0]`, `result[n-1:0]`, `done`. Restriction: `n` even and at least 4, checked by an assertion.

```text
                 +---------------+   sel_d, ld_d, init_dp, ld_r, ld_z, ld_j
  start, reset ->| sqrt_control  |---------------------------------------+
                 | (Moore FSM)   |<-- last --+                           |
                 +---------------+           |                           v
                        |              +-----------------+      +----------------+
                        v done         | johnson_control |      |    datapath    |
                                       |  (n/2-bit ring) |      | mux2  D  R  Z  |
                                       +-----------------+      | operand_w      |
                                                                | low2 / low2n   |
  A[2n-1:0] --------------------------------------------------->| add_sub        |--> result
                                                                +----------------+
```

| Block | File | Role |
|---|---|---|
| `sqrt_control` | `common/sqrt_control.vhd` | Moore state machine, one-hot `WAIT` / `COMPUTE` / `DONE`. `init_dp` and `sel_d` follow the `WAIT` bit; `ld_d` is `WAIT or COMPUTE`; `ld_r`, `ld_z`, `ld_j` follow `COMPUTE`; `done` follows `DONE`. |
| `johnson_control` | `common/johnson_control.vhd` | Johnson counter of `n/2` flip-flops (shift with inverted most significant bit fed back): `n` states, no binary counter. `last` marks the final iteration. Initialised asynchronously, advances when `ld` is high. |
| `operand_w` | `common/operand_w.vhd` | Builds the adder operand `W` from `Z` and `q` with OR and XOR gates only: `W(0) = q(1) or q(0)`, `W(i) = Z(i) xor Z(0)` for `i >= 1`. |
| `mux2` | `common/mux2.vhd` | Selects `A` (in `WAIT`) or `D` shifted by two bits. |
| `reg`, `add_sub` | `primitives/` | Storage and the single arithmetic block (section 4). |
| `low2` / `low2n_c1_v2` | `v1/low2.vhd`, `v2/low2n_c1_v2.vhd` | Two low-order bits of the next remainder, from `q`, without a subtractor. |
| datapath and top | `v1/`, `v2/` | `sqrt_datapath`, `sqrt_datapath_c1_v2`, and the two top entities. |

Latency at `n = 32`: 32 compute clock periods, from the edge that accepts `start` to the edge at which `done` and `result` become valid.

### Variants

| | V1 `sqrt_struct_c1` | V2 `sqrt_struct_c1_v2` (formerly V2a) |
|---|---|---|
| `add_sub` mode | `Op = '0'` (addition) | `Op = '1'` (subtraction) |
| Remainder register | `R`, compact `n` bits, initial value all ones (`-1`) | `S = NOT R`, one's complement, initial value 0 |
| Two low bits of next remainder | `low2`: `(q - 1) mod 4` | `low2n_c1_v2`: `NOT L = (-q) mod 4` |
| Root bit appended to `Z` | `not h(n-1)` | `g(n-1)` |
| Register `D` | clock enable `ld_d` from the FSM | as V1 |
| Datapath entity | `sqrt_datapath` | `sqrt_datapath_c1_v2` |

V2 keeps the ports, the state machine and the latency of V1. A further variant (V2b, whose register `D` loaded on every edge) was evaluated and retired from the project.

### One addition per iteration

After an iteration, the root bit `Z(0)` is 1 exactly when the new remainder is non-negative, so it can replace the sign test on `R`. Starting from `R = -1`, `Z = 0` keeps this equivalence from the first iteration, and that iteration yields `R' = q - 1`, the same value as the behavioral core. Both branches of the algorithm then reduce to one addition on `n` bits:

```math
\begin{aligned}
W_0 &= q_1 \lor q_0, \qquad W_i = Z_i \oplus Z_0 \quad (1 \le i \le n-1) \\
H   &= (R + W) \bmod 2^n \\
L   &= (q - 1) \bmod 4 \\
R'  &= 4H + L \\
Z'  &= 2Z + \overline{H_{n-1}}
\end{aligned}
```

**Why `W` and `L` are correct.** `L = q - 1` when `q` is not 0, and `L = 3` when `q = 0`.

| `Z(0)` (sign of `R`) | `q` | `W` | `H` | `4H + L` |
|---|---|---|---|---|
| 1 (`R >= 0`) | 0 | `NOT Z` with bit 0 = 0, equal to `-(Z + 1)` | `R - Z - 1` | `4R - 4Z - 1` |
| 1 (`R >= 0`) | 1 to 3 | `NOT Z` with bit 0 = 1, equal to `-Z` | `R - Z` | `4R + q - (4Z + 1)` |
| 0 (`R < 0`) | 0 | `Z` | `R + Z` | `4R + 4Z + 3` |
| 0 (`R < 0`) | 1 to 3 | `Z + 1` | `R + Z + 1` | `4R + q + (4Z + 3)` |

Each line equals the behavioral recurrence. In the first two rows `Z` is odd, so `NOT Z` is even and equals `-Z - 1`; setting its bit 0 adds 1. In the last two rows `Z` is even, so setting bit 0 adds 1.

**Why `n` bits are enough.** Substituting the invariant bounds into the four rows gives `-(Z + 1) <= H <= Z`. Before the last iteration `Z <= 2^{n-1} - 1`, so `H` is representable on `n` signed bits and `H(n-1)` is the sign of `R'`. The next iteration needs only `R' mod 2^n = H(n-3 .. 0) & L`. The remainder register is therefore `n` bits wide, against `n + 2` in the behavioral core. Shifts are wiring.

### V2: complemented remainder and `G = NOT H`

V1 stores `R`, initialised to all ones (`-1`), and uses `add_sub` as an adder. V2 stores the complement `S = NOT R` and uses the same block as a subtractor. Since `NOT x = -x - 1`, its output is:

```math
G \;=\; S - W \;=\; \overline{R} - W \;=\; \overline{R + W} \;=\; \overline{H} \pmod{2^n}
```

The next stored value is `S' = NOT R' = G(n-3 .. 0) & NOT L`. Three simplifications follow:

- `NOT L = (-q) mod 4` is `q(1) xor q(0)` and `q(0)`, without the inversions of `low2`;
- the appended root bit is `G(n-1)`, without an inverter;
- the remainder register initialises to zero instead of all ones.

Controller, iteration counter, register `D`, `operand_w` and interface are unchanged. [Cyclone II measurements](quartus_cyclone2.md#why-v2-is-smaller-than-v1) shows the effect on area.

## 4. Primitives: `reg` and `add_sub`

Files: `rtl/nonrestoring64/structural/primitives/`.

- `reg` (generic `nb_bits`; ports `Init`, `init_value`, `ld`, `clk`, `E`, `S`): `Init = '1'` loads `init_value` at once, without the clock, and has priority; otherwise a rising clock edge loads `E` when `ld = '1'`; in every other case the value is held.
- `add_sub` (generic `nb_bits`; ports `A`, `B`, `Op`, `S`, `Cout`): combinational, computed on `nb_bits + 1` bits. `Op = '0'`: `{Cout, S} = A + B`. `Op /= '0'`: `{Cout, S} = A - B`, `Cout = '1'` when `A < B` (borrow).

The [Cyclone II comparison](quartus_cyclone2.md) identifies the campaigns that used these blocks. See [external dependencies](../THIRD_PARTY.md) for their paths and checksums.

## 5. DE1 comparison harness

Directory: [`fpga/cyclone2/de1_comparison`](../fpga/cyclone2/de1_comparison). It places the behavioral core (A V4, `de1_sqrt_a_v4`) and the structural V2 core (B V2, `de1_sqrt_b_v2`) on the Terasic DE1 with `n = 32` and a 50 MHz clock. Each top level instantiates only the shared `de1_sqrt_harness` and one core.

```text
  KEY(0) ───────────────> reset ─────────────────────────────┐
  KEY(1) ──> 2 flip-flops ──> start ───────────────────────┐ │
  SW(2..0) ──> ROM of 8 operands ──── A(63..0) ─────────┐  │ │
                                                        v  v v
                                                   +-----------------+
                                                   | core (A or B)   |
                                                   +-----------------+
                                          result(31..0) │      │ done
                                                        v      v
                         start edge: clear ──> result_latched, valid_reg ──> LEDG(0)
  SW(3) ──> half-word select ──> 4 x hex_to_7seg ──> HEX3..HEX0
```

The switches cannot enter a 64-bit operand and four seven-segment digits show only 16 bits, hence the fixed operand table and the two-half display.

| Board control | Function |
|---|---|
| `KEY[0]` | reset of the harness and the core |
| `KEY[1]` | start, synchronised by two flip-flops |
| `SW[2:0]` | selects one of the eight operands |
| `SW[3]` | displayed half of the result: 0 for bits 15 to 0, 1 for bits 31 to 16 |
| `HEX3..HEX0` | selected half of the latched result, in hexadecimal |
| `LEDG[0]` | result latched and valid |
| `LEDG[1]` | `done` output of the core |
| `LEDR[3:0]` | copy of `SW[3:0]` |

The two cores end a transaction differently: B V2 clears `result` when it returns to `WAIT`, A V4 keeps it. `result_latched` freezes the value on the first cycle with `done = 1` and is cleared only by reset or by the next rising edge of the synchronised start, so the display behaves identically for both, including after the button is released. The harness adds 36 registers to each system: 3 for `start`, 32 for the latched result and 1 for its validity.

Only `KEY[1]` is synchronised: set the switches before pressing it, and note that the release of the `KEY[0]` reset is asynchronous. See [measurements and board validation](quartus_cyclone2.md#de1-paired-comparison).
