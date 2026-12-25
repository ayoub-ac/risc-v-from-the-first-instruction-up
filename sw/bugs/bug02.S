# bug02.S - a branch over a long piece of code (the mistake is in the decoder)
    .section .text.start
    .globl _start
_start:
    li   s0, 3
    li   s1, 0x20000000
again:
    li   a0, 'a'
    sw   a0, 0(s1)
    addi s0, s0, -1
    beqz s0, done
    j    again
    .space 2100               # other functions
done:
    li   a0, '!'
    sw   a0, 0(s1)
    li   t0, 0x40000000
    li   t1, 1
    sw   t1, 0(t0)
1:  j    1b
