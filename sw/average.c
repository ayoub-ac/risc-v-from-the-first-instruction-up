// average.c - the example of Chapter 3
#include "sim.h"

// [average
int32_t average(const int16_t *v, int32_t n) {
    int32_t sum = 0;
    for (int32_t i = 0; i < n; i++)
        sum += v[i];
    return sum / n;
}
// ]average

static const int16_t samples[8] = {100, -20, 35, 60, 7, 0, -90, 28};

int main(void) {
    int32_t a = average(samples, 8);
    print_u32((uint32_t)a);
    put('\n');
    return a == 15 ? 0 : 1;
}
