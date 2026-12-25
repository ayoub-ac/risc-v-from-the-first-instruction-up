# init.tcl - the reference for updatemem: writes a program directly into the INIT properties of the placed memory
#   -tclargs checkpoint program.hex out.bit        (32-bit words in RAMB36 cells with two bits each)
lassign $argv dcp hex out
open_checkpoint $dcp
set f [open $hex]; set words [split [string trim [read $f]] "\n"]; close $f
while {[llength $words] < 16384} { lappend words 00000000 }
foreach r [get_cells -hier -filter {REF_NAME =~ RAMB36*}] {
  set lsb [get_property ram_slice_begin $r]
  if {[get_property READ_WIDTH_A $r] != 2} { error "$r has another width" }
  for {set k 0} {$k < 128} {incr k} {                  ;# INIT_00 to INIT_7F, 128 words each
    set v 0
    for {set n 127} {$n >= 0} {incr n -1} {
      scan [lindex $words [expr {128 * $k + $n}]] %x w
      set v [expr {($v << 2) | (($w >> $lsb) & 3)}]
    }
    set_property INIT_[format %02X $k] 256'h[format %064llX $v] $r
  }
}
write_bitstream -force $out
puts "@@ written $out"
