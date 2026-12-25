# stub.S - lies at address 0 in the block RAM and starts the program in the flash
# [stub
    .globl _start
_start:
    lui  t0, 0x80300
    jr   t0
# ]stub
