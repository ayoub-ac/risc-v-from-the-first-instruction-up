// bug00.c - the average of the values that are valid
#include "common.h"
static volatile uint32_t value[3][4] = {{20, 0, 24, 22}, {0, 0, 21, 0}, {0, 0, 0, 0}};   // 0: no value

// [bad
__attribute__((noinline))
static uint32_t average(const volatile uint32_t *v) {
    uint32_t sum = 0, n = 0;
    for (int k = 0; k < 4; k++)
        if (v[k]) { sum += v[k]; n++; }
    return sum / n;
}
// ]bad

int main(void) {
    for (int k = 0; k < 3; k++) {
#ifdef RIGHT
        if (!(value[k][0] | value[k][1] | value[k][2] | value[k][3])) { print("hour %d: no value\n", k + 1); continue; }
#endif
        print("hour %d: average %u\n", k + 1, (unsigned)average(value[k]));
    }
    finish();
}
