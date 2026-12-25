# Exercise 1.2: 1*1 + 2*2 + ... + 10*10 without a multiplication.
    .globl _start
    .section .text.init
_start:
# [squares
    li   x1, 10          # the number
    li   x2, 0           # the sum
outer:
    mv   x3, x1          # add it as often as it is large
inner:
    add  x2, x2, x1
    addi x3, x3, -1
    bnez x3, inner
    addi x1, x1, -1
    bnez x1, outer
# ]squares
    li   x3, 385
    li   x4, 3
    bne  x2, x3, end
    li   x4, 1
end:
    lui  x5, 0x40000
    sw   x4, 0(x5)
stop:
    j    stop
