# The complete system on the Arty A7-35: clock, reset button, switches,
# buttons, LEDs, USB-UART and flash (pins from Digilent's Arty-A7-35-Master.xdc)
# [clock
create_clock -name clk -period 10.000 [get_ports clk]
# ]clock

# [pins
set_property PACKAGE_PIN E3  [get_ports clk]
set_property PACKAGE_PIN C2  [get_ports ck_rst]
set_property PACKAGE_PIN A8  [get_ports {sw[0]}]
set_property PACKAGE_PIN C11 [get_ports {sw[1]}]
set_property PACKAGE_PIN C10 [get_ports {sw[2]}]
set_property PACKAGE_PIN A10 [get_ports {sw[3]}]
set_property PACKAGE_PIN D9  [get_ports {btn[0]}]
set_property PACKAGE_PIN C9  [get_ports {btn[1]}]
set_property PACKAGE_PIN B9  [get_ports {btn[2]}]
set_property PACKAGE_PIN B8  [get_ports {btn[3]}]
set_property PACKAGE_PIN H5  [get_ports {led[0]}]
set_property PACKAGE_PIN J5  [get_ports {led[1]}]
set_property PACKAGE_PIN T9  [get_ports {led[2]}]
set_property PACKAGE_PIN T10 [get_ports {led[3]}]
set_property PACKAGE_PIN A9  [get_ports rxd]
set_property PACKAGE_PIN D10 [get_ports txd]
set_property PACKAGE_PIN L13 [get_ports qspi_cs_n]
set_property PACKAGE_PIN K17 [get_ports qspi_mosi]
set_property PACKAGE_PIN K18 [get_ports qspi_miso]
set_property PACKAGE_PIN L14 [get_ports qspi_wp_n]
set_property PACKAGE_PIN M14 [get_ports qspi_hold_n]
set_property IOSTANDARD LVCMOS33 [get_ports *]
# ]pins

# [slow
# asynchronous inputs end in synchronizers, slow outputs have no partner
set_false_path -from [get_ports {ck_rst sw[*] btn[*] rxd}]
set_false_path -to   [get_ports {led[*] txd qspi_wp_n qspi_hold_n}]
# ]slow

# [flash
# [sck
# SCK is a quarter of clk. It leaves the chip through STARTUPE2, at most
# 7.5 ns later (DS181). Edges 1, 5, 9 of clk: rise, fall, rise.
set sck_q [get_pins -hier -filter {NAME =~ *u_read/high_reg/Q}]
create_generated_clock -name sck -source [get_ports clk] \
  -edges {1 5 9} -edge_shift {7.5 7.5 7.5} $sck_q
set early 7.0       ;# the way through STARTUPE2 can also take only 0.5 ns
set board 0.5       ;# one way on the board, estimated
# ]sck
# [delays
# the flash changes its output 2 to 8 ns after the falling edge
set_input_delay -clock sck -clock_fall -max [expr 8.0 + 2 * $board] \
  [get_ports qspi_miso]
set_input_delay -clock sck -clock_fall -min [expr 2.0 - $early] \
  [get_ports qspi_miso]
# CS# must be stable 3 ns before and after the rising edge, data less
set inputs [get_ports {qspi_mosi qspi_cs_n}]
set_output_delay -clock sck -max [expr 3.0 + $board + $early] $inputs
set_output_delay -clock sck -min [expr -3.0 - $board]         $inputs
# ]delays
# [cycles
set clk_c [get_clocks clk]
set sck_c [get_clocks sck]
# a bit is taken at the 4th edge of clk after the falling edge of SCK
set_multicycle_path 4 -setup -end   -from $sck_c -to $clk_c
set_multicycle_path 3 -hold  -end   -from $sck_c -to $clk_c
# ... and sent at the 3rd edge before the rising one (2 cycles + 7.5 ns)
set_multicycle_path 3 -setup -start -from $clk_c -to $sck_c
set_multicycle_path 2 -hold  -start -from $clk_c -to $sck_c
# ]cycles
# ]flash

# [config
set_property CFGBVS VCCO        [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
set_property BITSTREAM.GENERAL.COMPRESS TRUE [current_design]
set_property BITSTREAM.CONFIG.SPI_BUSWIDTH 4 [current_design]
set_property BITSTREAM.CONFIG.CONFIGRATE 33  [current_design]
# ]config
