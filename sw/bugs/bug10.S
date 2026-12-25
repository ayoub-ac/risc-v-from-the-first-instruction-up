# bug10.S - a start-up code that is a little shorter
# [bad
    .section .text.start
    .globl _start
_start:
    la   sp, _stack_top
    la   t1, _bss_start           # zeros for .bss
    la   t2, _bss_end
3:  beq  t1, t2, 4f
    sw   zero, 0(t1)
    addi t1, t1, 4
    j    3b
4:  call main
5:  j    5b
# ]bad
