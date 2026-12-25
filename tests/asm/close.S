# The same calculation without the pauses.
    .globl _start
    .section .text.init
_start:
# [close
    li   x1, 5
    li   x2, 7
    add  x3, x1, x2      # 12
    sub  x4, x3, x1      # 7
# ]close
    nop
    nop
    nop
    addi x6, x4, -6      # 1: "passed"
    nop
    nop
    nop
    lui  x5, 0x40000
    nop
    nop
    nop
    sw   x6, 0(x5)
stop:
    j    stop
