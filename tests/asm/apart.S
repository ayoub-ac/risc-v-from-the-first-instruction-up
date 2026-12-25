# 5 + 7 and 12 - 5, and nobody reads a register that was written less than four instructions before.
    .globl _start
    .section .text.init
_start:
# [apart
    li   x1, 5
    li   x2, 7
    nop
    nop
    nop
    add  x3, x1, x2      # 12
    nop
    nop
    nop
    sub  x4, x3, x1      # 7
# ]apart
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
