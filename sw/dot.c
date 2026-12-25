// dot.c - multiplies a matrix with a vector, once in C and once with the instruction dot4
#include "sim.h"
#define ROWS 16
#define N    64
static int8_t  m[ROWS][N] __attribute__((aligned(4)));
static int8_t  v[N] __attribute__((aligned(4)));
static int32_t y1[ROWS], y2[ROWS], y3[ROWS];

// [plain
__attribute__((noinline))
static int32_t dot(const int8_t *a, const int8_t *b, int n) {
    int32_t sum = 0;
    for (int i = 0; i < n; i++)
        sum += a[i] * b[i];
    return sum;
}
// ]plain

// [own
static inline int32_t dot4(uint32_t a, uint32_t b) {
    int32_t r;
    __asm__(".insn r 0x0B, 0, 0, %0, %1, %2"
            : "=r"(r) : "r"(a), "r"(b));
    return r;
}

__attribute__((noinline))
static int32_t dot_fast(const int8_t *a, const int8_t *b, int n) {
    const uint32_t *p = (const uint32_t *)a, *q = (const uint32_t *)b;
    int32_t sum = 0;
    for (int i = 0; i < n; i += 4)
        sum += dot4(*p++, *q++);
    return sum;
}
// ]own

// [unrolled
__attribute__((noinline))
static int32_t dot_16(const int8_t *a, const int8_t *b, int n) {
    const uint32_t *p = (const uint32_t *)a, *q = (const uint32_t *)b;
    const uint32_t *end = p + n / 4;
    int32_t sum = 0;
    do {
        uint32_t p0 = p[0], q0 = q[0], p1 = p[1], q1 = q[1];
        uint32_t p2 = p[2], q2 = q[2], p3 = p[3], q3 = q[3];
        sum += dot4(p0, q0);
        sum += dot4(p1, q1);
        sum += dot4(p2, q2);
        sum += dot4(p3, q3);
        p += 4;
        q += 4;
    } while (p != end);
    return sum;
}
// ]unrolled

static uint32_t measure(const char *name, int32_t (*f)(const int8_t *, const int8_t *, int), int32_t *y) {
    uint32_t c = cycles(), n = instructions();
    for (int k = 0; k < ROWS; k++) y[k] = f(m[k], v, N);
    c = cycles() - c;
    n = instructions() - n;
    print(name); put(' '); print_u32(n); put(' '); print_u32(c); put('\n');
    return c;
}

int main(void) {
    uint32_t x = 1;
    int8_t *p = &m[0][0];
    for (int i = 0; i < ROWS * N + N; i++) {
        x ^= x << 13; x ^= x >> 17; x ^= x << 5;
        if (i < ROWS * N) p[i] = (int8_t)(x >> 8); else v[i - ROWS * N] = (int8_t)(x >> 8);
    }
    m[0][0] = v[0] = m[0][1] = v[1] = m[0][2] = v[2] = m[0][3] = v[3] = -128;       // the largest sum
    measure("plain", dot, y1);
    measure("dot4", dot_fast, y2);
    measure("unrolled", dot_16, y3);
    for (int k = 0; k < ROWS; k++) if (y1[k] != y2[k] || y1[k] != y3[k]) return 1;
    return 0;
}
