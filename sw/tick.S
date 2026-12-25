# tick.S - a handler for one interrupt, the timer
# [tick
    .text
    .globl tick
    .balign 4
tick:
    addi sp, sp, -16
    sw   t0, 12(sp)      # somebody is using these registers
    sw   t1, 8(sp)
    lui  t0, 0x40000
    li   t1, 7
    sw   t1, 8(t0)       # the answer: the line goes down
    la   t0, ticks
    lw   t1, 0(t0)
    addi t1, t1, 1
    sw   t1, 0(t0)
    lw   t1, 8(sp)
    lw   t0, 12(sp)
    addi sp, sp, 16
    mret
# ]tick
    .bss
    .globl ticks
    .balign 4
ticks:
    .space 4
