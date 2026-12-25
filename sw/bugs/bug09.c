// bug09.c - measures a time with the 64-bit timer
#include "common.h"
// [bad
static uint64_t now(void) {
    uint32_t high = MTIMEH;
    uint32_t low = MTIME;
    return (uint64_t)high << 32 | low;
}
// ]bad
#ifdef RIGHT
#define now time_now
#endif

int main(void) {
    uint32_t back = 0;
    for (uint32_t k = 0; k < 64; k++) {
        MTIME = 0;
        MTIMEH = 41;
        MTIME = 0xFFFFFFFF - k;                   // shortly before the lower half overflows
        uint64_t a = now(), b = now();
        if (b - a > 1000 && back++ < 3)
            print("%08x %08x, then %08x %08x\n", (unsigned)(a >> 32), (unsigned)a, (unsigned)(b >> 32), (unsigned)b);
    }
    print("%u of 64 measurements are wrong\n", (unsigned)back);
    finish();
}
