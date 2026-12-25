# build.tcl - one out-of-context build: vivado -mode batch -source build.tcl -tclargs top period part outdir "GEN=VAL ..." "files" [xdc]
lassign $argv top period part out gens files xdc
set_param general.maxThreads 1
read_vhdl -vhdl2008 $files
set args [list -top $top -part $part -mode out_of_context]
foreach g $gens { lappend args -generic $g }
synth_design {*}$args
if {$period ne "0"} { create_clock -name clk -period $period [get_ports clk] }
if {$xdc ne ""} { read_xdc $xdc }
opt_design
place_design
phys_opt_design
route_design
report_utilization -file $out/utilization.rpt
report_timing_summary -max_paths 1 -file $out/timing_summary.rpt
report_timing -nworst 1 -file $out/timing.rpt
report_timing -hold -file $out/hold.rpt
report_utilization -hierarchical -file $out/hierarchy.rpt
set dsp [lsort [get_cells -quiet -hier -filter {REF_NAME =~ DSP48*}]]
if {$dsp ne ""} {
  set f [open $out/dsp.rpt w]
  puts $f "registers in use          A  B  M  P"
  foreach d $dsp { puts $f [format "%-26s%s  %s  %s  %s" [file tail $d] [get_property AREG $d] [get_property BREG $d] [get_property MREG $d] [get_property PREG $d]] }
  close $f
  report_timing -from $dsp -nworst 1 -append -file $out/dsp.rpt
  report_timing -from $dsp -to [get_cells -hier -filter {REF_NAME =~ FD*}] -nworst 1 -append -file $out/dsp.rpt
}
proc n {pattern} { return [llength [get_cells -quiet -hier -filter "REF_NAME =~ $pattern"]] }
puts "@@ LUT_CELLS [n LUT*] FF [n FD*] CARRY4 [n CARRY4] MUXF7 [n MUXF7] MUXF8 [n MUXF8] SRL [n SRL*] LUTRAM [n RAM*M*] BRAM36 [n RAMB36*] BRAM18 [n RAMB18*] DSP [n DSP48*] LATCH [n LD*] MMCM [n MMCM*] BUFG [n BUFG*]"
set p [get_timing_paths -quiet]
if {$p ne "" && $period ne "0"} {
  puts "@@ WNS [get_property SLACK $p] LEVELS [get_property LOGIC_LEVELS $p] DELAY [get_property DATAPATH_DELAY $p] LOGIC [get_property DATAPATH_LOGIC_DELAY $p] NET [get_property DATAPATH_NET_DELAY $p]"
  puts "@@ FROM [get_property STARTPOINT_PIN $p] TO [get_property ENDPOINT_PIN $p]"
  puts "@@ WHS [get_property SLACK [get_timing_paths -hold]]"
}
foreach c [get_cells -quiet -hier -filter {REF_NAME =~ LUT*}] { puts "@L $c [get_property REF_NAME $c] [get_property INIT $c]" }
puts "@@ DONE 1"
