// bug11.c - prints a text while the timer runs (the mistake is in the core)
#include "common.h"
static volatile uint32_t ticks;
static uint64_t next;
__attribute__((interrupt("machine")))
static void on_timer(void) { next += 137; time_alarm(next); ticks++; }

int main(void) {
    csr_write(mtvec, on_timer);
    next = time_now() + 137;
    time_alarm(next);
    csr_set(mie, 1 << 7);
    csr_set(mstatus, 1 << 3);
    for (int k = 0; k < 4; k++) print("The quick brown fox jumps over the lazy dog\n");
    csr_clear(mie, 1 << 7);
    finish();
}
