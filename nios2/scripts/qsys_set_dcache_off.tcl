# ==============================================================================
# qsys_set_dcache_off.tcl — Disable data cache (dcache_size = 0)
# while keeping icache_size = 512 and SRAM vectors on Nios II/f.
# Usage: qsys-script --script=scripts/qsys_set_dcache_off.tcl --system-file=Quartus/pio_no_data_cache/nios_system.qsys
# ==============================================================================
package require -exact qsys 13.0

if {[get_instance_parameter_value nios2_qsys_0 icache_size] != 512} {
    error "unexpected instruction cache size (expected : 512)"
}

set_instance_parameter_value nios2_qsys_0 dcache_size 0

if {[get_instance_parameter_value nios2_qsys_0 dcache_size] != 0} {
    error "could not disable the data cache"
}

if {![string equal [get_instance_parameter_value nios2_qsys_0 resetSlave] "sram_0.avalon_sram_slave"]} {
    error "reset vector changed"
}

set messages [validate_system]
foreach m $messages {
    if {[string match "Error:*" $m]} {
        error "Qsys validation: $m"
    }
}

save_system
puts "CACHE_CHECK_PASS : I=512 D=0, reset SRAM"
