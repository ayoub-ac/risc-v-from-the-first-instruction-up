// sim.h - the console of the test bench
#pragma once
#include <stdint.h>
#define SIM_PUTC (*(volatile uint32_t *)0x40000004)
static inline void put(char c) { SIM_PUTC = (uint8_t)c; }
static inline void print(const char *s) { while (*s) put(*s++); }
static inline void print_u32(uint32_t v) {
    char b[10];
    int n = 0;
    do { b[n++] = '0' + v % 10; v /= 10; } while (v);
    while (n) put(b[--n]);
}
#ifdef NO_COUNTERS
static inline uint32_t cycles(void) { return 0; }
static inline uint32_t instructions(void) { return 0; }
#else
static inline uint32_t cycles(void) {
    uint32_t v;
    __asm__ volatile("csrr %0, mcycle" : "=r"(v));
    return v;
}
static inline uint32_t instructions(void) {
    uint32_t v;
    __asm__ volatile("csrr %0, minstret" : "=r"(v));
    return v;
}
#endif
