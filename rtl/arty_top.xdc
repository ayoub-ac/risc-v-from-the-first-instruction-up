# The system on the Arty A7-35: clock, reset button, switches, buttons,
# LEDs and USB-UART (pins from Digilent's Arty-A7-35-Master.xdc)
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
set_property IOSTANDARD LVCMOS33 [get_ports *]
# ]pins

# [slow
# asynchronous inputs end in synchronizers, slow outputs have no partner
set_false_path -from [get_ports {ck_rst sw[*] btn[*] rxd}]
set_false_path -to   [get_ports {led[*] txd}]
# ]slow

# [config
set_property CFGBVS VCCO        [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
set_property BITSTREAM.GENERAL.COMPRESS TRUE [current_design]
# ]config
