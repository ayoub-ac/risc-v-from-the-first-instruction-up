# start.S - what must happen before main
# [start
    .section .text.start
    .globl _start
_start:
    la   sp, _stack_top
    la   t0, _data_load           # initial values of .data
    la   t1, _data_start
    la   t2, _data_end
1:  beq  t1, t2, 2f
    lw   t3, 0(t0)
    sw   t3, 0(t1)
    addi t0, t0, 4
    addi t1, t1, 4
    j    1b
2:  la   t1, _bss_start           # and zeros for .bss
    la   t2, _bss_end
3:  beq  t1, t2, 4f
    sw   zero, 0(t1)
    addi t1, t1, 4
    j    3b
4:  call main
    slli a0, a0, 1                # exit code 0 becomes "test passed"
    ori  a0, a0, 1
    lui  t0, 0x40000
    sw   a0, 0(t0)
5:  j    5b
# ]start
