# bug08.S - three instructions that change the same register (the mistake is in the forwarding)
    .section .text.start
    .globl _start
_start:
    li   s0, 0
    li   s1, 100
    add  s0, s0, s1
    slli s0, s0, 1
    addi s0, s0, 5
    add  a0, s0, zero         # 205
    li   t0, 0x40000000
    li   t1, 1
    sw   t1, 0(t0)
1:  j    1b
