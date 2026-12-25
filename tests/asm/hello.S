# Prints a text over the UART and waits until the last bit has gone.
    .globl _start
    .section .text.init
_start:
# [hello
    lui  s0, 0x20000     # the UART
    la   a0, text
next:
    lbu  a1, 0(a0)
    beqz a1, sent        # the end of the text
room:
    lw   t0, 8(s0)
    andi t0, t0, 1       # is there room in the FIFO?
    beqz t0, room
    sw   a1, 0(s0)
    addi a0, a0, 1
    j    next
sent:
    lw   t0, 8(s0)
    andi t0, t0, 2       # has everything been sent?
    beqz t0, sent
# ]hello
    li   a0, 1
    lui  t0, 0x40000
    sw   a0, 0(t0)
stop:
    j    stop
    .data
text:
    .string "Hello from RV32IM, 64 KB, 1 Mbaud\n"
