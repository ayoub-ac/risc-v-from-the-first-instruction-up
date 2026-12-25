#!/bin/bash
# updatemem.sh - does updatemem put a program into the right bits? Needs the results of tools/arty.tcl in the folder $1 (Chapter 16).
# The reference is made in another way: tools/init.tcl writes the program into the INIT properties of the placed design.
W=$1; B=$(pwd); G=~/Xilinx/2025.2/gnu/riscv/lin/bin/riscv64-unknown-elf
$G-gcc -march=rv32im_zicsr -mabi=ilp32 -nostdlib -nostartfiles -static -Wl,--build-id=none -O2 -ffreestanding -msmall-data-limit=0 -Tsw/soc.ld -Isw \
  sw/start.S sw/app.c -o $W/app.elf
$G-objcopy -O binary $W/app.elf $W/app.bin
python3 - $W <<'P'
import sys
w = sys.argv[1]
b = open(w + "/app.bin", "rb").read()
new = [f"{int.from_bytes(b[k:k + 4], 'little'):08x}" for k in range(0, len(b), 4)]
old = open(w + "/c-boot.hex").read().split()
open(w + "/clean.hex", "w").write("\n".join(new) + "\n")                       # the rest of the memory is 0
open(w + "/over.hex", "w").write("\n".join(new + old[len(new):]) + "\n")       # behind it the end of the old program
print(len(new), "words over", len(old))
P
for n in clean over; do bash tools/viv.sh tools/init.tcl $W/arty.dcp $W/$n.hex $W/$n.bit > /dev/null; done
export LOCPATH=$HOME/.locale LC_ALL=en_US.UTF-8 LD_LIBRARY_PATH=$HOME/vivado-libs
cd $W
~/Xilinx/2025.2/Vivado/bin/updatemem -force -meminfo arty.mmi -data app.elf -proc u_soc/u_soc/u_ram -bit arty.bit -out new.bit > updatemem.log 2>&1
for n in clean over; do echo "updatemem = $n: $(python3 $B/tests/same_bits.py new.bit $n.bit)"; done
