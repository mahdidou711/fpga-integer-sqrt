# Restoring 16-bit core

[`sqrt16`](../rtl/restoring16/sqrt16.vhd) computes the unsigned integer square root from 16 input bits. It uses a three-state controller and eight restoring iterations with a 17-bit trial datapath. See the [architecture notes](architecture.md#1-restoring-16-bit-core-sqrt16) for its recurrence and board interface.

The core accepts `start` and captures `X_in` while idle. The eight compute edges follow, then the result is published on the ninth edge after acceptance. `done` pulses for one cycle and the result stays stable after it clears. Reset is asynchronous and active low.

From the repository root, run the directed, protocol, reset and exhaustive tests for this core:

```sh
vsim -c -do 'set groups {restoring16}; do scripts/modelsim/run_all.do'
```

The Terasic DE1 wrapper uses two switch-selected input bytes and three decimal displays. The start switch passes through a synchronizer and an edge detector, without mechanical debounce. The [Quartus project](../fpga/cyclone2/restoring16_de1/) targets Cyclone II `EP2C20F484C7`.
