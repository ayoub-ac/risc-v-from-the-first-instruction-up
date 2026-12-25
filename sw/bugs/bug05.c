// bug05.c - one handler for ecall and for the timer
#include "common.h"
static volatile uint32_t calls, ticks;
static uint64_t next;

// [bad
__attribute__((interrupt("machine")))
static void on_trap(void) {
    if (csr_read(mcause) >> 31) {
        next += 500;
        time_alarm(next);
        ticks++;
    } else {
        calls++;
    }
    csr_write(mepc, csr_read(mepc) + 4);      // behind the ecall
}
// ]bad

// the same with the last line in the right place
__attribute__((interrupt("machine")))
static void on_trap_right(void) {
    if (csr_read(mcause) >> 31) {
        next += 500;
        time_alarm(next);
        ticks++;
    } else {
        calls++;
        csr_write(mepc, csr_read(mepc) + 4);
    }
}

__attribute__((noinline)) static uint32_t count(void) {
    uint32_t n = 0;
    for (int k = 0; k < 1000; k++) __asm__ volatile("addi %0, %0, 1\n addi %0, %0, 1" : "+r"(n));
    return n;
}

int main(void) {
#ifdef RIGHT
    csr_write(mtvec, on_trap_right);
#else
    csr_write(mtvec, on_trap);
#endif
    (void)on_trap; (void)on_trap_right;
    __asm__ volatile("ecall");
    print("%u call, ", (unsigned)calls);
    next = time_now() + 500;
    time_alarm(next);
    csr_set(mie, 1 << 7);
    csr_set(mstatus, 1 << 3);
    uint32_t n = count();
    csr_clear(mstatus, 1 << 3);
    print("%u ticks, counted to %u\n", (unsigned)ticks, (unsigned)n);
    finish();
}
