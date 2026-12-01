# ==============================================================================
# qsys_validate_system.tcl — Read-only validation of a Qsys 13.0 system
# Usage: qsys-script --script=scripts/qsys_validate_system.tcl --system-file=Quartus/<cfg>/nios_system.qsys
# ==============================================================================
package require -exact qsys 13.0

puts "=== VALIDATION QSYS : [get_module_property NAME] ==="

set impl [get_instance_parameter_value nios2_qsys_0 impl]
set icache [get_instance_parameter_value nios2_qsys_0 icache_size]
set dcache [get_instance_parameter_value nios2_qsys_0 dcache_size]
set reset_slave [get_instance_parameter_value nios2_qsys_0 resetSlave]
set exc_slave [get_instance_parameter_value nios2_qsys_0 exceptionSlave]
set irq_jtag [get_connection_parameter_value nios2_qsys_0.d_irq/jtag_uart_0.irq irqNumber]

puts "CPU_IMPL=$impl ICACHE=$icache DCACHE=$dcache RESET=$reset_slave EXC=$exc_slave JTAG_IRQ=$irq_jtag"

if {![string equal $reset_slave "sram_0.avalon_sram_slave"]} {
    error "invalid reset vector : $reset_slave (expected : sram_0.avalon_sram_slave)"
}
if {![string equal $exc_slave "sram_0.avalon_sram_slave"]} {
    error "invalid exception vector : $exc_slave (expected : sram_0.avalon_sram_slave)"
}
if {$irq_jtag != 16} {
    error "invalid JTAG UART IRQ : $irq_jtag (expected : 16)"
}

set messages [validate_system]
foreach m $messages {
    puts "MSG : $m"
    if {[string match "Error:*" $m]} {
        error "Qsys validation error : $m"
    }
}

puts "=== QSYS VALIDATION PASSED (NO FILES SAVED) ==="
