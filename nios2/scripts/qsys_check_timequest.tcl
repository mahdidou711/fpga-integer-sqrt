# ==============================================================================
# qsys_check_timequest.tcl — TimeQuest STA control (clocks and paths not forced)
# Use (from Quartus/<cfg>): quartus_sta -t ../../scripts/qsys_check_timequest.tcl
# ==============================================================================
package require ::quartus::project
package require ::quartus::sta

set projects [glob -nocomplain *.qpf]
if {[llength $projects] != 1} {
    error "Expected exactly one .qpf file in the current directory"
}
project_open -revision top_nios_system [file rootname [lindex $projects 0]]

create_timing_netlist
read_sdc
update_timing_netlist

report_clocks
report_ucp -summary

delete_timing_netlist
project_close

puts "=== TIMEQUEST CHECK COMPLETE ==="
