# bug07.S - the share of a time, twice (the mistake is in the core)
    .section .text.start
    .globl _start
_start:
    li   a0, 1000
    li   a1, 8
    divu a2, a0, a1           # 125
    addi a3, a2, 1            # 126
    mul  a4, a0, a1           # 8000
    divu a5, a4, a1           # 1000
    li   t0, 0x40000000
    li   t1, 1
    sw   t1, 0(t0)
1:  j    1b
