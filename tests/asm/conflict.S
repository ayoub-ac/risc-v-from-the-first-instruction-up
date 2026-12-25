# conflict.S - two short functions that need the same line of a cache with 2 KB
# [conflict
    .globl _start
_start:
    li   s0, 100
again:
    call one
    call two
    addi s0, s0, -1
    bnez s0, again
# ]conflict
    li   a0, 1
    lui  t0, 0x40000
    sw   a0, 0(t0)
stop:
    j    stop
# [far
    .balign 1024
one:
    addi a1, a1, 1
    ret
    .balign 2048
    .space 1024
two:
    addi a1, a1, 2
    ret
# ]far
