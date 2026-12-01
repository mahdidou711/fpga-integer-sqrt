# Main clock DE1 : 50 MHz
create_clock -name CLOCK_50 -period 20.000 [get_ports {CLOCK_50}]

# PLL-generated clocks
derive_pll_clocks

# Clock uncertainty
derive_clock_uncertainty
