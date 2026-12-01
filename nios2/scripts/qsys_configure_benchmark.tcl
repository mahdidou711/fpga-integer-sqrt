# ==============================================================================
# qsys_configure_benchmark.tcl — Setting up a benchmark Qsys system
# (copy of the nios_system.qsys of pio): Nios II core of the configuration and
# timer_0 32 bits. The script is replayable: timer_0 is created
# if it is absent, then its parameters are imposed and read.
#
# Use (since nios2/) :
#   qsys-script --cmd="set core f512" \
#       --script=scripts/qsys_configure_benchmark.tcl \
#       --system-file=Quartus/nios2f_caches_512/nios_system.qsys
# Values of core: e | s512 | s2k | f512 | f2k
# ==============================================================================
package require -exact qsys 13.0

if {![info exists core]} {
    error "missing variable 'core' (e | s512 | s2k | f512 | f2k)"
}

# impl, icache_size, dcache_size (bytes)
switch -exact -- $core {
    e    { set cfg {Tiny  0    0   } }
    s512 { set cfg {Small 512  0   } }
    s2k  { set cfg {Small 2048 0   } }
    f512 { set cfg {Fast  512  512 } }
    f2k  { set cfg {Fast  2048 2048} }
    default { error "unknown core : $core" }
}
foreach {impl icache dcache} $cfg break

set cpu nios2_qsys_0

# ------------------------------------------------------------------------------
# Nios II core. Cache sizes not applicable are set to 0.
# Nios II/f: 32-byte data cache line and victim buffer in registers
# (dcache_victim_buf_imple = reg), the only "Registers" setting in IP 13.0.
# ------------------------------------------------------------------------------
set_instance_parameter_value $cpu impl $impl
set_instance_parameter_value $cpu icache_size $icache
set_instance_parameter_value $cpu dcache_size $dcache
if {[string equal $impl Fast]} {
    set_instance_parameter_value $cpu dcache_lineSize 32
    set_instance_parameter_value $cpu dcache_victim_buf_impl reg
}

# ------------------------------------------------------------------------------
# timer_0: altera_avalon_timer 32 bits, FULL_FEATURED preset
# (inscriptible period, capture, start/stop, without reset or pulse).
# Initial period: 2^31 - 1 cycles, maximum accepted by Qsys 13.0 without
# warning (the rounding of the IP and the loadValue derivative parameter are
# Integers signed 32 bits; 2^31 is rounded to -2^31).
# 0xFFFFFFFF by alt_timestamp_start().
# ------------------------------------------------------------------------------
set timer timer_0
set timer_base 0x00080040

if {[lsearch -exact [get_instances] $timer] < 0} {
    add_instance $timer altera_avalon_timer
    add_connection clocks.sys_clk $timer.clk
    add_connection clocks.sys_clk_reset $timer.reset
    add_connection clk_0.clk_reset $timer.reset
    add_connection $cpu.jtag_debug_module_reset $timer.reset
    add_connection $cpu.data_master $timer.s1
    add_connection $cpu.d_irq $timer.irq
}
set_connection_parameter_value $cpu.data_master/$timer.s1 baseAddress $timer_base
set_connection_parameter_value $cpu.d_irq/$timer.irq irqNumber 0

set_instance_parameter_value $timer counterSize 32
set_instance_parameter_value $timer alwaysRun false
set_instance_parameter_value $timer fixedPeriod false
set_instance_parameter_value $timer snapshot true
set_instance_parameter_value $timer resetOutput false
set_instance_parameter_value $timer timeoutPulseOutput false
set_instance_parameter_value $timer periodUnits CLOCKS
set_instance_parameter_value $timer period 2147483647

# ------------------------------------------------------------------------------
# Validation: No message Error tolerated.
# ------------------------------------------------------------------------------
set messages [validate_system]
set error_count 0
foreach m $messages {
    puts "MSG : $m"
    if {[string match "Error:*" $m] || [string match "Warning:*timer_0*" $m]} {
        incr error_count
    }
}
if {$error_count != 0} {
    error "Qsys validation: $error_count error(s) or timer_0 warning(s)"
}

# ------------------------------------------------------------------------------
# Review and control of the imposed values.
# ------------------------------------------------------------------------------
proc expect_value {inst param expected} {
    set actual [get_instance_parameter_value $inst $param]
    puts "READBACK $inst.$param=$actual"
    if {![string equal $actual $expected]} {
        error "$inst.$param = $actual (expected : $expected)"
    }
}

# Digital parameters read by Qsys floating (16384.0) or boolean in 0/1.
proc expect_number {inst param expected} {
    set actual [get_instance_parameter_value $inst $param]
    puts "READBACK $inst.$param=$actual"
    if {[expr {$actual != $expected}]} {
        error "$inst.$param = $actual (expected : $expected)"
    }
}

expect_value $cpu impl $impl
expect_value $cpu icache_size $icache
expect_value $cpu dcache_size $dcache
expect_value $cpu debug_level Level1
expect_value $cpu resetSlave sram_0.avalon_sram_slave
expect_value $cpu exceptionSlave sram_0.avalon_sram_slave
if {[string equal $impl Fast]} {
    expect_value $cpu dcache_lineSize 32
    expect_value $cpu dcache_victim_buf_impl reg
}
expect_number onchip_memory2_0 memorySize 16384
expect_number onchip_memory2_0 dataWidth 32
expect_number $timer counterSize 32
expect_number $timer alwaysRun 0
expect_number $timer fixedPeriod 0
expect_number $timer snapshot 1
expect_number $timer resetOutput 0
expect_number $timer timeoutPulseOutput 0
expect_value $timer timerPreset FULL_FEATURED
expect_number $timer systemFrequency 50000000
expect_number $timer period 2147483647
expect_number $timer loadValue 2147483646
puts "READBACK $timer.base=[get_connection_parameter_value $cpu.data_master/$timer.s1 baseAddress]"
puts "READBACK $timer.irq=[get_connection_parameter_value $cpu.d_irq/$timer.irq irqNumber]"

save_system
puts "QSYS_BENCHMARK_PASS core=$core impl=$impl icache=$icache dcache=$dcache errors=0"
