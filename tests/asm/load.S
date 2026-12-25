# A loaded word that is used at once, and one that is used an instruction later.
    .globl _start
    .section .text.init
_start:
# [load
    la   x1, words
    lw   x2, 0(x1)
    add  x3, x2, x2      # needs x2 at once
    lw   x4, 4(x1)
    addi x1, x1, 8
    add  x5, x4, x3      # needs x4 one instruction later
# ]load
    li   x6, 1
    li   x7, 59
    beq  x5, x7, good    # 9 + 2 * 25
    li   x6, 3
good:
    lui  x5, 0x40000
    sw   x6, 0(x5)
stop:
    j    stop
    .data
words:
    .word 25, 9
