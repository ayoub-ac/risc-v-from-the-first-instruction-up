# A multiplication and somebody who waits for it.
    .globl _start
    .section .text.init
_start:
# [mul
    li   x1, -3
    li   x2, 7
    mul  x3, x1, x2      # -21
    addi x4, x3, 22      # 1
# ]mul
    lui  x5, 0x40000
    sw   x4, 0(x5)
stop:
    j    stop
