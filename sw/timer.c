// timer.c - 64 bits in pieces of 32
#include "drivers.h"

// [timer
uint64_t time_now(void) {
    uint32_t high, low;
    do {
        high = MTIMEH;
        low = MTIME;
    } while (high != MTIMEH);
    return (uint64_t)high << 32 | low;
}

void time_alarm(uint64_t when) {
    MTIMECMP = 0xFFFFFFFF;                 // never smaller than the
    MTIMECMPH = (uint32_t)(when >> 32);    // old and the new time
    MTIMECMP = (uint32_t)when;
}
// ]timer
