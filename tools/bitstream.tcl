# bitstream.tcl - the complete way from VHDL to the bitstream:
#   vivado -mode batch -source tools/bitstream.tcl -tclargs out
# [recipe
set out [lindex $argv 0]
file mkdir $out
set part xc7a35ticsg324-1L

foreach f {sync_bit uart_rx uart_tx la_core la_top} {
  read_vhdl -vhdl2008 rtl/$f.vhd
}
read_xdc rtl/la_top.xdc

synth_design -top la_top -part $part
opt_design
place_design
phys_opt_design
route_design

report_utilization    -file $out/utilization.rpt
report_timing_summary -file $out/timing_summary.rpt
report_drc            -file $out/drc.rpt
report_methodology    -file $out/methodology.rpt
report_cdc            -file $out/cdc.rpt
report_power          -file $out/power.rpt
write_checkpoint -force $out/la_top.dcp

set slack [get_property SLACK [get_timing_paths]]
if {$slack < 0} {
  puts "TIMING FAILED: $slack ns"
  exit 1
}
write_bitstream -force $out/la_top.bit
# ]recipe
