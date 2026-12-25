# Sets two pins, looks at the inputs and reads the time.
    .globl _start
    .section .text.init
_start:
# [pins
    lui  x5, 0x10000     # GPIO
    lui  x6, 0x30000     # the timer
    li   x7, 0x81
    sw   x7, 8(x5)       # set bits 7 and 0
    lw   x8, 4(x5)       # the input pins
    lw   x9, 0(x6)       # the time
# ]pins
    li   x10, 1
    lui  x5, 0x40000
    sw   x10, 0(x5)
stop:
    j    stop
