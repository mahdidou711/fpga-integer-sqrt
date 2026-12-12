# Compile every group and run every self-checking testbench with ModelSim.
#
# Run from the repository root:
#   vsim -c -do scripts/modelsim/run_all.do
# Optional failure fallback:
#   vsim -c -do 'catch {do scripts/modelsim/run_all.do}; quit -f -code 1' < /dev/null
# The final quit is a failure fallback, never a proof of success: successful batch execution prints
# "[ModelSim] RUN_ALL_PASS groups=<g> benches=<n>" as its last line and exits 0 inside this script.
# From another directory, set root explicitly before the do and use an absolute script path.
# One or more groups only (restoring16 behavioral v1 v2):
#   vsim -c -do 'set groups {v1 v2}; catch {do scripts/modelsim/run_all.do}; quit -f -code 1' < /dev/null
#
# Compilation groups
#   restoring16  sqrt16, its testbench and the DE1 wrapper          VHDL-93
#   behavioral   sqrt_behav and its testbench                       VHDL-93
#   v1, v2       explicit file lists in group_files                      VHDL-2002
# Each group has its own library under work/ (ignored by Git). Files are compiled in dependency order,
# which is derived from the entity definitions and instantiations.
# Every testbench is announced by a "[ModelSim] BEGIN <group>/<tb>" line and closed by "[ModelSim] END <group>/<tb>".
# Every entity named tb_* is simulated. Testbenches stop by themselves (run -all), except tb_sqrt_behav,
# whose clock runs forever and which is run for 16 us as in the recorded run.
# Fail fast on preparation, compilation, loading, run errors, or an error/failure assertion.
# Batch exit status: 0 only after all selected runs complete, nonzero on any failure.
# Tcl 8.4 compatible (the interpreter embedded in ModelSim-Altera 10.1d).

# ModelSim's do does not set info script. Errors must never return to an EOF prompt.
onerror {quit -f -code 1}

proc read_file {path} {
    set f [open $path r]
    set text [read $f]
    close $f
    return $text
}

# {entities defined} {entities used} of a VHDL file, lower case, comments removed.
proc vhdl_facts {path} {
    set text [string tolower [regsub -all -line -- {--.*$} [read_file $path] ""]]
    set defined {}
    set used {}
    foreach {all name} [regexp -all -inline -line {^\s*entity\s+(\w+)\s+is\y} $text] {
        lappend defined $name
    }
    foreach {all name} [regexp -all -inline {\yentity\s+work\.(\w+)} $text] {
        lappend used $name
    }
    foreach {all name} [regexp -all -inline -line {^\s*\w+\s*:\s*(\w+)\s+(?:generic|port)\s+map\y} $text] {
        lappend used $name
    }
    return [list $defined $used]
}

proc order_files {files} {
    foreach f $files {
        set facts [vhdl_facts $f]
        set defined($f) [lindex $facts 0]
        set used($f) [lindex $facts 1]
        foreach e $defined($f) {
            set owner($e) $f
        }
    }
    set sorted {}
    set pending $files
    while {[llength $pending] > 0} {
        set next {}
        set progress 0
        foreach f $pending {
            set ready 1
            foreach e $used($f) {
                if {[info exists owner($e)] && $owner($e) ne $f && ![info exists have($e)]} {
                    set ready 0
                    break
                }
            }
            if {$ready} {
                lappend sorted $f
                foreach e $defined($f) {
                    set have($e) 1
                }
                set progress 1
            } else {
                lappend next $f
            }
        }
        if {!$progress} {
            error "no compile order for: $next"
        }
        set pending $next
    }
    return $sorted
}

proc testbenches {files} {
    set tbs {}
    foreach f $files {
        set defined [lindex [vhdl_facts $f] 0]
        foreach e $defined {
            if {[string match tb_* $e]} {
                lappend tbs $e
            }
        }
    }
    return [lsort $tbs]
}

proc group_files {name} {
    global root
    switch -- $name {
        restoring16 {
            return [list [file join $root rtl restoring16 sqrt16.vhd] \
                         [file join $root verification restoring16 tb_sqrt16.vhd] \
                         [file join $root fpga cyclone2 restoring16_de1 sqrt16_de1_top.vhd]]
        }
        behavioral {
            return [list [file join $root rtl nonrestoring64 behavioral sqrt_behav.vhd] \
                         [file join $root verification nonrestoring64 behavioral tb_sqrt_behav.vhd]]
        }
        v1 {
            return [list \
                [file join $root verification nonrestoring64 structural v1 unit tb_low2.vhd] \
                [file join $root verification nonrestoring64 structural v1 unit tb_reg.vhd] \
                [file join $root rtl nonrestoring64 structural v1 sqrt_struct_c1.vhd] \
                [file join $root verification nonrestoring64 structural v1 unit tb_components.vhd] \
                [file join $root verification nonrestoring64 structural v1 unit tb_operand_w.vhd] \
                [file join $root rtl nonrestoring64 structural primitives add_sub.vhd] \
                [file join $root verification nonrestoring64 structural v1 unit tb_johnson_control.vhd] \
                [file join $root verification nonrestoring64 structural v1 tb_sqrt_struct_c1_directed.vhd] \
                [file join $root verification nonrestoring64 structural v1 tb_sqrt_struct_c1_numeric.vhd] \
                [file join $root rtl nonrestoring64 structural common mux2.vhd] \
                [file join $root verification nonrestoring64 structural v1 tb_sqrt_struct_c1_protocol.vhd] \
                [file join $root rtl nonrestoring64 structural primitives reg.vhd] \
                [file join $root rtl nonrestoring64 structural common operand_w.vhd] \
                [file join $root rtl nonrestoring64 structural common johnson_control.vhd] \
                [file join $root verification nonrestoring64 structural v1 unit tb_mux2.vhd] \
                [file join $root rtl nonrestoring64 structural v1 sqrt_datapath.vhd] \
                [file join $root rtl nonrestoring64 structural common sqrt_control.vhd] \
                [file join $root rtl nonrestoring64 structural v1 low2.vhd] \
                [file join $root verification nonrestoring64 structural v1 unit tb_add_sub.vhd] \
                [file join $root verification nonrestoring64 structural v1 unit tb_sqrt_control.vhd]]
        }
        v2 {
            return [list \
                [file join $root verification nonrestoring64 structural v2 tb_equiv_c1_v1_v2.vhd] \
                [file join $root verification nonrestoring64 structural v2 tb_c1_v2_n8_exhaustive.vhd] \
                [file join $root rtl nonrestoring64 structural v2 sqrt_struct_c1_v2.vhd] \
                [file join $root rtl nonrestoring64 structural v1 sqrt_struct_c1.vhd] \
                [file join $root rtl nonrestoring64 structural primitives add_sub.vhd] \
                [file join $root verification nonrestoring64 structural v2 tb_sqrt_struct_c1_v2_directed.vhd] \
                [file join $root rtl nonrestoring64 structural v2 sqrt_datapath_c1_v2.vhd] \
                [file join $root verification nonrestoring64 structural v2 tb_sqrt_struct_c1_v2_numeric.vhd] \
                [file join $root rtl nonrestoring64 structural common mux2.vhd] \
                [file join $root verification nonrestoring64 structural v2 tb_sqrt_struct_c1_v2_protocol.vhd] \
                [file join $root rtl nonrestoring64 structural v2 low2n_c1_v2.vhd] \
                [file join $root rtl nonrestoring64 structural primitives reg.vhd] \
                [file join $root rtl nonrestoring64 structural common operand_w.vhd] \
                [file join $root rtl nonrestoring64 structural common johnson_control.vhd] \
                [file join $root verification nonrestoring64 structural v2 tb_low2n_c1_v2.vhd] \
                [file join $root rtl nonrestoring64 structural v1 sqrt_datapath.vhd] \
                [file join $root rtl nonrestoring64 structural common sqrt_control.vhd] \
                [file join $root rtl nonrestoring64 structural v1 low2.vhd]]
        }
    }
    error "unknown group $name"
}

proc group_std {name} {
    if {[string match v* $name]} {
        return 2002
    }
    return 93
}

proc run_group {name} {
    global root run_time
    set lib work_$name
    set dir [file join $root work $name]
    set files [group_files $name]
    puts "\[ModelSim\] $name: [llength $files] files, VHDL-[group_std $name]"
    file delete -force $dir
    vlib $dir
    vmap $lib $dir
    foreach f [order_files $files] {
        if {[catch {vcom -quiet -work $lib -[group_std $name] $f} msg]} {
            error "$name: compilation failed on [file tail $f]: $msg"
        }
    }
    set tops [testbenches $files]
    if {[llength $tops] == 0} {
        error "$name: no testbenches selected"
    }
    foreach tb $tops {
        set span -all
        if {[info exists run_time($tb)]} {
            set span $run_time($tb)
        }
        puts "\[ModelSim\] BEGIN $name/$tb"
        if {[catch {vsim -quiet $lib.$tb} msg]} {
            error "$name/$tb: could not load: $msg"
        }
        # Set these after loading as well: each new simulation must use the same policy.
        set ::BreakOnAssertion 2
        onbreak {puts stderr "\[ModelSim\] FAILED: simulation interrupted"; quit -f -code 1}
        if {[catch {eval run $span} msg]} {
            error "$name/$tb: run failed: $msg"
        }
        puts "\[ModelSim\] $name/$tb: COMPLETED"
        puts "\[ModelSim\] END $name/$tb"
        incr ::bench_count
        quit -sim
    }
}

proc run_all {} {
    global root groups run_time bench_count
    set bench_count 0
    if {![info exists root]} {
        set root [pwd]
    }
    set root [file normalize $root]
    foreach required {rtl/restoring16/sqrt16.vhd scripts/modelsim/run_all.do .gitignore} {
        if {![file isfile [file join $root $required]]} {
            error "invalid project root: missing $required"
        }
    }
    if {![info exists groups]} {
        set groups {restoring16 behavioral v1 v2}
    }
    if {[llength $groups] == 0} {
        error "no compilation groups selected"
    }
    array set run_time {tb_sqrt_behav {16 us}}
    file mkdir [file join $root work]
    cd [file join $root work]
    foreach g $groups {
        run_group $g
    }
    puts "\[ModelSim\] groups: $groups; failures: 0"
}

if {[catch {run_all} msg]} {
    puts stderr "\[ModelSim\] FAILED: $msg"
    quit -f -code 1
}
puts "\[ModelSim\] RUN_ALL_PASS groups=[llength $groups] benches=$bench_count"
if {[batch_mode]} {
    quit -f -code 0
}
