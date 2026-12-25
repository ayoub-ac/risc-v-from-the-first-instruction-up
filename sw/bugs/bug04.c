// bug04.c - adds the same numbers again and again, while bug04.S counts
#include "common.h"
extern volatile uint32_t again;
void tick(void);
static volatile uint32_t numbers[32];

__attribute__((noinline)) static uint32_t sum(void) {
    uint32_t s = 0;
    for (int k = 0; k < 32; k++) s += numbers[k];
    return s;
}

int main(void) {
    for (uint32_t k = 0; k < 32; k++) numbers[k] = k;
    csr_write(mtvec, tick);
    again = MTIME + 700;
    MTIMECMPH = 0;
    MTIMECMP = again;
    csr_set(mie, 1 << 7);
    csr_set(mstatus, 1 << 3);
    uint32_t bad = 0;
    for (uint32_t n = 1; n <= 300; n++) {
        uint32_t s = sum();
        if (s != 496 && bad++ < 4) print("round %u: the sum is %u\n", (unsigned)n, (unsigned)s);
    }
    print("%u of 300 sums are wrong\n", (unsigned)bad);
    finish();
}
