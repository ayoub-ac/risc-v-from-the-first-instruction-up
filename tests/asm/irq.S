# A loop that counts down in memory, and a timer interrupt in the middle of it.
    .globl _start
    .section .text.init
_start:
    la   x2, stack
    la   x5, tick
    csrw mtvec, x5
    li   x5, 0x80
    csrs mie, x5         # the timer interrupt
    csrsi mstatus, 8     # and all together
    la   x8, count
    li   x1, 20
# [loop
loop:
    addi x1, x1, -1
    sw   x1, 0(x8)
    bnez x1, loop
# ]loop
    csrci mstatus, 8
    lw   x1, ticks
    snez x1, x1          # at least one tick: "passed"
    lui  x5, 0x40000
    sw   x1, 0(x5)
stop:
    j    stop
    .bss
count:
    .space 32
stack:
