// ticks.c - prints the primes below 1000 while the timer interrupts
#include "csr.h"
#include "sim.h"
extern void tick(void);
extern volatile uint32_t ticks;
static uint8_t sieve[1000];

int main(void) {
    int count = 0;
// [enable
    csr_write(mtvec, tick);
    csr_set(mie, 1 << 7);        // the timer
    csr_set(mstatus, 1 << 3);    // all interrupts
// ]enable
    for (uint32_t i = 2; i < sizeof sieve; i++) {
        if (sieve[i]) continue;
        count++;
        print_u32(i);
        put(' ');
        for (uint32_t k = i * i; k < sizeof sieve; k += i) sieve[k] = 1;
    }
    csr_clear(mstatus, 1 << 3);
    print("\n");
    print_u32(count);
    print(" primes, ");
    print_u32(ticks);
    print(" ticks\n");
    return count == 168 ? 0 : 1;
}
