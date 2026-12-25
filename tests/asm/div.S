# 100 / 7 and the rest.
    .globl _start
    .section .text.init
_start:
# [div
    li   x1, 100
    li   x2, 7
    div  x3, x1, x2      # 14
    rem  x4, x1, x2      # 2
# ]div
    addi x5, x3, -13     # 1, if everything is right
    sub  x6, x4, x5      # 1
    lui  x7, 0x40000
    sw   x6, 0(x7)
stop:
    j    stop
