// riscv_test.h - the frame of the official tests for a core without CSRs: the result is a store to 0x40000000.
#ifndef RISCV_TEST_H
#define RISCV_TEST_H
#define RVTEST_RV32U
#define RVTEST_RV64U
#define TESTNUM gp
#define RVTEST_CODE_BEGIN .section .text.init; .globl _start; _start: li gp, 0;
#define RVTEST_CODE_END
#define RVTEST_PASS li a0, 1; lui t0, 0x40000; sw a0, 0(t0); 1: j 1b;
#define RVTEST_FAIL slli a0, gp, 1; ori a0, a0, 1; lui t0, 0x40000; sw a0, 0(t0); 1: j 1b;
#define EXTRA_DATA
#define RVTEST_DATA_BEGIN .align 4;
#define RVTEST_DATA_END
#endif
