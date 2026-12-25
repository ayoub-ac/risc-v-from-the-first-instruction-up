# board.tcl - the complete system of Chapter 21 for the Arty A7-35, from VHDL to the image for the flash:
#   bash tools/viv.sh tools/board.tcl boot.hex program.bin work-folder report-folder
lassign $argv hex program work out
set_param general.maxThreads 1
set rtl $::env(BOOK)/rtl
file mkdir $work $out
foreach f {rv_pkg rv_muldiv rv_csr rv_alu mem_sync rv_core rv_dot rv_corex rv_axil sync_bit fifo uart_tx uart_rx rv_gpio rv_timer rv_uart rv_sys
           axi_regs flash_read rv_flash rv_socf socf_top board_top} { read_vhdl -vhdl2008 $rtl/$f.vhd }
read_xdc $rtl/board_top.xdc
synth_design -top board_top -part xc7a35ticsg324-1L -generic HEX=$hex
opt_design
place_design
phys_opt_design
route_design
report_utilization    -file $out/utilization.rpt
report_utilization    -hierarchical -file $out/hierarchy.rpt
report_timing_summary -file $out/timing_summary.rpt
report_timing         -nworst 1 -file $out/timing.rpt
report_timing -from [get_ports qspi_miso] -file $out/miso.rpt
report_timing -to   [get_ports qspi_mosi] -file $out/mosi.rpt
report_timing -from [get_ports qspi_miso] -hold -file $out/miso_hold.rpt
report_timing -to   [get_ports qspi_mosi] -hold -file $out/mosi_hold.rpt
report_drc            -file $out/drc.rpt
report_methodology    -file $out/methodology.rpt
report_cdc            -file $out/cdc.rpt
report_io             -file $out/io.rpt
report_power          -file $out/power.rpt
check_timing          -file $out/check_timing.rpt
write_checkpoint -force $work/board.dcp
# [bitstream
write_bitstream -force $work/board.bit
write_cfgmem -force -format mcs -size 16 -interface SPIx4 \
  -loadbit  "up 0x000000 $work/board.bit" \
  -loaddata "up 0x300000 $program" -file $work/board.mcs
# ]bitstream
# where every cell lies, for the picture of the chip
set f [open $out/place.csv w]
foreach c [get_cells -hier -filter {IS_PRIMITIVE && LOC != ""}] { puts $f "$c,[get_property REF_NAME $c],[get_property LOC $c]" }
close $f
puts "@@ WNS [get_property SLACK [get_timing_paths]] WHS [get_property SLACK [get_timing_paths -hold]]"
foreach g {clk sck} { foreach h {clk sck} { set p [get_timing_paths -quiet -from [get_clocks $g] -to [get_clocks $h]]; if {$p ne ""} { puts "@@ $g to $h [get_property SLACK $p] hold [get_property SLACK [get_timing_paths -hold -from [get_clocks $g] -to [get_clocks $h]]]" } } }
