// work.c - a program with many different functions: it sorts, calculates a CRC, multiplies matrices, looks for primes and writes text
#include <stdint.h>
#include <stdarg.h>
#define ROUNDS 4
#ifdef IN_RAM
#define FAST __attribute__((section(".fast"), noinline))    // flash.ld puts it into the RAM
#else
#define FAST __attribute__((noinline))
#endif

static uint32_t x = 1;
__attribute__((noinline)) static uint32_t next(void) {
    x ^= x << 13; x ^= x >> 17; x ^= x << 5;
    return x;
}

FAST static void sort(int32_t *a, int lo, int hi) {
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

FAST static uint32_t crc(uint32_t c, const uint8_t *p, int n) {
    while (n--) {
        c ^= *p++;
        for (int k = 0; k < 8; k++) c = c >> 1 ^ (c & 1 ? 0xEDB88320u : 0);
    }
    return c;
}

__attribute__((noinline)) static void multiply(int32_t c[6][6], int32_t a[6][6], int32_t b[6][6]) {
    for (int i = 0; i < 6; i++)
        for (int j = 0; j < 6; j++) {
            int32_t s = 0;
            for (int k = 0; k < 6; k++) s += a[i][k] * b[k][j];
            c[i][j] = s;
        }
}

__attribute__((noinline)) static int primes(uint8_t *sieve, int n) {
    int count = 0;
    for (int i = 0; i < n; i++) sieve[i] = 1;
    for (int i = 2; i < n; i++) {
        if (!sieve[i]) continue;
        count++;
        for (int k = i * i; k < n; k += i) sieve[k] = 0;
    }
    return count;
}

// a printf into a buffer
static char text[256];
static int used;
static void out(char c) { if (used < 255) text[used++] = c; }
__attribute__((noinline)) static void number(uint32_t v, uint32_t base, int width, char fill) {
    char d[10];
    int n = 0;
    do { d[n++] = "0123456789abcdef"[v % base]; v /= base; } while (v);
    for (int k = n; k < width; k++) out(fill);
    while (n) out(d[--n]);
}
__attribute__((noinline)) static void write(const char *f, ...) {
    va_list a;
    va_start(a, f);
    for (; *f; f++) {
        if (*f != '%') { out(*f); continue; }
        char fill = *++f == '0' ? '0' : ' ';
        int width = 0;
        while (*f >= '0' && *f <= '9') width = 10 * width + *f++ - '0';
        if (*f == 'u') number(va_arg(a, uint32_t), 10, width, fill);
        else if (*f == 'x') number(va_arg(a, uint32_t), 16, width, fill);
        else if (*f == 's') for (const char *s = va_arg(a, const char *); *s; s++) out(*s);
    }
    va_end(a);
}

static int32_t v[60], ma[6][6], mb[6][6], mc[6][6];
static uint8_t sieve[200];

int main(void) {
    uint32_t sum = 0xFFFFFFFFu;
    for (int round = 0; round < ROUNDS; round++) {
        for (int i = 0; i < 60; i++) v[i] = (int32_t)next();
        sort(v, 0, 59);
        for (int i = 0; i < 6; i++) for (int j = 0; j < 6; j++) { ma[i][j] = v[i + j]; mb[i][j] = v[i * 6 + j]; }
        multiply(mc, ma, mb);
        used = 0;
        write("round %u: %u primes, %08x %s\n", (uint32_t)round, (uint32_t)primes(sieve, 200), (uint32_t)mc[5][5], round & 1 ? "odd" : "even");
        sum = crc(sum, (const uint8_t *)text, used);
        sum = crc(sum, (const uint8_t *)v, 60);
    }
    sum &= 0x3FFFFFFF;
    return sum == 0x194DADBB ? 0 : (int)sum;     // the result on a PC
}
