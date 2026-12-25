# The target of jalr may be odd: the lowest bit is cleared (no official test asks for it).
#include "riscv_test.h"
RVTEST_CODE_BEGIN
    li   gp, 2
    la   t1, target
    jalr t2, 1(t1)
    j    fail
target:
    la   t3, target
    addi t3, t3, -4
    bne  t2, t3, fail
    li   gp, 3
    la   t1, second + 1
    jalr zero, 0(t1)
    j    fail
second:
    auipc t4, 0
    la   t5, second
    bne  t4, t5, fail
pass:
    RVTEST_PASS
fail:
    RVTEST_FAIL
RVTEST_CODE_END
