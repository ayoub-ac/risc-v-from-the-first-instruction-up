# bug04.S - a handler for the timer that sets the next alarm
    .text
    .globl tick
    .balign 4
#ifdef RIGHT
tick:
    addi sp, sp, -16
    sw   t0, 12(sp)
    sw   a4, 8(sp)
    la   t0, again
    lw   a4, 0(t0)
    addi a4, a4, 700
    sw   a4, 0(t0)
    li   t0, 0x30000000
    sw   a4, 8(t0)
    lw   a4, 8(sp)
    lw   t0, 12(sp)
    addi sp, sp, 16
    mret
#else
# [bad
tick:
    addi sp, sp, -16
    sw   t0, 12(sp)
    la   t0, again
    lw   a4, 0(t0)       # when this interrupt has come
    addi a4, a4, 700     # ... and when the next one shall come
    sw   a4, 0(t0)
    li   t0, 0x30000000
    sw   a4, 8(t0)       # mtimecmp
    lw   t0, 12(sp)
    addi sp, sp, 16
    mret
# ]bad
#endif
    .bss
    .globl again
    .balign 4
again:
    .space 4
