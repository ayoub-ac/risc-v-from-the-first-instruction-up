// sort.c - sorts 200 numbers with quicksort and measures cycles per instruction
#include "sim.h"
#define N 200
static int32_t v[N];

static void sort(int32_t *a, int lo, int hi) {
    if (lo >= hi) return;
    int32_t p = a[(lo + hi) / 2], t;
    int i = lo, j = hi;
    while (i <= j) {
        while (a[i] < p) i++;
        while (a[j] > p) j--;
        if (i <= j) { t = a[i]; a[i++] = a[j]; a[j--] = t; }
    }
    sort(a, lo, j);
    sort(a, i, hi);
}

int main(void) {
    uint32_t x = 1;
    for (int i = 0; i < N; i++) {
        x ^= x << 13; x ^= x >> 17; x ^= x << 5;
        v[i] = (int32_t)x;
    }
    uint32_t c = cycles(), n = instructions();
    sort(v, 0, N - 1);
    c = cycles() - c;
    n = instructions() - n;
    print("cycles "); print_u32(c);
    print(" instructions "); print_u32(n);
    put('\n');
    for (int i = 1; i < N; i++) if (v[i - 1] > v[i]) return 1;
    return 0;
}
