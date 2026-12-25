// race.c - the program and the handler count with the same variable
#include "drivers.h"
#define ROUNDS 20000

static volatile uint32_t shared, handled;
static uint32_t wait, change;

// [leaf
__attribute__((interrupt("machine")))
static void on_timer(void) {
    wait = (wait + change) % 64;
    MTIMECMP = MTIME + 150 + wait;           // the upper half stays 0
    shared++;
    handled++;
}
// ]leaf

static uint32_t count(int safe) {            // how many counts are missing?
    shared = handled = wait = 0;
    MTIMECMP = MTIME + 150;
    csr_set(mstatus, 1 << 3);
    for (int k = 0; k < ROUNDS; k++) {
        if (safe) {
// [safe
            csr_clear(mstatus, 1 << 3);
            shared++;
            csr_set(mstatus, 1 << 3);
// ]safe
        } else {
            shared++;
        }
    }
    csr_clear(mstatus, 1 << 3);
    return ROUNDS + handled - shared;
}

int main(void) {
    csr_write(mtvec, on_timer);
    csr_set(mie, 1 << 7);
    MTIMECMPH = 0;
    uint32_t a = count(0);
    print("same period: %u interrupts, %u counts lost\n", (unsigned)handled, (unsigned)a);
    change = 13;
    uint32_t b = count(0);
    print("changing period: %u interrupts, %u counts lost\n", (unsigned)handled, (unsigned)b);
    uint32_t c = count(1);
    print("interrupts off: %u interrupts, %u counts lost\n", (unsigned)handled, (unsigned)c);
    uart_finish();
    return !(b > 0 && c == 0);
}
