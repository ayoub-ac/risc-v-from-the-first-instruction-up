# The first program of the book: 1 + 2 + ... + 10.
    .globl _start
    .section .text.init
_start:
# [sum
    li   x1, 10          # counter
    li   x2, 0           # sum
loop:
    add  x2, x2, x1
    addi x1, x1, -1
    bne  x1, x0, loop
# ]sum
    li   x3, 55
    li   x4, 3           # exit code of a failed test
    bne  x2, x3, end
    li   x4, 1           # "passed"
end:
    lui  x5, 0x40000
    sw   x4, 0(x5)
stop:
    j    stop
