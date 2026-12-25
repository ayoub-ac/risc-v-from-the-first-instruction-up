# arty.tcl - the complete system for the Arty A7-35, from VHDL to the bitstream:
#   bash tools/viv.sh tools/arty.tcl program.hex work-folder report-folder
lassign $argv hex work out
set_param general.maxThreads 1
set rtl $::env(BOOK)/rtl
set part xc7a35ticsg324-1L
file mkdir $work $out
foreach f {rv_pkg rv_muldiv rv_csr rv_alu mem_sync rv_core rv_axil sync_bit fifo uart_tx uart_rx rv_gpio rv_timer rv_uart rv_sys axi_regs rv_soc
           soc_top arty_top} { read_vhdl -vhdl2008 $rtl/$f.vhd }
read_xdc $rtl/arty_top.xdc
synth_design -top arty_top -part $part -generic HEX=$hex
opt_design
place_design
phys_opt_design
route_design
report_utilization    -file $out/utilization.rpt
report_timing_summary -file $out/timing_summary.rpt
report_drc            -file $out/drc.rpt
report_methodology    -file $out/methodology.rpt
report_cdc            -file $out/cdc.rpt
report_io             -file $out/io.rpt
write_checkpoint -force $work/arty.dcp
source $::env(BOOK)/tools/mmi.tcl
mmi u_soc/u_soc/u_ram $work/arty.mmi
file copy -force $work/arty.mmi $out/arty.mmi
write_bitstream -force $work/arty.bit
puts "@@ WNS [get_property SLACK [get_timing_paths]] WHS [get_property SLACK [get_timing_paths -hold]]"
