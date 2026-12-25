# Two stores. The memory is slow, and an interrupt comes while the second one waits.
    .globl _start
    .section .text.init
_start:
    la   x2, stack
    la   x5, tick
    csrw mtvec, x5
    li   x5, 0x80
    csrs mie, x5
    csrsi mstatus, 8
    la   x8, words
    li   x1, 1
# [back
    sw   x1, 0(x8)
    sw   x1, 4(x8)
# ]back
    nop
    nop
    lui  x5, 0x40000
    sw   x1, 0(x5)
stop:
    j    stop
    .bss
words:
    .space 32
stack:
