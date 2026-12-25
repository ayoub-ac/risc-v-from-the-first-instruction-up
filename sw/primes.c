// primes.c - prints the primes below 100
#include "sim.h"
static uint8_t sieve[100];          // .bss: zero before main
static uint32_t limit = 100;        // .data: copied before main

int main(void) {
    int count = 0;
    for (uint32_t i = 2; i < limit; i++) {
        if (sieve[i]) continue;
        count++;
        print_u32(i);
        put(' ');
        for (uint32_t k = i * i; k < limit; k += i) sieve[k] = 1;
    }
    put('\n');
    return count == 25 ? 0 : 1;
}
