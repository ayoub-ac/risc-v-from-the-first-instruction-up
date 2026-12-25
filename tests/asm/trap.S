# A call to the handler, and the way back.
    .globl _start
    .section .text.init
_start:
    la   x5, handler
    csrw mtvec, x5
    j    call
# [trap
    .balign 4
handler:
    csrr x6, mepc
    addi x6, x6, 4       # behind the ecall
    csrw mepc, x6
    mret
call:
    li   x1, 1
    ecall
    addi x1, x1, 1       # the handler returns to this line
# ]trap
    lui  x5, 0x40000
    addi x1, x1, -1
    sw   x1, 0(x5)
stop:
    j    stop
