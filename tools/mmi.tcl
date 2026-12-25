# mmi.tcl - where each bit of a memory lies: the file that updatemem needs
# The order of the lanes matters: lowest byte first, inside of a byte the highest bits first (found by comparison, tools/init.tcl).
# [mmi
proc mmi {memory file} {
  # [lanes
  set rams [get_cells -hier \
              -filter "REF_NAME =~ RAMB36* && NAME =~ $memory/*"]
  set lanes {}
  foreach r $rams {
    foreach {v p} {lsb ram_slice_begin msb ram_slice_end
                   first ram_addr_begin last ram_addr_end} {
      set $v [get_property $p $r]
    }
    regexp {RAMB36_(X\d+Y\d+)} [get_property LOC $r] -> place
    # lowest byte first, and inside of a byte the highest bits first
    lappend lanes [list [expr {$lsb / 8 * 8 + 7 - $lsb % 8}] \
                     $lsb $msb $first $last $place]
  }
  # ]lanes
  set f [open $file w]
  puts $f {<?xml version="1.0" encoding="UTF-8"?>}
  puts $f {<MemInfo Version="1" Minor="0">}
  puts $f "  <Processor Endianness=\"Little\" InstPath=\"$memory\">"
  puts $f "    <AddressSpace Name=\"ram\" Begin=\"0\" End=\"65535\"><BusBlock>"
  foreach l [lsort -integer -index 0 $lanes] {
    lassign $l order lsb msb first last place
    puts $f "      <BitLane MemType=\"RAMB32\" Placement=\"$place\">"
    puts $f "        <DataWidth MSB=\"$msb\" LSB=\"$lsb\"/>"
    puts $f "        <AddressRange Begin=\"$first\" End=\"$last\"/>"
    puts $f "        <Parity ON=\"false\" NumBits=\"0\"/>"
    puts $f "      </BitLane>"
  }
  puts $f "    </BusBlock></AddressSpace>"
  puts $f "  </Processor>"
  puts $f "  <Config><Option Name=\"Part\" Val=\"[get_property PART [current_design]]\"/></Config>"
  puts $f "</MemInfo>"
  close $f
}
# ]mmi
